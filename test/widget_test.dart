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
  Future<void> recordCash(CashKind kind, int amount, String note) async {
    _cash.add({
      'id': _cash.length + 1,
      'kind': kind.name,
      'origin': CashOrigin.manual.name,
      'amount': amount,
      'note': note,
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
  }) => _updateCash(id, CashKind.income, amount, note);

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
  Future<void> recordSale({
    required int itemId,
    required int quantity,
    required int unitPrice,
    String note = '',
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
    await recordCash(CashKind.income, quantity * unitPrice, fullNote);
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
    if (itemId != null) {
      final item = _items[itemId]!;
      item['quantity'] = (item['quantity'] as int) + quantity;
      item['cost_price'] = unitCost;
      if (salePrice != null) item['sale_price'] = salePrice;
      name = item['name'] as String;
    } else {
      name = itemName!.trim();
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
      'archived': _items[key]?['archived'] ?? 0,
    };
  }

  @override
  Future<void> deleteItem(int id) async {
    _items.remove(id);
  }

  @override
  Future<String> exportBackupJson() async => encodeStoklyBackup(
    profile: profile,
    items: _items.values.toList(),
    cash: _cash,
  );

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
