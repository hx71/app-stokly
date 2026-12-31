import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

enum CashKind {
  capital('Modal'),
  income('Penjualan'),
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
          version: 8,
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
            if (from < 6) {
              await db.execute(
                'ALTER TABLE items ADD COLUMN archived INTEGER NOT NULL DEFAULT 0',
              );
            }
            if (from < 7) {
              await db.execute('ALTER TABLE cash ADD COLUMN item_id INTEGER');
              await db.execute('ALTER TABLE cash ADD COLUMN quantity INTEGER');
            }
            if (from < 8) {
              await db.execute(
                'ALTER TABLE cash ADD COLUMN customer_name TEXT',
              );
              await db.execute(
                'ALTER TABLE cash ADD COLUMN paid_amount INTEGER CHECK (paid_amount >= 0)',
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
                photo BLOB,
                archived INTEGER NOT NULL DEFAULT 0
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
                cost_of_goods INTEGER,
                item_id INTEGER,
                quantity INTEGER,
                customer_name TEXT,
                paid_amount INTEGER CHECK (paid_amount >= 0)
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

  Future<List<Map<String, Object?>>> items({
    bool includePhotos = true,
    bool includeArchived = false,
  }) async => (await database).query(
    'items',
    columns: includePhotos
        ? null
        : ['id', 'name', 'quantity', 'cost_price', 'sale_price', 'archived'],
    where: includeArchived ? null : 'archived = 0',
    orderBy: 'id',
  );

  Future<void> setItemArchived(int id, bool archived) async {
    await (await database).update(
      'items',
      {'archived': archived ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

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
      if (id != null && quantity > 0) 'archived': 0,
    };
    if (id == null) {
      await db.insert('items', values);
    } else {
      await db.update('items', values, where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<({int salesCount, int purchaseCount})> itemTransactionCounts(
    int itemId,
  ) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT origin, COUNT(*) AS cnt
      FROM cash
      WHERE item_id = ?
      GROUP BY origin
      ''',
      [itemId],
    );
    var sales = 0;
    var purchases = 0;
    for (final row in rows) {
      final count = (row['cnt'] as int?) ?? 0;
      final origin = row['origin'] as String?;
      if (origin == CashOrigin.sale.name) {
        sales = count;
      } else if (origin == CashOrigin.purchase.name) {
        purchases = count;
      }
    }
    return (salesCount: sales, purchaseCount: purchases);
  }

  Future<void> deleteItem(int id) async {
    await (await database).delete('items', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> cash() async =>
      (await database).query('cash', orderBy: 'id DESC');

  Future<void> recordCash(
    CashKind kind,
    int amount,
    String note, {
    String? customerName,
    int? paidAmount,
  }) async {
    final normalizedPaid = _normalizePaidAmount(
      kind: kind,
      amount: amount,
      paidAmount: paidAmount,
    );
    await (await database).insert(
      'cash',
      _cashValues(
        kind,
        amount,
        note,
        customerName: _normalizeCustomerName(customerName),
        paidAmount: normalizedPaid,
      ),
    );
  }

  Future<void> updateCapital({
    required int id,
    required int amount,
    required String note,
  }) => _updateCashEntry(
    id: id,
    kind: CashKind.capital,
    amount: amount,
    note: note,
    notFoundMessage: 'Catatan modal tidak ditemukan.',
  );

  Future<void> updateIncome({
    required int id,
    required int amount,
    required String note,
    String? customerName,
    int? paidAmount,
  }) async {
    if (amount <= 0) throw ArgumentError.value(amount, 'amount');
    final normalizedPaid = _normalizePaidAmount(
      kind: CashKind.income,
      amount: amount,
      paidAmount: paidAmount,
    );
    final updated = await (await database).update(
      'cash',
      {
        'amount': amount,
        'note': note.trim(),
        'customer_name': _normalizeCustomerName(customerName),
        'paid_amount': normalizedPaid,
      },
      where: 'id = ? AND kind = ?',
      whereArgs: [id, CashKind.income.name],
    );
    if (updated == 0) throw StateError('Catatan penjualan tidak ditemukan.');
  }

  Future<void> updateExpense({
    required int id,
    required int amount,
    required String note,
  }) => _updateCashEntry(
    id: id,
    kind: CashKind.expense,
    amount: amount,
    note: note,
    notFoundMessage: 'Catatan pengeluaran tidak ditemukan.',
  );

  Future<void> _updateCashEntry({
    required int id,
    required CashKind kind,
    required int amount,
    required String note,
    required String notFoundMessage,
  }) async {
    if (amount <= 0) throw ArgumentError.value(amount, 'amount');
    final updated = await (await database).update(
      'cash',
      {'amount': amount, 'note': note.trim()},
      where: 'id = ? AND kind = ?',
      whereArgs: [id, kind.name],
    );
    if (updated == 0) throw StateError(notFoundMessage);
  }

  Future<void> updateSale({
    required int id,
    required int quantity,
    required int unitPrice,
    String note = '',
    String? customerName,
    int? paidAmount,
  }) async {
    if (quantity <= 0 || unitPrice <= 0) {
      throw ArgumentError('Quantity and unitPrice must be positive.');
    }
    await (await database).transaction((tx) async {
      final cashRows = await tx.query(
        'cash',
        where: 'id = ? AND kind = ? AND origin = ?',
        whereArgs: [id, CashKind.income.name, CashOrigin.sale.name],
        limit: 1,
      );
      if (cashRows.isEmpty) {
        throw StateError('Catatan penjualan tidak ditemukan.');
      }
      final entry = cashRows.single;
      final itemId = entry['item_id'] as int?;
      final oldQty = entry['quantity'] as int?;
      if (itemId == null || oldQty == null || oldQty <= 0) {
        throw StateError('Transaksi penjualan tidak terhubung ke barang.');
      }
      final itemRows = await tx.query(
        'items',
        columns: ['name', 'quantity', 'cost_price'],
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (itemRows.isEmpty) {
        throw StateError('Barang tidak ditemukan.');
      }
      final name = itemRows.single['name'] as String;
      final currentQty = itemRows.single['quantity'] as int;
      final availableQty = currentQty + oldQty;
      if (availableQty < quantity) {
        throw StateError('Stok $name tidak mencukupi (tersedia $availableQty PCS).');
      }
      final nextItemQty = availableQty - quantity;
      final total = _transactionTotal(quantity, unitPrice);
      final normalizedPaid = _normalizePaidAmount(
        kind: CashKind.income,
        amount: total,
        paidAmount: paidAmount,
      );
      final oldCostOfGoods = entry['cost_of_goods'] as int?;
      final int? unitCost = oldCostOfGoods != null
          ? oldCostOfGoods ~/ oldQty
          : itemRows.single['cost_price'] as int?;
      final costOfGoods = unitCost == null
          ? null
          : _transactionTotal(quantity, unitCost);
      await tx.update(
        'items',
        {
          'quantity': nextItemQty,
          if (nextItemQty > 0) 'archived': 0,
        },
        where: 'id = ?',
        whereArgs: [itemId],
      );
      final summary = '${quantity}x $name';
      final fullNote = note.trim().isEmpty
          ? summary
          : '$summary · ${note.trim()}';
      await tx.update(
        'cash',
        {
          'amount': total,
          'quantity': quantity,
          'cost_of_goods': costOfGoods,
          'note': fullNote,
          'customer_name': _normalizeCustomerName(customerName),
          'paid_amount': normalizedPaid,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> addSalePayment({required int id, required int payment}) async {
    if (payment <= 0) {
      throw ArgumentError.value(payment, 'payment');
    }
    await (await database).transaction((tx) async {
      final rows = await tx.query(
        'cash',
        where: 'id = ? AND kind = ?',
        whereArgs: [id, CashKind.income.name],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Catatan penjualan tidak ditemukan.');
      }
      final row = rows.single;
      final total = row['amount'] as int;
      final currentPaid = cashPaidAmount(row);
      final remaining = total - currentPaid;
      if (remaining <= 0) {
        throw StateError('Penjualan ini sudah lunas.');
      }
      if (payment > remaining) {
        throw StateError('Nominal pembayaran melebihi sisa tagihan.');
      }
      await tx.update(
        'cash',
        {'paid_amount': currentPaid + payment},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> updatePurchase({
    required int id,
    required int quantity,
    required int unitCost,
    String note = '',
  }) async {
    if (quantity <= 0 || unitCost <= 0) {
      throw ArgumentError('Quantity and unitCost must be positive.');
    }
    await (await database).transaction((tx) async {
      final cashRows = await tx.query(
        'cash',
        where: 'id = ? AND kind = ? AND origin = ?',
        whereArgs: [id, CashKind.expense.name, CashOrigin.purchase.name],
        limit: 1,
      );
      if (cashRows.isEmpty) {
        throw StateError('Catatan pengeluaran tidak ditemukan.');
      }
      final entry = cashRows.single;
      final itemId = entry['item_id'] as int?;
      final oldQty = entry['quantity'] as int?;
      if (itemId == null || oldQty == null || oldQty <= 0) {
        throw StateError('Transaksi pembelian tidak terhubung ke barang.');
      }
      final itemRows = await tx.query(
        'items',
        columns: ['name', 'quantity'],
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (itemRows.isEmpty) {
        throw StateError('Barang tidak ditemukan.');
      }
      final name = itemRows.single['name'] as String;
      final currentQty = itemRows.single['quantity'] as int;
      final nextItemQty = currentQty + (quantity - oldQty);
      if (nextItemQty < 0) {
        throw StateError(
          'Stok $name saat ini ($currentQty PCS) tidak cukup untuk mengurangi jumlah pembelian.',
        );
      }
      final total = _transactionTotal(quantity, unitCost);
      await tx.update(
        'items',
        {
          'quantity': nextItemQty,
          if (nextItemQty > 0) 'archived': 0,
        },
        where: 'id = ?',
        whereArgs: [itemId],
      );
      final summary = '${quantity}x $name';
      final fullNote = note.trim().isEmpty
          ? summary
          : '$summary · ${note.trim()}';
      await tx.update(
        'cash',
        {
          'amount': total,
          'quantity': quantity,
          'note': fullNote,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> deleteCash(int id, {bool adjustStock = true}) async {
    await (await database).transaction((tx) async {
      final rows = await tx.query(
        'cash',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Transaksi tidak ditemukan.');
      }
      final row = rows.single;
      final origin = row['origin'] as String?;
      final itemId = row['item_id'] as int?;
      final qty = row['quantity'] as int?;

      if (adjustStock && itemId != null && qty != null && qty > 0) {
        final itemRows = await tx.query(
          'items',
          columns: ['name', 'quantity'],
          where: 'id = ?',
          whereArgs: [itemId],
          limit: 1,
        );
        if (itemRows.isNotEmpty) {
          final name = itemRows.single['name'] as String;
          final currentQty = itemRows.single['quantity'] as int;
          if (origin == CashOrigin.sale.name) {
            await tx.update(
              'items',
              {'quantity': currentQty + qty, 'archived': 0},
              where: 'id = ?',
              whereArgs: [itemId],
            );
          } else if (origin == CashOrigin.purchase.name) {
            if (currentQty < qty) {
              throw StateError(
                'Stok $name saat ini ($currentQty PCS) kurang dari jumlah pembelian ($qty PCS).',
              );
            }
            await tx.update(
              'items',
              {'quantity': currentQty - qty},
              where: 'id = ?',
              whereArgs: [itemId],
            );
          }
        }
      }

      await tx.delete('cash', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> recordSale({
    required int itemId,
    required int quantity,
    required int unitPrice,
    String note = '',
    String? customerName,
    int? paidAmount,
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
      final normalizedPaid = _normalizePaidAmount(
        kind: CashKind.income,
        amount: total,
        paidAmount: paidAmount,
      );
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
          itemId: itemId,
          quantity: quantity,
          customerName: _normalizeCustomerName(customerName),
          paidAmount: normalizedPaid,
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
      late final int targetItemId;
      if (itemId != null) {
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
        targetItemId = itemId;
        name = rows.single['name'] as String;
        final currentQty = rows.single['quantity'] as int;
        final currentCost = rows.single['cost_price'] as int?;
        final nextQty = currentQty + quantity;
        final nextCost = weightedAverageCost(
          currentQuantity: currentQty,
          currentCost: currentCost,
          addedQuantity: quantity,
          addedUnitCost: unitCost,
        );
        await tx.update(
          'items',
          {
            'quantity': nextQty,
            'cost_price': nextCost,
            'sale_price': ?salePrice,
            'archived': 0,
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
        targetItemId = await tx.insert('items', {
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
          itemId: targetItemId,
          quantity: quantity,
        ),
      );
    });
  }

  int _transactionTotal(int quantity, int unitPrice) {
    final total = BigInt.from(quantity) * BigInt.from(unitPrice);
    if (!total.isValidInt) throw StateError('Nominal transaksi terlalu besar.');
    return total.toInt();
  }

  static String? _normalizeCustomerName(String? name) {
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  static int? _normalizePaidAmount({
    required CashKind kind,
    required int amount,
    int? paidAmount,
  }) {
    if (kind != CashKind.income) return null;
    final paid = paidAmount ?? amount;
    if (paid < 0 || paid > amount) {
      throw ArgumentError.value(paid, 'paidAmount');
    }
    return paid;
  }

  Map<String, Object?> _cashValues(
    CashKind kind,
    int amount,
    String note, {
    CashOrigin origin = CashOrigin.manual,
    int? costOfGoods,
    int? itemId,
    int? quantity,
    String? customerName,
    int? paidAmount,
  }) => {
    'kind': kind.name,
    'origin': origin.name,
    'cost_of_goods': ?costOfGoods,
    'item_id': ?itemId,
    'quantity': ?quantity,
    'customer_name': ?customerName,
    'paid_amount': ?paidAmount,
    'amount': amount,
    'note': note,
    'created_at': DateTime.now().toUtc().toIso8601String(),
  };

  Future<int> itemCount() async {
    final rows = await (await database).rawQuery('SELECT COUNT(*) FROM items');
    return Sqflite.firstIntValue(rows)!;
  }

  /// Exports shop profile, all items, and all cash entries alongside their counts.
  Future<({String json, int itemCount, int cashCount})> exportBackup() async {
    final db = await database;
    final shopRows = await db.query('shop', limit: 1);
    final itemRows = await db.query('items', orderBy: 'id ASC');
    final cashRows = await db.query('cash', orderBy: 'id ASC');
    final profile = shopRows.isEmpty
        ? null
        : (
            name: shopRows.single['name'] as String,
            category: shopRows.single['category'] as String,
          );
    final json = encodeStoklyBackup(
      profile: profile,
      items: itemRows,
      cash: cashRows,
    );
    return (json: json, itemCount: itemRows.length, cashCount: cashRows.length);
  }

  /// Exports shop profile, all items (including photos & archived state), and
  /// all cash entries as a formatted JSON backup string.
  Future<String> exportBackupJson() async => (await exportBackup()).json;

  /// Validates [rawJson] and replaces all local shop, item, and cash data
  /// atomically inside a single database transaction.
  Future<ShopProfile> importBackupJson(String rawJson) async {
    final parsed = decodeStoklyBackup(rawJson);
    final db = await database;
    await SharedPreferencesAsync().remove('inventory');
    await db.transaction((tx) async {
      await tx.delete('items');
      await tx.delete('cash');
      await tx.delete('shop');
      await tx.insert('shop', {
        'id': 1,
        'name': parsed.profile.name,
        'category': parsed.profile.category,
      });
      for (final item in parsed.items) {
        await tx.insert('items', item);
      }
      for (final entry in parsed.cash) {
        await tx.insert('cash', entry);
      }
    });
    return parsed.profile;
  }
}

/// Returns the actual paid amount for a cash entry (defaults to full `amount`).
int cashPaidAmount(Map<String, Object?> row) {
  final amount = row['amount'] as int;
  if (row['kind'] != CashKind.income.name) return amount;
  final paid = row['paid_amount'] as int?;
  if (paid == null) return amount;
  return paid.clamp(0, amount);
}

/// Returns the unpaid remaining amount for a cash entry (0 when fully paid).
int cashRemainingAmount(Map<String, Object?> row) =>
    (row['amount'] as int) - cashPaidAmount(row);

/// Computes rounded weighted-average unit cost when restocking an existing item.
int weightedAverageCost({
  required int currentQuantity,
  required int? currentCost,
  required int addedQuantity,
  required int addedUnitCost,
}) {
  if (currentQuantity <= 0 || currentCost == null) return addedUnitCost;
  final totalQty = BigInt.from(currentQuantity) + BigInt.from(addedQuantity);
  final totalCost =
      BigInt.from(currentQuantity) * BigInt.from(currentCost) +
      BigInt.from(addedQuantity) * BigInt.from(addedUnitCost);
  return ((totalCost + totalQty ~/ BigInt.two) ~/ totalQty).toInt();
}

/// Encodes shop profile, items, and cash records into a versioned JSON backup.
String encodeStoklyBackup({
  required ShopProfile? profile,
  required List<Map<String, Object?>> items,
  required List<Map<String, Object?>> cash,
}) {
  return const JsonEncoder.withIndent('  ').convert({
    'app': 'stokly',
    'version': 1,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'shop': profile == null
        ? null
        : {'name': profile.name, 'category': profile.category},
    'items': [
      for (final row in items)
        {
          'id': row['id'],
          'name': row['name'],
          'quantity': row['quantity'],
          'cost_price': row['cost_price'],
          'sale_price': row['sale_price'],
          'photo': switch (row['photo']) {
            final Uint8List bytes => base64Encode(bytes),
            _ => null,
          },
          'archived': row['archived'] ?? 0,
        },
    ],
    'cash': [
      for (final row in cash)
        {
          'id': row['id'],
          'kind': row['kind'],
          'origin': row['origin'],
          'cost_of_goods': row['cost_of_goods'],
          'item_id': row['item_id'],
          'quantity': row['quantity'],
          'customer_name': row['customer_name'],
          'paid_amount': row['paid_amount'],
          'amount': row['amount'],
          'note': row['note'],
          'created_at': row['created_at'],
        },
    ],
  });
}

/// Validates and decodes a versioned Stokly JSON backup string.
({
  ShopProfile profile,
  List<Map<String, Object?>> items,
  List<Map<String, Object?>> cash,
})
decodeStoklyBackup(String rawJson) {
  final Object? decoded;
  try {
    decoded = jsonDecode(rawJson);
  } catch (_) {
    throw const FormatException('File bukan format JSON yang valid.');
  }
  if (decoded is! Map<String, dynamic> ||
      decoded['app'] != 'stokly' ||
      decoded['version'] != 1) {
    throw const FormatException('Format cadangan Stokly tidak dikenali.');
  }

  final shopMap = decoded['shop'];
  if (shopMap is! Map<String, dynamic>) {
    throw const FormatException('Data profil toko tidak ditemukan di cadangan.');
  }
  final shopName = (shopMap['name'] is String)
      ? (shopMap['name'] as String).trim()
      : '';
  final shopCategory = (shopMap['category'] is String)
      ? (shopMap['category'] as String).trim()
      : '';
  if (shopName.isEmpty || shopCategory.isEmpty) {
    throw const FormatException('Nama atau kategori toko tidak valid.');
  }

  final rawItems = decoded['items'];
  final rawCash = decoded['cash'];
  if (rawItems is! List || rawCash is! List) {
    throw const FormatException('Struktur data barang atau kas tidak valid.');
  }

  final items = <Map<String, Object?>>[];
  final seenItemIds = <int>{};
  for (final entry in rawItems) {
    if (entry is! Map<String, dynamic>) {
      throw const FormatException('Data barang tidak valid.');
    }
    final id = entry['id'];
    final name = entry['name'];
    final quantity = entry['quantity'];
    final costPrice = entry['cost_price'];
    final salePrice = entry['sale_price'];
    final photoRaw = entry['photo'];
    final archivedRaw = entry['archived'] ?? 0;

    if (id is! int ||
        !seenItemIds.add(id) ||
        name is! String ||
        name.trim().isEmpty ||
        quantity is! int ||
        quantity < 0 ||
        (costPrice != null && (costPrice is! int || costPrice < 0)) ||
        (salePrice != null && (salePrice is! int || salePrice < 0)) ||
        (archivedRaw is! int || (archivedRaw != 0 && archivedRaw != 1))) {
      throw const FormatException('Data barang tidak valid.');
    }

    Uint8List? photoBytes;
    if (photoRaw != null) {
      if (photoRaw is! String) {
        throw const FormatException('Data foto barang tidak valid.');
      }
      try {
        photoBytes = base64Decode(photoRaw);
      } catch (_) {
        throw const FormatException('Data foto barang tidak valid.');
      }
    }

    items.add({
      'id': id,
      'name': name.trim(),
      'quantity': quantity,
      'cost_price': costPrice,
      'sale_price': salePrice,
      'photo': photoBytes,
      'archived': archivedRaw,
    });
  }

  const validKinds = {'capital', 'income', 'expense'};
  const validOrigins = {'manual', 'sale', 'purchase'};
  final cash = <Map<String, Object?>>[];
  final seenCashIds = <int>{};
  for (final entry in rawCash) {
    if (entry is! Map<String, dynamic>) {
      throw const FormatException('Data transaksi kas tidak valid.');
    }
    final id = entry['id'];
    final kind = entry['kind'];
    final origin = entry['origin'];
    final costOfGoods = entry['cost_of_goods'];
    final itemId = entry['item_id'];
    final quantity = entry['quantity'];
    final customerName = entry['customer_name'];
    final paidAmount = entry['paid_amount'];
    final amount = entry['amount'];
    final note = entry['note'];
    final createdAt = entry['created_at'];

    if (id is! int ||
        !seenCashIds.add(id) ||
        kind is! String ||
        !validKinds.contains(kind) ||
        (origin != null && (origin is! String || !validOrigins.contains(origin))) ||
        (costOfGoods != null && (costOfGoods is! int || costOfGoods < 0)) ||
        (itemId != null && itemId is! int) ||
        (quantity != null && (quantity is! int || quantity <= 0)) ||
        (customerName != null && customerName is! String) ||
        amount is! int ||
        amount <= 0 ||
        (paidAmount != null &&
            (paidAmount is! int || paidAmount < 0 || paidAmount > amount)) ||
        note is! String ||
        createdAt is! String ||
        DateTime.tryParse(createdAt) == null) {
      throw const FormatException('Data transaksi kas tidak valid.');
    }

    final normalizedCustomer = customerName is String && customerName.trim().isNotEmpty
        ? customerName.trim()
        : null;

    cash.add({
      'id': id,
      'kind': kind,
      'origin': origin,
      'cost_of_goods': costOfGoods,
      'item_id': itemId,
      'quantity': quantity,
      'customer_name': normalizedCustomer,
      'paid_amount': paidAmount,
      'amount': amount,
      'note': note,
      'created_at': createdAt,
    });
  }

  return (
    profile: (name: shopName, category: shopCategory),
    items: items,
    cash: cash,
  );
}
