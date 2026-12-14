import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

enum CashKind {
  capital('Modal'),
  income('Pemasukan'),
  expense('Pengeluaran');

  const CashKind(this.label);
  final String label;
}

enum CashOrigin { manual, sale, purchase }

typedef ShopProfile = ({String name, String category});

class StoklyStorage {
  StoklyStorage({DatabaseFactory? factory, this.path})
    : factory = factory ?? databaseFactory;

  final DatabaseFactory factory;
  final String? path;
  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    try {
      final location = path ?? '${await factory.getDatabasesPath()}/stokly.db';
      return await factory.openDatabase(
        location,
        options: OpenDatabaseOptions(
          version: 5,
          onUpgrade: (db, from, _) async {
            if (from < 2) await _createShopTable(db);
            if (from < 3) {
              await db.execute(
                'ALTER TABLE items ADD COLUMN cost_price INTEGER CHECK (cost_price >= 0)',
              );
              await db.execute(
                'ALTER TABLE items ADD COLUMN sale_price INTEGER CHECK (sale_price >= 0)',
              );
            }
            if (from < 4) {
              await db.execute('ALTER TABLE items ADD COLUMN photo BLOB');
            }
            if (from < 5) {
              await db.execute('ALTER TABLE cash ADD COLUMN origin TEXT');
              await db.execute(
                'ALTER TABLE cash ADD COLUMN cost_of_goods INTEGER',
              );
            }
          },
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE items (
                id INTEGER PRIMARY KEY,
                name TEXT NOT NULL,
                quantity INTEGER NOT NULL CHECK (quantity >= 0),
                cost_price INTEGER CHECK (cost_price >= 0),
                sale_price INTEGER CHECK (sale_price >= 0),
                photo BLOB
              )
            ''');
            await db.execute('''
              CREATE TABLE cash (
                id INTEGER PRIMARY KEY,
                kind TEXT NOT NULL CHECK (kind IN ('capital','income','expense')),
                amount INTEGER NOT NULL CHECK (amount > 0),
                note TEXT NOT NULL,
                created_at TEXT NOT NULL,
                origin TEXT,
                cost_of_goods INTEGER
              )
            ''');
            await _createShopTable(db);
            final previous = await SharedPreferencesAsync().getString(
              'inventory',
            );
            if (previous != null) {
              for (final item in jsonDecode(previous) as List) {
                await db.insert('items', {
                  'name': item['name'],
                  'quantity': item['quantity'],
                });
              }
            }
          },
        ),
      );
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  static Future<void> _createShopTable(Database db) => db.execute("""
    CREATE TABLE shop (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      name TEXT NOT NULL,
      category TEXT NOT NULL
    )
  """);

  Future<ShopProfile?> shop() async {
    final rows = await (await database).query('shop', limit: 1);
    if (rows.isEmpty) return null;
    return (
      name: rows.single['name'] as String,
      category: rows.single['category'] as String,
    );
  }

  Future<void> resetAllData() async {
    final db = await database;
    await SharedPreferencesAsync().remove('inventory');
    await db.transaction((transaction) async {
      await transaction.delete('items');
      await transaction.delete('cash');
      await transaction.delete('shop');
    });
  }

  Future<void> updateShop(ShopProfile profile) async {
    await (await database).update(
      'shop',
      {'name': profile.name, 'category': profile.category},
      where: 'id = ?',
      whereArgs: [1],
    );
  }

  Future<void> createShop(ShopProfile profile, int capital) async {
    await (await database).transaction((transaction) async {
      await transaction.insert('shop', {
        'id': 1,
        'name': profile.name,
        'category': profile.category,
      });
      if (capital > 0) {
        await transaction.insert(
          'cash',
          _cashValues(CashKind.capital, capital, 'Modal awal'),
        );
      }
    });
  }

  Future<List<Map<String, Object?>>> items({bool includePhotos = true}) async =>
      (await database).query(
        'items',
        columns: includePhotos
            ? null
            : ['id', 'name', 'quantity', 'cost_price', 'sale_price'],
        orderBy: 'id',
      );

  Future<void> writeItem(
    int? id,
    String name,
    int quantity, {
    int? costPrice,
    int? salePrice,
    ({Uint8List? bytes})? photo,
  }) async {
    final db = await database;
    final values = {
      'name': name,
      'quantity': quantity,
      'cost_price': ?costPrice,
      'sale_price': ?salePrice,
      if (photo != null) 'photo': photo.bytes,
    };
    if (id == null) {
      await db.insert('items', values);
    } else {
      await db.update('items', values, where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<void> deleteItem(int id) async {
    await (await database).delete('items', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> cash() async =>
      (await database).query('cash', orderBy: 'id DESC');

  Future<void> recordCash(CashKind kind, int amount, String note) async {
    await (await database).insert('cash', _cashValues(kind, amount, note));
  }

  Future<void> updateCapital({
    required int id,
    required int amount,
    required String note,
  }) async {
    if (amount <= 0) throw ArgumentError.value(amount, 'amount');
    final updated = await (await database).update(
      'cash',
      {'amount': amount, 'note': note.trim()},
      where: 'id = ? AND kind = ?',
      whereArgs: [id, CashKind.capital.name],
    );
    if (updated == 0) throw StateError('Catatan modal tidak ditemukan.');
  }

  Future<void> recordSale({
    required int itemId,
    required int quantity,
    required int unitPrice,
    String note = '',
  }) async {
    if (quantity <= 0 || unitPrice <= 0) {
      throw ArgumentError('Quantity and unitPrice must be positive.');
    }
    await (await database).transaction((tx) async {
      final rows = await tx.query(
        'items',
        columns: ['name', 'quantity', 'cost_price'],
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Barang tidak ditemukan.');
      }
      final name = rows.single['name'] as String;
      final currentQty = rows.single['quantity'] as int;
      if (currentQty < quantity) {
        throw StateError('Stok $name tidak mencukupi.');
      }
      final total = _transactionTotal(quantity, unitPrice);
      final unitCost = rows.single['cost_price'] as int?;
      final costOfGoods = unitCost == null
          ? null
          : _transactionTotal(quantity, unitCost);
      await tx.update(
        'items',
        {'quantity': currentQty - quantity},
        where: 'id = ?',
        whereArgs: [itemId],
      );
      final summary = '${quantity}x $name';
      final fullNote = note.trim().isEmpty
          ? summary
          : '$summary · ${note.trim()}';
      await tx.insert(
        'cash',
        _cashValues(
          CashKind.income,
          total,
          fullNote,
          origin: CashOrigin.sale,
          costOfGoods: costOfGoods,
        ),
      );
    });
  }

  Future<void> recordPurchase({
    int? itemId,
    String? itemName,
    required int quantity,
    required int unitCost,
    int? salePrice,
    Uint8List? photo,
    String note = '',
  }) async {
    if (quantity <= 0 || unitCost <= 0) {
      throw ArgumentError('Quantity and unitCost must be positive.');
    }
    final total = _transactionTotal(quantity, unitCost);
    await (await database).transaction((tx) async {
      late final String name;
      if (itemId != null) {
        final rows = await tx.query(
          'items',
          columns: ['name', 'quantity'],
          where: 'id = ?',
          whereArgs: [itemId],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('Barang tidak ditemukan.');
        }
        name = rows.single['name'] as String;
        final currentQty = rows.single['quantity'] as int;
        await tx.update(
          'items',
          {
            'quantity': currentQty + quantity,
            'cost_price': unitCost,
            'sale_price': ?salePrice,
          },
          where: 'id = ?',
          whereArgs: [itemId],
        );
      } else {
        final trimmed = itemName?.trim() ?? '';
        if (trimmed.isEmpty) {
          throw ArgumentError('Item name is required.');
        }
        name = trimmed;
        await tx.insert('items', {
          'name': name,
          'quantity': quantity,
          'photo': ?photo,
          'cost_price': unitCost,
          'sale_price': ?salePrice,
        });
      }
      final summary = '${quantity}x $name';
      final fullNote = note.trim().isEmpty
          ? summary
          : '$summary · ${note.trim()}';
      await tx.insert(
        'cash',
        _cashValues(
          CashKind.expense,
          total,
          fullNote,
          origin: CashOrigin.purchase,
        ),
      );
    });
  }

  int _transactionTotal(int quantity, int unitPrice) {
    final total = BigInt.from(quantity) * BigInt.from(unitPrice);
    if (!total.isValidInt) throw StateError('Nominal transaksi terlalu besar.');
    return total.toInt();
  }

  Map<String, Object> _cashValues(
    CashKind kind,
    int amount,
    String note, {
    CashOrigin origin = CashOrigin.manual,
    int? costOfGoods,
  }) => {
    'kind': kind.name,
    'origin': origin.name,
    'cost_of_goods': ?costOfGoods,
    'amount': amount,
    'note': note,
    'created_at': DateTime.now().toUtc().toIso8601String(),
  };

  Future<int> itemCount() async {
    final rows = await (await database).rawQuery('SELECT COUNT(*) FROM items');
    return Sqflite.firstIntValue(rows)!;
  }
}
