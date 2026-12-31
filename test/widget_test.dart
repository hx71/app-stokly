import 'dart:io';

import 'package:app_stokly/app_lock.dart';
import 'package:app_stokly/main.dart';
import 'package:app_stokly/shop_profile.dart';
import 'package:app_stokly/storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('reset can be cancelled and requires the active PIN', (
    tester,
  ) async {
    final lock = AppLock();
    await lock.setPin('246810');
    lock.dispose();
    final storage = TestStorage();
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '246810');
    await tester.tap(find.text('Buka kunci'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();

    final reset = find.text('Reset semua data');
    final profileList = find.descendant(
      of: find.byType(ShopProfileScreen),
      matching: find.byType(ListView),
    );
    await tester.drag(profileList, const Offset(0, -520));
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(storage.profile, isNotNull);

    await tester.tap(reset);
    await tester.pumpAndSettle();
    final pin = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(pin, '000000');
    await tester.tap(find.text('Hapus semua data'));
    await tester.pumpAndSettle();
    expect(find.text('PIN salah.'), findsOneWidget);
    expect(storage.profile, isNotNull);
    await tester.enterText(pin, '246810');
    await tester.tap(find.text('Hapus semua data'));
    await tester.pumpAndSettle();
    expect(storage.profile, isNull);
    expect(find.text('Siapkan toko Anda'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    expect(find.text('Stokly terkunci'), findsNothing);
    expect(find.text('Siapkan toko Anda'), findsOneWidget);
  });

  test(
    'reset removes shop, items, cash and legacy inventory from storage',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'inventory': '[{"name":"Teh","quantity":2}]',
          });
      sqfliteFfiInit();
      final storage = StoklyStorage(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(() async => (await storage.database).close());
      await storage.createShop((name: 'Toko Uji', category: 'Sembako'), 5000);
      await storage.recordCash(CashKind.income, 3000, '');
      await storage.recordCash(CashKind.expense, 1000, '');
      expect(await storage.items(), isNotEmpty);
      await storage.resetAllData();
      expect(await storage.items(), isEmpty);
      expect(await storage.cash(), isEmpty);
      expect(await storage.shop(), isNull);
      expect(await SharedPreferencesAsync().getString('inventory'), isNull);
    },
  );

  testWidgets('edits the shop profile and keeps it behind the PIN', (
    tester,
  ) async {
    final storage = TestStorage();
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Toko Baru');
    await tester.tap(find.text('Simpan profil'));
    await tester.pumpAndSettle();
    expect(storage.profile?.name, 'Toko Baru');

    await tester.tap(find.text('Aktifkan PIN'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, '246810');
    await tester.enterText(fields.last, '246810');
    await tester.tap(find.text('Simpan PIN'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kunci sekarang'));
    await tester.pumpAndSettle();
    expect(find.text('Stokly terkunci'), findsOneWidget);
    expect(find.text('Profil toko'), findsNothing);
    await tester.enterText(find.byType(TextField), '000000');
    await tester.tap(find.text('Buka kunci'));
    await tester.pumpAndSettle();
    expect(find.text('PIN salah.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    expect(find.text('Stokly terkunci'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '246810');
    await tester.tap(find.text('Buka kunci'));
    await tester.pumpAndSettle();
    expect(find.text('Toko Baru'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Stokly terkunci'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '246810');
    await tester.tap(find.text('Buka kunci'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah PIN'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(0), '246810');
    await tester.enterText(fields.at(1), '113355');
    await tester.enterText(fields.at(2), '113355');
    await tester.tap(find.text('Simpan PIN'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Nonaktifkan PIN'));
    await tester.tap(find.text('Nonaktifkan PIN'));
    await tester.pumpAndSettle();
    await tester.enterText(fields, '113355');
    await tester.tap(find.text('Nonaktifkan'));
    await tester.pumpAndSettle();
    expect(find.text('Aktifkan PIN'), findsOneWidget);
  });

  testWidgets('manages archived items from profile menu', (tester) async {
    final storage = TestStorage();
    await storage.writeItem(null, 'Gula', 0, costPrice: 10000, salePrice: 12000);
    await storage.setItemArchived(1, true);

    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();

    final menu = find.text('Barang diarsipkan');
    final profileList = find.descendant(
      of: find.byType(ShopProfileScreen),
      matching: find.byType(ListView),
    );
    await tester.scrollUntilVisible(
      menu,
      200,
      scrollable: find
          .descendant(of: profileList, matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('1 barang diarsipkan'), findsOneWidget);

    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Gula'), findsOneWidget);

    await tester.tap(find.byTooltip('Pulihkan Gula'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada barang diarsipkan'), findsOneWidget);
  });

  test('exports and imports full store backup in SQLite', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    sqfliteFfiInit();
    final source = StoklyStorage(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(() async => (await source.database).close());
    await source.createShop((name: 'Toko Sumber', category: 'Sembako'), 50000);
    await source.recordPurchase(
      itemName: 'Kopi',
      quantity: 5,
      unitCost: 4000,
      salePrice: 7000,
      photo: Uint8List.fromList([1, 2, 3, 4]),
    );
    await source.recordSale(itemId: 1, quantity: 2, unitPrice: 7000);
    await source.writeItem(null, 'Gula', 0, costPrice: 10000, salePrice: 12000);
    await source.setItemArchived(2, true);

    final backup = await source.exportBackupJson();
    await (await source.database).close();

    final targetDir = await Directory.systemTemp.createTemp('stokly_backup_');
    addTearDown(() async => targetDir.delete(recursive: true));
    final target = StoklyStorage(
      factory: databaseFactoryFfi,
      path: '${targetDir.path}/target.db',
    );
    addTearDown(() async => (await target.database).close());
    await target.createShop((name: 'Toko Lama', category: 'Umum'), 1000);

    final profile = await target.importBackupJson(backup);
    expect(profile, (name: 'Toko Sumber', category: 'Sembako'));

    final items = await target.items(includeArchived: true);
    expect(items, hasLength(2));
    expect(items[0]['name'], 'Kopi');
    expect(items[0]['quantity'], 3);
    expect(items[0]['photo'], Uint8List.fromList([1, 2, 3, 4]));
    expect(items[1]['name'], 'Gula');
    expect(items[1]['archived'], 1);

    final cash = await target.cash();
    expect(cash, hasLength(3));
    expect(cash.first['item_id'], 1);
    expect(cash.first['quantity'], 2);

    await expectLater(
      target.importBackupJson('{"app":"other","version":1}'),
      throwsA(isA<FormatException>()),
    );
    expect(await target.shop(), profile);
  });

  testWidgets('exports and imports backup data from profile menu', (
    tester,
  ) async {
    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final source = TestStorage();
    source.profile = (name: 'Toko Asal', category: 'Kopi');
    await source.recordCash(CashKind.capital, 25000, 'Modal awal');
    await source.writeItem(null, 'Kopi', 4, costPrice: 5000, salePrice: 8000);
    final backupJson = await source.exportBackupJson();

    final target = TestStorage();
    await target.recordCash(CashKind.capital, 5000, 'Modal kecil');

    await tester.pumpWidget(StoklyApp(storage: target));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();

    final profileList = find.descendant(
      of: find.byType(ShopProfileScreen),
      matching: find.byType(ListView),
    );

    await tester.drag(profileList, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ekspor data'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan file (.json)'), findsOneWidget);
    await tester.tap(find.text('Salin ke clipboard'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(copiedText, contains('"name": "Toko Uji"'));
    expect(copiedText, contains('"amount": 5000'));
    expect(find.text('Cadangan data disalin ke clipboard.'), findsOneWidget);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Impor data'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      backupJson,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Impor data'));
    await tester.pumpAndSettle();

    expect(find.text('Toko Asal'), findsOneWidget);
    expect(find.text('Rp 25.000'), findsNWidgets(3));
  });

  test('migrates stock once and persists stock and cash in SQLite', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          'inventory': '[{"name":"Teh","quantity":2}]',
        });
    sqfliteFfiInit();
    final storage = StoklyStorage(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(() async => (await storage.database).close());
    expect(await storage.shop(), isNull);
    const shop = (name: 'Toko Uji', category: 'Sembako');
    await storage.createShop(shop, 5000);
    expect(await storage.shop(), shop);
    await expectLater(
      storage.createShop(shop, 5000),
      throwsA(isA<DatabaseException>()),
    );
    expect((await storage.cash()).single['amount'], 5000);
    final migrated = (await storage.items()).single;
    expect(migrated['name'], 'Teh');
    expect(migrated['cost_price'], isNull);
    await storage.writeItem(
      migrated['id'] as int,
      'Teh',
      4,
      costPrice: 2000,
      salePrice: 3500,
    );
    expect((await storage.items()).single['cost_price'], 2000);
    expect((await storage.items()).single['sale_price'], 3500);
    expect((await storage.items()).single['quantity'], 4);
    for (final kind in CashKind.values) {
      await storage.recordCash(kind, 1000, kind.label);
    }
    expect((await storage.cash()).map((row) => row['kind']), [
      'expense',
      'income',
      'capital',
      'capital',
    ]);
  });

  test(
    'upgrades v2 inventory without assigning prices to existing items',
    () async {
      sqfliteFfiInit();
      final directory = await Directory.systemTemp.createTemp(
        'stokly-upgrade-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/stokly.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT NOT NULL, quantity INTEGER NOT NULL)',
            );
            await db.execute(
              'CREATE TABLE cash (id INTEGER PRIMARY KEY, kind TEXT NOT NULL, amount INTEGER NOT NULL, note TEXT NOT NULL, created_at TEXT NOT NULL)',
            );
            await db.insert('cash', {
              'kind': 'income',
              'amount': 7000,
              'note': 'Transaksi lama',
              'created_at': '2026-12-14T00:00:00Z',
            });
            await db.insert('items', {'name': 'Kopi', 'quantity': 4});
          },
        ),
      );
      await old.close();

      final storage = StoklyStorage(factory: databaseFactoryFfi, path: path);
      addTearDown(() async => (await storage.database).close());
      final item = (await storage.items()).single;
      expect(item['name'], 'Kopi');
      expect(item['quantity'], 4);
      expect(item['cost_price'], isNull);
      expect(item['sale_price'], isNull);
      expect(item['photo'], isNull);
      final legacy = (await storage.cash()).single;
      expect(legacy['amount'], 7000);
      expect(legacy['origin'], isNull);
      expect(legacy['cost_of_goods'], isNull);
      await storage.writeItem(
        item['id'] as int,
        'Kopi',
        4,
        costPrice: 4000,
        salePrice: 6000,
      );
      expect((await storage.items()).single['sale_price'], 6000);
      final photo = Uint8List.fromList([1, 2, 3]);
      await storage.writeItem(
        item['id'] as int,
        'Kopi',
        4,
        photo: (bytes: photo),
      );
      expect((await storage.items()).single['photo'], photo);
      expect(
        (await storage.items(includePhotos: false)).single.containsKey('photo'),
        isFalse,
      );
      await storage.writeItem(item['id'] as int, 'Kopi', 5);
      expect((await storage.items()).single['photo'], photo);
      await storage.writeItem(
        item['id'] as int,
        'Kopi',
        5,
        photo: (bytes: null),
      );
      expect((await storage.items()).single['photo'], isNull);
    },
  );

  testWidgets('sets up a store and opens its dashboard on relaunch', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final storage = TestStorage()..profile = null;
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    expect(find.text('Siapkan toko Anda'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Toko Pagi');
    await tester.enterText(fields.at(1), 'Sembako');
    await tester.enterText(fields.at(2), '50000');
    await tester.ensureVisible(find.text('Simpan dan mulai'));
    await tester.tap(find.text('Simpan dan mulai'));
    await tester.pumpAndSettle();
    expect(find.text('Toko Pagi'), findsOneWidget);
    expect((await storage.cash()).single['amount'], 50000);
    await tester.pump();
    expect(find.text('Rp 50.000'), findsNWidgets(3));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    expect(find.text('Siapkan toko Anda'), findsNothing);
    expect(find.text('Toko Pagi'), findsOneWidget);
  });

  testWidgets('swipes left and right across navigation pages', (tester) async {
    final storage = TestStorage();
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    expect(find.text('Saldo kas'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Stok barang'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Total modal'), findsWidgets);

    await tester.fling(find.byType(PageView), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Stok barang'), findsOneWidget);
  });

  testWidgets('edits initial capital and refreshes dashboard totals', (
    tester,
  ) async {
    final storage = TestStorage();
    await storage.recordCash(CashKind.capital, 10000, 'Modal awal');
    await storage.recordCash(CashKind.expense, 2000, 'Biaya');
    final before = (await storage.cash()).first;
    final originalDate = before['created_at'];
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.payments_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ubah modal'));
    await tester.pumpAndSettle();
    expect(find.text('10.000'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '25000');
    final note = find
        .descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        )
        .last;
    await tester.enterText(note, 'Koreksi modal awal');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    final capital = (await storage.cash())
        .where((row) => row['kind'] == 'capital')
        .single;
    expect(capital['amount'], 25000);
    expect(capital['created_at'], originalDate);
    expect(find.textContaining('Koreksi modal awal'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.space_dashboard_outlined));
    await tester.pumpAndSettle();
    final remaining = find.ancestor(
      of: find.text('Sisa modal'),
      matching: find.byType(Card),
    );
    expect(
      find.descendant(of: remaining, matching: find.text('Rp 23.000')),
      findsOneWidget,
    );
  });

  testWidgets('edits expense and refreshes dashboard totals', (tester) async {
    final storage = TestStorage();
    await storage.recordCash(CashKind.capital, 10000, 'Modal');
    await storage.recordCash(CashKind.expense, 2000, 'Listrik');
    final originalDate = (await storage.cash()).first['created_at'];

    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_circle_up_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ubah pengeluaran'));
    await tester.pumpAndSettle();
    expect(find.text('2.000'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '3500');
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ).last,
      'Listrik & air',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    final expense = (await storage.cash())
        .where((row) => row['kind'] == 'expense')
        .single;
    expect(expense['amount'], 3500);
    expect(expense['created_at'], originalDate);
    expect(find.textContaining('Listrik & air'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.space_dashboard_outlined));
    await tester.pumpAndSettle();
    final remaining = find.ancestor(
      of: find.text('Sisa modal'),
      matching: find.byType(Card),
    );
    expect(
      find.descendant(of: remaining, matching: find.text('Rp 6.500')),
      findsOneWidget,
    );
  });

  testWidgets('edits income and refreshes dashboard totals', (tester) async {
    final storage = TestStorage();
    await storage.recordCash(CashKind.capital, 10000, 'Modal');
    await storage.recordCash(CashKind.income, 4000, 'Penjualan');
    final originalDate = (await storage.cash()).first['created_at'];

    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_circle_down_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ubah penjualan'));
    await tester.pumpAndSettle();
    expect(find.text('4.000'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '7500');
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ).last,
      'Penjualan tunai',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    final income = (await storage.cash())
        .where((row) => row['kind'] == 'income')
        .single;
    expect(income['amount'], 7500);
    expect(income['created_at'], originalDate);
    expect(find.textContaining('Penjualan tunai'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.space_dashboard_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Rp 17.500'), findsOneWidget);
  });

  testWidgets('records cash categories and displays their balance', (
    tester,
  ) async {
    final storage = TestStorage();
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    expect(find.text('Saldo kas'), findsOneWidget);

    final amounts = {
      CashKind.capital: '10000',
      CashKind.income: '5000',
      CashKind.expense: '2000',
    };
    final icons = {
      CashKind.capital: Icons.payments_outlined,
      CashKind.income: Icons.arrow_circle_down_outlined,
      CashKind.expense: Icons.arrow_circle_up_outlined,
    };
    for (final kind in CashKind.values) {
      await tester.tap(find.byIcon(icons[kind]!));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tambah ${kind.label.toLowerCase()}'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), amounts[kind]!);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada transaksi'), findsNothing);
    }
    await tester.tap(find.byIcon(Icons.space_dashboard_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Rp 13.000'), findsOneWidget);
    final totalModal = find.ancestor(
      of: find.text('Total modal'),
      matching: find.byType(Card),
    );
    final sisaModal = find.ancestor(
      of: find.text('Sisa modal'),
      matching: find.byType(Card),
    );
    expect(
      find.descendant(of: totalModal, matching: find.text('Rp 10.000')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sisaModal, matching: find.text('Rp 8.000')),
      findsOneWidget,
    );

    expect(find.text('Keuntungan'), findsOneWidget);
    expect(find.text('Kerugian'), findsOneWidget);
    expect(find.text('Rp 3.000'), findsOneWidget);
  });

  testWidgets('dashboard displays capital in stock items', (tester) async {
    final storage = TestStorage();
    await storage.writeItem(null, 'Kopi', 4, costPrice: 5000, salePrice: 8000);
    await storage.writeItem(null, 'Gula', 2, costPrice: 10000, salePrice: 12000);
    await storage.writeItem(null, 'Teh', 0, salePrice: 5000);

    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    final stockCapitalCard = find.ancestor(
      of: find.text('Modal dalam barang'),
      matching: find.byType(Card),
    );
    expect(
      find.descendant(of: stockCapitalCard, matching: find.text('Rp 40.000')),
      findsOneWidget,
    );
  });

  testWidgets('dashboard displays item sales report including archived items', (
    tester,
  ) async {
    final storage = TestStorage();
    await storage.writeItem(null, 'Kopi', 5, costPrice: 5000, salePrice: 8000);
    await storage.writeItem(null, 'Gula', 2, costPrice: 10000, salePrice: 9000);
    await storage.writeItem(null, 'Teh', 1, costPrice: 3000, salePrice: 5000);
    await storage.recordSale(itemId: 1, quantity: 3, unitPrice: 8000);
    await storage.recordSale(itemId: 2, quantity: 2, unitPrice: 9000);
    await storage.setItemArchived(2, true);

    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Total'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Laporan penjualan barang'), findsOneWidget);
    expect(find.text('Kopi'), findsOneWidget);
    expect(find.text('3 PCS'), findsOneWidget);
    expect(find.text('+Rp 9.000'), findsOneWidget);
    expect(find.text('Gula'), findsOneWidget);
    expect(find.text('Arsip'), findsOneWidget);
    expect(find.text('2 PCS'), findsOneWidget);
    expect(find.text('−Rp 2.000'), findsOneWidget);
    expect(find.text('Teh'), findsOneWidget);
    expect(find.text('0 PCS'), findsOneWidget);
    expect(find.text('5 PCS'), findsOneWidget);
    expect(find.text('+Rp 7.000'), findsOneWidget);
  });

  testWidgets(
    'dashboard uses recorded sale costs and excludes inventory purchases',
    (tester) async {
      final rows = (await tester.runAsync(() async {
        sqfliteFfiInit();
        final storage = StoklyStorage(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
        );
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.empty();
        try {
          await storage.createShop((
            name: 'Toko Uji',
            category: 'Sembako',
          ), 100000);
          await storage.recordPurchase(
            itemName: 'Kopi',
            quantity: 10,
            unitCost: 4000,
            salePrice: 6000,
          );
          final id = (await storage.items()).single['id'] as int;
          await storage.recordSale(itemId: id, quantity: 2, unitPrice: 6000);
          await storage.writeItem(id, 'Kopi', 8, costPrice: 5000);
          await storage.recordCash(CashKind.expense, 1000, 'Biaya operasional');
          return await storage.cash();
        } finally {
          await (await storage.database).close();
        }
      }))!;
      expect(rows[1]['origin'], CashOrigin.sale.name);
      expect(rows[1]['cost_of_goods'], 8000);
      expect(rows[2]['origin'], CashOrigin.purchase.name);
      final screenStorage = TestStorage();
      screenStorage._cash.addAll(rows);

      await tester.pumpWidget(StoklyApp(storage: screenStorage));
      await tester.pumpAndSettle();
      final gain = find.ancestor(
        of: find.text('Keuntungan'),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(of: gain, matching: find.text('Rp 3.000')),
        findsOneWidget,
      );
      expect(find.text('Rp 71.000'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await screenStorage.recordCash(CashKind.expense, 5000, 'Biaya tambahan');
      screenStorage._cash.add({
        'kind': CashKind.income.name,
        'amount': 9000,
        'note': 'Transaksi lama',
        'created_at': '2026-12-14T00:00:00Z',
      });
      await tester.pumpWidget(StoklyApp(storage: screenStorage));
      await tester.pumpAndSettle();
      final loss = find.ancestor(
        of: find.text('Kerugian'),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(of: loss, matching: find.text('Rp 2.000')),
        findsOneWidget,
      );
      expect(
        find.textContaining('1 transaksi belum masuk laba rugi'),
        findsOneWidget,
      );
    },
  );

  testWidgets('adds, edits, reloads, and deletes stock', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();

    final storage = TestStorage();
    await openInventory(tester, storage);
    expect(find.text('Belum ada barang'), findsOneWidget);

    await tester.tap(find.byTooltip('Tambah barang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan nama barang.'), findsOneWidget);
    expect(find.text('Masukkan jumlah stok yang valid.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '  Kopi  ');
    await tester.enterText(find.byType(TextFormField).at(1), '5000');
    await tester.enterText(find.byType(TextFormField).at(2), '7500');
    await tester.enterText(find.byType(TextFormField).last, '12');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Kopi'), findsOneWidget);
    expect(find.text('12 PCS'), findsOneWidget);
    expect(find.text('Nama'), findsOneWidget);
    expect(find.text('Harga modal'), findsOneWidget);
    expect(find.text('Harga jual'), findsOneWidget);
    expect(find.text('Stok'), findsOneWidget);
    expect(find.text('Rp 5.000'), findsOneWidget);
    expect(find.text('Rp 7.500'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Rp 60.000'), findsOneWidget);
    expect(find.text('Rp 90.000'), findsOneWidget);

    await tester.tap(find.text('Kopi'));
    await tester.pumpAndSettle();
    expect(find.text('5.000'), findsOneWidget);
    expect(find.text('7.500'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, '-2');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan jumlah stok yang valid.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, '0');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('0 PCS'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await openInventory(tester, storage);
    expect(find.text('Kopi'), findsOneWidget);
    expect(find.text('0 PCS'), findsOneWidget);

    await tester.tap(find.byTooltip('Hapus Kopi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada barang'), findsOneWidget);
  });

  testWidgets('records income from sold items and deducts stock', (
    tester,
  ) async {
    final storage = TestStorage();
    await storage.writeItem(null, 'Kopi', 10, costPrice: 5000, salePrice: 8000);
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_circle_down_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tambah penjualan'));
    await tester.pumpAndSettle();

    expect(find.text('Dari barang'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '3');
    await tester.pumpAndSettle();
    expect(find.text('Rp 24.000'), findsOneWidget);

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Rp 24.000'), findsNWidgets(2));
    expect(find.textContaining('3x Kopi'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.inventory_outlined));
    await tester.pumpAndSettle();
    expect(find.text('7 PCS'), findsOneWidget);
  });

  testWidgets('out-of-stock items cannot be selected for income', (
    tester,
  ) async {
    final storage = TestStorage();
    await storage.writeItem(null, 'Gula', 0, costPrice: 10000, salePrice: 12000);
    await storage.writeItem(null, 'Kopi', 5, costPrice: 5000, salePrice: 8000);
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_circle_down_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tambah penjualan'));
    await tester.pumpAndSettle();

    expect(find.text('Kopi (5 PCS)'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();

    expect(find.text('Gula (Habis)'), findsOneWidget);
    await tester.tap(find.text('Gula (Habis)'));
    await tester.pumpAndSettle();

    expect(find.text('Gula (Habis)'), findsOneWidget);
  });

  testWidgets('adds a first inventory item from an expense', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final storage = TestStorage();
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_circle_up_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tambah pengeluaran'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Barang baru'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    expect(tester.getSize(fields.first).width, greaterThanOrEqualTo(250));
    await tester.enterText(fields.at(0), 'Kopi');
    expect(find.text('Nama barang'), findsOneWidget);
    expect(find.text('Harga modal'), findsOneWidget);
    expect(find.text('Harga jual'), findsOneWidget);
    expect(find.text('Jumlah stok'), findsOneWidget);
    expect(find.text('Pilih foto'), findsOneWidget);
    await tester.enterText(fields.at(1), '10.000');
    await tester.enterText(fields.at(2), '15000');
    await tester.enterText(fields.at(3), '3');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    final item = (await storage.items()).single;
    expect(item['name'], 'Kopi');
    expect(item['quantity'], 3);
    expect(item['cost_price'], 10000);
    expect(item['sale_price'], 15000);
    expect((await storage.cash()).single['amount'], 30000);
    expect(find.textContaining('3x Kopi'), findsOneWidget);
  });

  testWidgets('records expense from purchased items and adds to stock', (
    tester,
  ) async {
    final storage = TestStorage();
    await storage.writeItem(
      null,
      'Gula',
      2,
      costPrice: 12000,
      salePrice: 15000,
    );
    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_circle_up_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tambah pengeluaran'));
    await tester.pumpAndSettle();

    expect(find.text('Beli barang'), findsOneWidget);
    expect(find.text('Barang baru'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '5');
    await tester.pumpAndSettle();
    expect(find.text('Rp 60.000'), findsOneWidget);

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Rp 60.000'), findsNWidgets(2));
    expect(find.textContaining('5x Gula'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.inventory_outlined));
    await tester.pumpAndSettle();
    expect(find.text('7 PCS'), findsOneWidget);
  });

  testWidgets('archives and unarchives out-of-stock items', (tester) async {
    final storage = TestStorage();
    await storage.writeItem(null, 'Gula', 0, costPrice: 10000, salePrice: 12000);
    await storage.writeItem(null, 'Kopi', 5, costPrice: 5000, salePrice: 8000);

    await openInventory(tester, storage);
    expect(find.text('Gula'), findsOneWidget);
    expect(find.byTooltip('Arsipkan Kopi'), findsNothing);

    await tester.tap(find.byTooltip('Arsipkan Gula'));
    await tester.pumpAndSettle();

    expect(find.text('Gula'), findsNothing);
    expect(find.text('Diarsipkan (1)'), findsOneWidget);

    await tester.tap(find.text('Diarsipkan (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Gula'), findsOneWidget);

    await tester.tap(find.byTooltip('Pulihkan Gula'));
    await tester.pumpAndSettle();
    expect(find.text('Gula'), findsOneWidget);
    expect(find.text('Semua (2)'), findsOneWidget);
  });

  testWidgets('external activity suppresses AppLock lifecycle lock', (
    tester,
  ) async {
    final lock = AppLock();
    await lock.setPin('246810');
    lock.dispose();
    final storage = TestStorage();

    await tester.pumpWidget(StoklyApp(storage: storage));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '246810');
    await tester.tap(find.text('Buka kunci'));
    await tester.pumpAndSettle();
    expect(find.text('Stokly terkunci'), findsNothing);

    await AppLock.runExternalActivity(() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    });
    expect(find.text('Stokly terkunci'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Stokly terkunci'), findsOneWidget);
  });

  test(
    'SQLite weighted average restock, synced sale/purchase edits, and delete rollback',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      sqfliteFfiInit();
      final storage = StoklyStorage(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(() async => (await storage.database).close());

      await storage.createShop((name: 'Toko Uji', category: 'Sembako'), 100000);
      await storage.recordPurchase(
        itemName: 'Kopi',
        quantity: 2,
        unitCost: 4000,
        salePrice: 8000,
      );
      // Restock 2 more at 6000 -> weighted average should be 5000, sale_price updated to 9000.
      await storage.recordPurchase(
        itemId: 1,
        quantity: 2,
        unitCost: 6000,
        salePrice: 9000,
      );
      var item = (await storage.items()).single;
      expect(item['quantity'], 4);
      expect(item['cost_price'], 5000);
      expect(item['sale_price'], 9000);

      // Record sale of 3 units at 9000 -> stock 1, COGS 15000.
      await storage.recordSale(itemId: 1, quantity: 3, unitPrice: 9000);
      final saleId = (await storage.cash()).first['id'] as int;
      expect((await storage.items()).single['quantity'], 1);

      // Synced edit sale: change qty from 3 to 2, unitPrice to 10000 -> stock 2, COGS 10000.
      await storage.updateSale(
        id: saleId,
        quantity: 2,
        unitPrice: 10000,
        note: 'Diskon batal',
      );
      expect((await storage.items()).single['quantity'], 2);
      var saleRow = (await storage.cash()).first;
      expect(saleRow['amount'], 20000);
      expect(saleRow['quantity'], 2);
      expect(saleRow['cost_of_goods'], 10000);
      expect(saleRow['note'], '2x Kopi · Diskon batal');

      // Delete sale with stock rollback -> stock returns to 4.
      await storage.deleteCash(saleId, adjustStock: true);
      expect((await storage.items()).single['quantity'], 4);

      // Edit restock purchase: change qty from 2 to 3 -> stock becomes 5.
      final purchaseId = (await storage.cash()).first['id'] as int;
      await storage.updatePurchase(id: purchaseId, quantity: 3, unitCost: 6000);
      expect((await storage.items()).single['quantity'], 5);

      // Delete restock purchase with stock rollback -> stock becomes 2.
      await storage.deleteCash(purchaseId, adjustStock: true);
      expect((await storage.items()).single['quantity'], 2);

      // Archive after selling all 2 units, then auto-unarchive when quantity edited > 0.
      await storage.recordSale(itemId: 1, quantity: 2, unitPrice: 9000);
      await storage.setItemArchived(1, true);
      expect(await storage.items(), isEmpty);
      await storage.writeItem(1, 'Kopi', 1, costPrice: 5000, salePrice: 9000);
      item = (await storage.items()).single;
      expect(item['archived'], 0);
      expect(item['quantity'], 1);
    },
  );

  testWidgets(
    'edits and deletes stock-linked sale in UI with synced stock rollback',
    (tester) async {
      final storage = TestStorage();
      await storage.writeItem(null, 'Kopi', 5, costPrice: 4000, salePrice: 7000);
      await storage.recordSale(itemId: 1, quantity: 3, unitPrice: 7000);

      await tester.pumpWidget(StoklyApp(storage: storage));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_circle_down_outlined));
      await tester.pumpAndSettle();

      // Synced edit: reduce sold qty from 3 to 1.
      await tester.tap(find.byTooltip('Ubah penjualan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Perubahan jumlah otomatis menyesuaikan stok barang.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextFormField).first, '1');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect((await storage.items()).single['quantity'], 4);
      expect(find.textContaining('1x Kopi'), findsOneWidget);

      // Delete sale with stock rollback -> stock returns to 5.
      await tester.tap(find.byTooltip('Hapus penjualan'));
      await tester.pumpAndSettle();
      expect(find.text('Kembalikan stok barang (+1 PCS)'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pumpAndSettle();

      expect((await storage.items()).single['quantity'], 5);
      expect(find.text('Belum ada transaksi'), findsOneWidget);
    },
  );

  testWidgets(
    'prevents duplicate item names and retains deleted items in sales report',
    (tester) async {
      final storage = TestStorage();
      await storage.writeItem(null, 'Kopi', 2, costPrice: 4000, salePrice: 7000);
      await storage.recordSale(itemId: 1, quantity: 2, unitPrice: 7000);

      await openInventory(tester, storage);
      await tester.tap(find.byTooltip('Tambah barang'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'kopi');
      await tester.enterText(find.byType(TextFormField).at(1), '4000');
      await tester.enterText(find.byType(TextFormField).at(2), '7000');
      await tester.enterText(find.byType(TextFormField).last, '3');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Nama barang sudah digunakan.'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      // Deleting an item with sales history warns and offers Arsipkan, or deletes cleanly.
      await tester.tap(find.byTooltip('Hapus Kopi'));
      await tester.pumpAndSettle();
      expect(find.text('Arsipkan'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pumpAndSettle();

      // Go back to Dashboard: sales report still shows deleted Kopi so totals match!
      await tester.tap(find.byIcon(Icons.space_dashboard_outlined));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Dihapus'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Kopi'), findsOneWidget);
      expect(find.text('Dihapus'), findsOneWidget);
      expect(find.text('+Rp 6.000'), findsNWidgets(2));
    },
  );

  testWidgets(
    'requires PIN when importing backup from profile and updates header immediately',
    (tester) async {
      final lock = AppLock();
      await lock.setPin('246810');
      lock.dispose();

      final source = TestStorage()
        ..profile = (name: 'Toko Impor', category: 'Kopi');
      final backupJson = await source.exportBackupJson();

      final target = TestStorage();
      await tester.pumpWidget(StoklyApp(storage: target));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '246810');
      await tester.tap(find.text('Buka kunci'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Profil'));
      await tester.pumpAndSettle();

      // Saving profile updates the header inside ShopProfileScreen immediately.
      await tester.enterText(find.byType(TextFormField).first, 'Toko Segar');
      await tester.tap(find.text('Simpan profil'));
      await tester.pumpAndSettle();
      expect(find.text('Toko Segar'), findsNWidgets(2));

      final profileList = find.descendant(
        of: find.byType(ShopProfileScreen),
        matching: find.byType(ListView),
      );
      await tester.drag(profileList, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Impor data'));
      await tester.pumpAndSettle();

      final dialogFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(dialogFields.first, backupJson);
      await tester.enterText(dialogFields.last, '000000');
      await tester.tap(find.widgetWithText(FilledButton, 'Impor data'));
      await tester.pumpAndSettle();
      expect(find.text('PIN salah.'), findsOneWidget);

      await tester.enterText(dialogFields.last, '246810');
      await tester.tap(find.widgetWithText(FilledButton, 'Impor data'));
      await tester.pumpAndSettle();
      expect(find.text('Toko Impor'), findsOneWidget);
    },
  );

  testWidgets(
    'allows blank initial capital on setup and supports dashboard card navigation',
    (tester) async {
      final storage = TestStorage()..profile = null;
      await tester.pumpWidget(StoklyApp(storage: storage));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Toko Kosong');
      await tester.enterText(fields.at(1), 'Umum');
      // Leave capital blank -> defaults to 0.
      await tester.ensureVisible(find.text('Simpan dan mulai'));
      await tester.tap(find.text('Simpan dan mulai'));
      await tester.pumpAndSettle();

      expect(find.text('Toko Kosong'), findsOneWidget);
      expect(await storage.cash(), isEmpty);

      // Tap "Modal dalam barang" card on Dashboard to jump to Barang tab.
      await tester.tap(find.text('Modal dalam barang'));
      await tester.pumpAndSettle();
      expect(find.text('Stok barang'), findsOneWidget);
    },
  );

  testWidgets(
    'records quick income/expense from dashboard and shows grouped daily ledger',
    (tester) async {
      final storage = TestStorage();
      await storage.writeItem(null, 'Gula', 2, costPrice: 10000, salePrice: 13000);
      await tester.pumpWidget(StoklyApp(storage: storage));
      await tester.pumpAndSettle();

      // Quick action: record operational expense from Dashboard.
      await tester.tap(find.text('Catat pengeluaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manual'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '15000');
      await tester.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .last,
        'Listrik toko',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      // Recent cash section on Dashboard shows the recorded expense.
      await tester.scrollUntilVisible(
        find.text('Catatan terbaru'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Listrik toko'), findsOneWidget);
      expect(find.text('−Rp 15.000'), findsOneWidget);

      // Add a stock purchase expense too, then verify breakdown & daily group on Pengeluaran tab.
      await storage.recordPurchase(itemId: 1, quantity: 3, unitCost: 10000);
      await tester.tap(find.byIcon(Icons.arrow_circle_up_outlined));
      await tester.pumpAndSettle();

      expect(
        find.text('Beli stok Rp 30.000 · Operasional Rp 15.000'),
        findsOneWidget,
      );
      expect(find.text('Beli stok'), findsOneWidget);
      expect(find.text('Operasional'), findsOneWidget);
      expect(find.text('14 Des 2026'), findsOneWidget);
      expect(find.text('−Rp 45.000'), findsOneWidget);
    },
  );

  test(
    'SQLite stores customer name, partial sale payments, settlements, and backup round-trip',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      sqfliteFfiInit();
      final storage = StoklyStorage(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(() async => (await storage.database).close());

      await storage.createShop((name: 'Butik Melati', category: 'Pakaian'), 50000);
      await storage.writeItem(
        null,
        'Kemeja Flanel',
        5,
        costPrice: 60000,
        salePrice: 100000,
      );
      await storage.recordSale(
        itemId: 1,
        quantity: 1,
        unitPrice: 100000,
        customerName: 'Ibu Rina',
        paidAmount: 30000,
        note: 'DP dulu',
      );
      var sale = (await storage.cash()).first;
      expect(sale['customer_name'], 'Ibu Rina');
      expect(sale['amount'], 100000);
      expect(sale['paid_amount'], 30000);
      expect(cashPaidAmount(sale), 30000);
      expect(cashRemainingAmount(sale), 70000);

      // Partial installment of 40000 -> paid 70000, remaining 30000.
      await storage.addSalePayment(id: sale['id'] as int, payment: 40000);
      sale = (await storage.cash()).first;
      expect(cashPaidAmount(sale), 70000);
      expect(cashRemainingAmount(sale), 30000);

      // Backup export & import preserves customer_name and paid_amount.
      final backup = await storage.exportBackupJson();
      final parsed = decodeStoklyBackup(backup);
      final importedSale = parsed.cash.last;
      expect(importedSale['customer_name'], 'Ibu Rina');
      expect(importedSale['paid_amount'], 70000);

      // Final settlement of 30000 -> paid 100000, remaining 0.
      await storage.addSalePayment(id: sale['id'] as int, payment: 30000);
      sale = (await storage.cash()).first;
      expect(cashPaidAmount(sale), 100000);
      expect(cashRemainingAmount(sale), 0);
    },
  );

  testWidgets(
    'records unpaid sale with customer name & partial payment, then settles in Penjualan',
    (tester) async {
      final storage = TestStorage();
      await storage.recordCash(CashKind.capital, 50000, 'Modal awal');
      await storage.writeItem(
        null,
        'Gamis Katun',
        3,
        costPrice: 60000,
        salePrice: 100000,
      );

      await tester.pumpWidget(StoklyApp(storage: storage));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_circle_down_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tambah penjualan'));
      await tester.pumpAndSettle();

      // Default status is Lunas; switch to Belum lunas and input partial payment + customer name.
      expect(find.text('Lunas'), findsOneWidget);
      await tester.tap(find.text('Belum lunas'));
      await tester.pumpAndSettle();

      final paidField = find.widgetWithText(TextFormField, 'Sudah dibayar (Rp)');
      await tester.enterText(paidField, '40000');
      await tester.pumpAndSettle();
      expect(find.text('Rp 60.000'), findsOneWidget);

      final customerField = find.widgetWithText(
        TextField,
        'Nama pembeli (opsional)',
      );
      await tester.enterText(customerField, 'Ibu Rina');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      // Penjualan list displays customer name, Belum lunas status, partial summary, and Bayar button.
      expect(find.text('Ibu Rina'), findsOneWidget);
      expect(find.text('Belum lunas'), findsOneWidget);
      expect(find.text('Belum lunas (1)'), findsOneWidget);
      expect(find.text('Dibayar Rp 40.000'), findsOneWidget);
      expect(find.text('Sisa Rp 60.000'), findsOneWidget);
      expect(
        find.text('Tagihan Rp 100.000 · Belum lunas Rp 60.000'),
        findsOneWidget,
      );

      // Dashboard shows real cash balance (50k + 40k = 90k), Belum lunas (60k), and full profit (40k).
      await tester.tap(find.byIcon(Icons.space_dashboard_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Rp 90.000'), findsOneWidget);
      final unpaidCard = find.ancestor(
        of: find.text('Belum lunas'),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(of: unpaidCard, matching: find.text('Rp 60.000')),
        findsOneWidget,
      );

      // Tap Belum lunas card to jump back to Penjualan and record partial installment Rp 20.000.
      await tester.tap(find.text('Belum lunas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bayar'));
      await tester.pumpAndSettle();
      expect(find.text('Catat pembayaran'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nominal pembayaran (Rp)'),
        '20000',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Dibayar Rp 60.000'), findsOneWidget);
      expect(find.text('Sisa Rp 40.000'), findsOneWidget);

      // Let the confirmation snackbar dismiss before tapping Bayar again.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Settle the remaining Rp 40.000 (prefilled by default) -> becomes Lunas!
      await tester.tap(find.text('Bayar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Lunas'), findsOneWidget);
      expect(find.text('Bayar'), findsNothing);
    },
  );

  testWidgets(
    'supports quantity stepper, DP 50% shortcut, and copy unpaid bill summary',
    (tester) async {
      String? copiedBill;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedBill = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final storage = TestStorage();
      await storage.writeItem(
        null,
        'Kaos Oversize',
        5,
        costPrice: 50000,
        salePrice: 80000,
      );

      await tester.pumpWidget(StoklyApp(storage: storage));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Catat penjualan'));
      await tester.pumpAndSettle();

      // Use + stepper to increment quantity from 1 to 2 (total Rp 160.000).
      await tester.tap(find.byTooltip('Tambah jumlah'));
      await tester.pumpAndSettle();
      expect(find.text('Rp 160.000'), findsOneWidget);

      // Select Belum lunas and tap DP 50% shortcut (Rp 80.000).
      await tester.tap(find.text('Belum lunas'));
      await tester.pumpAndSettle();
      final dp50 = find.text('DP 50% (Rp 80.000)');
      await tester.ensureVisible(dp50);
      await tester.pumpAndSettle();
      await tester.tap(dp50);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nama pembeli (opsional)'),
        'Siti',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      // Tap Belum lunas card on Dashboard -> jumps to Penjualan filtered to Belum lunas.
      await tester.tap(find.text('Belum lunas'));
      await tester.pumpAndSettle();
      expect(find.text('Siti'), findsOneWidget);

      // Tap Salin tagihan button and verify clipboard text.
      await tester.tap(find.byTooltip('Salin tagihan'));
      await tester.pumpAndSettle();
      expect(copiedBill, contains('Pembeli: Siti'));
      expect(copiedBill, contains('Total: Rp 160.000'));
      expect(copiedBill, contains('Sudah dibayar: Rp 80.000'));
      expect(copiedBill, contains('Sisa tagihan: Rp 80.000'));
    },
  );
}

Future<void> openInventory(WidgetTester tester, TestStorage storage) async {
  await tester.pumpWidget(StoklyApp(storage: storage));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.inventory_outlined).first);
  await tester.pumpAndSettle();
}

class TestStorage extends StoklyStorage {
  TestStorage() : super(factory: databaseFactoryFfi);

  ShopProfile? profile = (name: 'Toko Uji', category: 'Sembako');

  @override
  Future<ShopProfile?> shop() async => profile;

  @override
  Future<void> resetAllData() async {
    profile = null;
    _items.clear();
    _cash.clear();
  }

  @override
  Future<void> updateShop(ShopProfile profile) async {
    this.profile = profile;
  }

  @override
  Future<void> createShop(ShopProfile profile, int capital) async {
    this.profile = profile;
    if (capital > 0) await recordCash(CashKind.capital, capital, 'Modal awal');
  }

  final _items = <int, Map<String, Object?>>{};
  int _nextId = 1;
  final _cash = <Map<String, Object?>>[];

  @override
  Future<int> itemCount() async => _items.length;

  @override
  Future<List<Map<String, Object?>>> cash() async => _cash;

  @override
  Future<void> recordCash(
    CashKind kind,
    int amount,
    String note, {
    String? customerName,
    int? paidAmount,
  }) async {
    final trimmedCustomer = customerName?.trim() ?? '';
    _cash.add({
      'id': _cash.length + 1,
      'kind': kind.name,
      'origin': CashOrigin.manual.name,
      'amount': amount,
      'note': note,
      if (trimmedCustomer.isNotEmpty) 'customer_name': trimmedCustomer,
      if (kind == CashKind.income) 'paid_amount': paidAmount ?? amount,
      'created_at': DateTime.utc(2026, 12, 14).toIso8601String(),
    });
  }

  @override
  Future<void> updateCapital({
    required int id,
    required int amount,
    required String note,
  }) => _updateCash(id, CashKind.capital, amount, note);

  @override
  Future<void> updateIncome({
    required int id,
    required int amount,
    required String note,
    String? customerName,
    int? paidAmount,
  }) async {
    final row = _cash.singleWhere(
      (row) => row['id'] == id && row['kind'] == CashKind.income.name,
    );
    final trimmedCustomer = customerName?.trim() ?? '';
    row['amount'] = amount;
    row['note'] = note;
    row['customer_name'] = trimmedCustomer.isEmpty ? null : trimmedCustomer;
    row['paid_amount'] = paidAmount ?? amount;
  }

  @override
  Future<void> updateExpense({
    required int id,
    required int amount,
    required String note,
  }) => _updateCash(id, CashKind.expense, amount, note);

  Future<void> _updateCash(
    int id,
    CashKind kind,
    int amount,
    String note,
  ) async {
    final row = _cash.singleWhere(
      (row) => row['id'] == id && row['kind'] == kind.name,
    );
    row['amount'] = amount;
    row['note'] = note;
  }

  @override
  Future<void> updateSale({
    required int id,
    required int quantity,
    required int unitPrice,
    String note = '',
    String? customerName,
    int? paidAmount,
  }) async {
    final row = _cash.singleWhere(
      (r) =>
          r['id'] == id &&
          r['kind'] == CashKind.income.name &&
          r['origin'] == CashOrigin.sale.name,
    );
    final itemId = row['item_id'] as int;
    final oldQty = row['quantity'] as int;
    final item = _items[itemId]!;
    final available = (item['quantity'] as int) + oldQty;
    if (available < quantity) throw StateError('Stok tidak mencukupi.');
    final nextQty = available - quantity;
    item['quantity'] = nextQty;
    if (nextQty > 0) item['archived'] = 0;
    final oldCost = row['cost_of_goods'] as int?;
    final unitCost = oldCost != null
        ? oldCost ~/ oldQty
        : item['cost_price'] as int?;
    final total = quantity * unitPrice;
    final summary = '${quantity}x ${item['name']}';
    final trimmedCustomer = customerName?.trim() ?? '';
    row['amount'] = total;
    row['quantity'] = quantity;
    row['cost_of_goods'] = unitCost == null ? null : quantity * unitCost;
    row['note'] = note.trim().isEmpty ? summary : '$summary · ${note.trim()}';
    row['customer_name'] = trimmedCustomer.isEmpty ? null : trimmedCustomer;
    row['paid_amount'] = paidAmount ?? total;
  }

  @override
  Future<void> addSalePayment({required int id, required int payment}) async {
    final row = _cash.singleWhere(
      (r) => r['id'] == id && r['kind'] == CashKind.income.name,
    );
    final total = row['amount'] as int;
    final currentPaid = cashPaidAmount(row);
    if (payment <= 0 || currentPaid + payment > total) {
      throw StateError('Nominal pembayaran tidak valid.');
    }
    row['paid_amount'] = currentPaid + payment;
  }

  @override
  Future<void> updatePurchase({
    required int id,
    required int quantity,
    required int unitCost,
    String note = '',
  }) async {
    final row = _cash.singleWhere(
      (r) =>
          r['id'] == id &&
          r['kind'] == CashKind.expense.name &&
          r['origin'] == CashOrigin.purchase.name,
    );
    final itemId = row['item_id'] as int;
    final oldQty = row['quantity'] as int;
    final item = _items[itemId]!;
    final nextQty = (item['quantity'] as int) + (quantity - oldQty);
    if (nextQty < 0) throw StateError('Stok tidak mencukupi.');
    item['quantity'] = nextQty;
    if (nextQty > 0) item['archived'] = 0;
    final summary = '${quantity}x ${item['name']}';
    row['amount'] = quantity * unitCost;
    row['quantity'] = quantity;
    row['note'] = note.trim().isEmpty ? summary : '$summary · ${note.trim()}';
  }

  @override
  Future<void> deleteCash(int id, {bool adjustStock = true}) async {
    final index = _cash.indexWhere((row) => row['id'] == id);
    if (index == -1) throw StateError('Transaksi tidak ditemukan.');
    final row = _cash[index];
    final origin = row['origin'] as String?;
    final itemId = row['item_id'] as int?;
    final qty = row['quantity'] as int?;
    if (adjustStock && itemId != null && qty != null && qty > 0) {
      final item = _items[itemId];
      if (item != null) {
        final currentQty = item['quantity'] as int;
        if (origin == CashOrigin.sale.name) {
          item['quantity'] = currentQty + qty;
          item['archived'] = 0;
        } else if (origin == CashOrigin.purchase.name) {
          if (currentQty < qty) throw StateError('Stok tidak mencukupi.');
          item['quantity'] = currentQty - qty;
        }
      }
    }
    _cash.removeAt(index);
  }

  @override
  Future<({int salesCount, int purchaseCount})> itemTransactionCounts(
    int itemId,
  ) async {
    var sales = 0;
    var purchases = 0;
    for (final row in _cash) {
      if (row['item_id'] != itemId) continue;
      if (row['origin'] == CashOrigin.sale.name) sales++;
      if (row['origin'] == CashOrigin.purchase.name) purchases++;
    }
    return (salesCount: sales, purchaseCount: purchases);
  }

  @override
  Future<void> recordSale({
    required int itemId,
    required int quantity,
    required int unitPrice,
    String note = '',
    String? customerName,
    int? paidAmount,
  }) async {
    final item = _items[itemId]!;
    final currentQty = item['quantity'] as int;
    if (currentQty < quantity) {
      throw StateError('Stok tidak mencukupi.');
    }
    item['quantity'] = currentQty - quantity;
    final name = item['name'] as String;
    final summary = '${quantity}x $name';
    final fullNote = note.trim().isEmpty
        ? summary
        : '$summary · ${note.trim()}';
    await recordCash(
      CashKind.income,
      quantity * unitPrice,
      fullNote,
      customerName: customerName,
      paidAmount: paidAmount,
    );
    _cash.last['origin'] = CashOrigin.sale.name;
    _cash.last['item_id'] = itemId;
    _cash.last['quantity'] = quantity;
    if (item['cost_price'] case final int unitCost) {
      _cash.last['cost_of_goods'] = quantity * unitCost;
    }
  }

  @override
  Future<void> recordPurchase({
    int? itemId,
    String? itemName,
    required int quantity,
    required int unitCost,
    int? salePrice,
    Uint8List? photo,
    String note = '',
  }) async {
    late final String name;
    late final int targetItemId;
    if (itemId != null) {
      targetItemId = itemId;
      final item = _items[itemId]!;
      final currentQty = item['quantity'] as int;
      final currentCost = item['cost_price'] as int?;
      item['quantity'] = currentQty + quantity;
      item['cost_price'] = weightedAverageCost(
        currentQuantity: currentQty,
        currentCost: currentCost,
        addedQuantity: quantity,
        addedUnitCost: unitCost,
      );
      if (salePrice != null) item['sale_price'] = salePrice;
      item['archived'] = 0;
      name = item['name'] as String;
    } else {
      name = itemName!.trim();
      targetItemId = _nextId;
      await writeItem(
        null,
        name,
        quantity,
        costPrice: unitCost,
        salePrice: salePrice,
        photo: (bytes: photo),
      );
    }
    final summary = '${quantity}x $name';
    final fullNote = note.trim().isEmpty
        ? summary
        : '$summary · ${note.trim()}';
    await recordCash(CashKind.expense, quantity * unitCost, fullNote);
    _cash.last['origin'] = CashOrigin.purchase.name;
    _cash.last['item_id'] = targetItemId;
    _cash.last['quantity'] = quantity;
  }

  @override
  Future<List<Map<String, Object?>>> items({
    bool includePhotos = true,
    bool includeArchived = false,
  }) async => _items.values
      .where((row) => includeArchived || (row['archived'] as int? ?? 0) == 0)
      .toList();

  @override
  Future<void> setItemArchived(int id, bool archived) async {
    final item = _items[id];
    if (item != null) item['archived'] = archived ? 1 : 0;
  }

  @override
  Future<void> writeItem(
    int? id,
    String name,
    int quantity, {
    int? costPrice,
    int? salePrice,
    ({Uint8List? bytes})? photo,
  }) async {
    final key = id ?? _nextId++;
    _items[key] = {
      'id': key,
      'name': name,
      'quantity': quantity,
      'cost_price': costPrice,
      'sale_price': salePrice,
      'photo': photo == null ? (_items[key]?['photo']) : photo.bytes,
      'archived': id != null && quantity > 0
          ? 0
          : (_items[key]?['archived'] ?? 0),
    };
  }

  @override
  Future<void> deleteItem(int id) async {
    _items.remove(id);
  }

  @override
  Future<({String json, int itemCount, int cashCount})> exportBackup() async =>
      (
        json: encodeStoklyBackup(
          profile: profile,
          items: _items.values.toList(),
          cash: _cash,
        ),
        itemCount: _items.length,
        cashCount: _cash.length,
      );

  @override
  Future<String> exportBackupJson() async => (await exportBackup()).json;

  @override
  Future<ShopProfile> importBackupJson(String rawJson) async {
    final parsed = decodeStoklyBackup(rawJson);
    profile = parsed.profile;
    _items
      ..clear()
      ..addEntries([
        for (final item in parsed.items) MapEntry(item['id'] as int, item),
      ]);
    _nextId = _items.isEmpty
        ? 1
        : _items.keys.reduce((a, b) => a > b ? a : b) + 1;
    _cash
      ..clear()
      ..addAll(parsed.cash);
    return parsed.profile;
  }
}
