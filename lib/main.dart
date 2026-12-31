import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'rupiah.dart';
import 'app_lock.dart';
import 'cash.dart';
import 'shop_profile.dart';
import 'stock_item_fields.dart';
import 'stock_item_photo.dart';
import 'storage.dart';
import 'shop_setup.dart';
import 'theme.dart';

void main() => runApp(const StoklyApp());

class StoklyApp extends StatefulWidget {
  const StoklyApp({super.key, this.storage});

  final StoklyStorage? storage;

  @override
  State<StoklyApp> createState() => _StoklyAppState();
}

class _StoklyAppState extends State<StoklyApp> {
  final _lock = AppLock();

  @override
  void initState() {
    super.initState();
    _lock.load();
  }

  @override
  void dispose() {
    _lock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Stokly',
      debugShowCheckedModeBanner: false,
      theme: StoklyTheme.light(),
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: _StoklyTextScaler(mediaQuery.textScaler),
          ),
          child: AppLockGate(lock: _lock, child: child!),
        );
      },
      home: StoklyHome(storage: widget.storage, lock: _lock),
    );
  }
}

class _StoklyTextScaler extends TextScaler {
  const _StoklyTextScaler(this.systemScaler);

  final TextScaler systemScaler;

  @override
  double scale(double fontSize) => systemScaler.scale(fontSize) * 0.93;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _StoklyTextScaler && other.systemScaler == systemScaler;

  @override
  int get hashCode => systemScaler.hashCode;
}

class StoklyHome extends StatefulWidget {
  const StoklyHome({super.key, this.storage, required this.lock});

  final StoklyStorage? storage;

  final AppLock lock;

  @override
  State<StoklyHome> createState() => _StoklyHomeState();
}

class _StoklyHomeState extends State<StoklyHome> {
  late final _storage = widget.storage ?? StoklyStorage();
  final _pageController = PageController();
  int _page = 0;
  int _refreshVersion = 0;
  int _unpaidFocusVersion = 0;
  late Future<ShopProfile?> _shop = _storage.shop();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _openUnpaidSales() {
    setState(() => _unpaidFocusVersion++);
    _selectPage(3);
  }

  void _selectPage(int index) {
    if (!_pageController.hasClients) {
      setState(() => _page = index);
      return;
    }
    if ((index - _page).abs() <= 1) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pageController.jumpToPage(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _shop,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _shop = _storage.shop();
                }),
                child: const Text('Profil toko gagal dimuat. Coba lagi'),
              ),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final profile = snapshot.data;
        if (profile == null) {
          return ShopSetupScreen(
            storage: _storage,
            onComplete: (profile) => setState(() {
              _shop = Future.value(profile);
            }),
          );
        }
        return _dashboard(profile);
      },
    );
  }

  Widget _dashboard(ShopProfile profile) {
    return Scaffold(
      body: PageView.builder(
        controller: _pageController,
        itemCount: 5,
        onPageChanged: (index) => setState(() {
          _page = index;
          _refreshVersion++;
        }),
        itemBuilder: (context, index) {
          if (index == 1) {
            return InventoryScreen(
              storage: _storage,
              refreshVersion: _refreshVersion,
            );
          }
          return CashScreen(
            key: ValueKey(index),
            storage: _storage,
            profile: profile,
            refreshVersion: _refreshVersion,
            onNavigate: _selectPage,
            onOpenUnpaidSales: _openUnpaidSales,
            unpaidFocusVersion: index == 3 ? _unpaidFocusVersion : 0,
            onProfile: () {
              Navigator.of(context)
                  .push(
                    MaterialPageRoute<void>(
                      builder: (_) => ShopProfileScreen(
                        profile: profile,
                        storage: _storage,
                        lock: widget.lock,
                        onReset: () {
                          setState(() {
                            _page = 0;
                            _refreshVersion++;
                            _shop = Future.value(null);
                          });
                        },
                        onSaved: (profile) => setState(() {
                          _refreshVersion++;
                          _shop = Future.value(profile);
                        }),
                        onImported: (profile) {
                          setState(() {
                            _page = 0;
                            _refreshVersion++;
                            _shop = Future.value(profile);
                          });
                          if (_pageController.hasClients) {
                            _pageController.jumpToPage(0);
                          }
                        },
                      ),
                    ),
                  )
                  .then((_) {
                    if (mounted) {
                      setState(() => _refreshVersion++);
                    }
                  });
            },
            kind: index == 0 ? null : CashKind.values[index - 2],
          );
        },
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: StoklyTheme.surface,
          border: Border(top: BorderSide(color: StoklyTheme.border)),
        ),
        child: NavigationBar(
          selectedIndex: _page,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: _selectPage,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard_rounded),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_outlined),
              selectedIcon: Icon(Icons.inventory_rounded),
              label: 'Barang',
            ),
            NavigationDestination(
              icon: Icon(Icons.payments_outlined),
              selectedIcon: Icon(Icons.payments_rounded),
              label: 'Modal',
            ),
            NavigationDestination(
              icon: Icon(Icons.arrow_circle_down_outlined),
              selectedIcon: Icon(Icons.arrow_circle_down_rounded),
              label: 'Penjualan',
            ),
            NavigationDestination(
              icon: Icon(Icons.arrow_circle_up_outlined),
              selectedIcon: Icon(Icons.arrow_circle_up_rounded),
              label: 'Pengeluaran',
            ),
          ],
        ),
      ),
    );
  }
}

class StockItem {
  const StockItem(
    this.name,
    this.quantity, {
    this.id,
    this.costPrice,
    this.salePrice,
    this.photo,
    this.archived = false,
  });

  final int? id;
  final String name;
  final int quantity;
  final int? costPrice;
  final int? salePrice;
  final Uint8List? photo;
  final bool archived;
}

enum _StockFilter { all, low, empty, archived }

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({
    super.key,
    required this.storage,
    this.refreshVersion = 0,
  });

  final StoklyStorage storage;
  final int refreshVersion;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  List<StockItem>? _items;
  bool _loadFailed = false;
  bool _saving = false;
  String _query = '';
  _StockFilter _filter = _StockFilter.all;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(InventoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshVersion != oldWidget.refreshVersion) {
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await _readItems();
      if (mounted) setState(() => _items = items);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<List<StockItem>> _readItems() async => [
    for (final row in await widget.storage.items(includeArchived: true))
      StockItem(
        row['name'] as String,
        row['quantity'] as int,
        id: row['id'] as int,
        costPrice: row['cost_price'] as int?,
        salePrice: row['sale_price'] as int?,
        photo: row['photo'] as Uint8List?,
        archived: (row['archived'] as int? ?? 0) == 1,
      ),
  ];

  Future<void> _save(Future<void> Function() write) async {
    setState(() => _saving = true);
    try {
      await write();
      final items = await _readItems();
      if (mounted) setState(() => _items = items);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perubahan gagal disimpan. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit([StockItem? existing]) async {
    final existingNames = {
      for (final entry in _items ?? const <StockItem>[])
        if (entry.id != existing?.id) entry.name.trim().toLowerCase(),
    };
    final item = await showDialog<StockItem>(
      context: context,
      builder: (context) =>
          StockItemDialog(item: existing, existingNames: existingNames),
    );
    if (!mounted || item == null) return;

    final restoredFromArchive =
        (existing?.archived ?? false) && item.quantity > 0;
    await _save(
      () => widget.storage.writeItem(
        existing?.id,
        item.name,
        item.quantity,
        costPrice: item.costPrice,
        salePrice: item.salePrice,
        photo: (bytes: item.photo),
      ),
    );
    if (!mounted || !restoredFromArchive) return;
    if (_filter == _StockFilter.archived &&
        (_items?.every((entry) => !entry.archived) ?? true)) {
      setState(() => _filter = _StockFilter.all);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${item.name} dipulihkan dari arsip karena stok bertambah.'),
      ),
    );
  }

  Future<void> _remove(StockItem item) async {
    final counts = await widget.storage.itemTransactionCounts(item.id!);
    if (!mounted) return;
    final hasHistory = counts.salesCount > 0 || counts.purchaseCount > 0;
    final canSuggestArchive = !item.archived && item.quantity == 0;
    final warnings = <String>[
      if (item.quantity > 0) 'Barang ini masih memiliki stok ${item.quantity} PCS.',
      if (counts.salesCount > 0)
        'Tercatat pada ${counts.salesCount} transaksi penjualan.',
      if (counts.purchaseCount > 0)
        'Tercatat pada ${counts.purchaseCount} transaksi pembelian.',
    ];

    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            StoklyIconBadge(
              icon: Icons.delete_outline,
              color: StoklyTheme.expenseColor,
              background: StoklyTheme.expenseBg,
              size: 38,
              iconSize: 19,
              radius: 11,
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Hapus barang?')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${item.name} akan dihapus dari daftar stok.'),
            if (warnings.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: StoklyTheme.warningBg,
                  borderRadius: BorderRadius.circular(StoklyTheme.radiusSm),
                  border: Border.all(
                    color: StoklyTheme.warningColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final warning in warnings)
                      Text(
                        '• $warning',
                        style: const TextStyle(
                          color: StoklyTheme.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    if (hasHistory && canSuggestArchive) ...[
                      const SizedBox(height: 4),
                      const Text(
                        'Disarankan untuk mengarsipkan saja agar riwayat tetap rapi.',
                        style: TextStyle(
                          color: StoklyTheme.muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          if (hasHistory && canSuggestArchive)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, 'archive'),
              child: const Text('Arsipkan'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: StoklyTheme.expenseColor,
            ),
            onPressed: () => Navigator.pop(context, 'delete'),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'archive') {
      await _toggleArchive(item);
      return;
    }
    await _save(() => widget.storage.deleteItem(item.id!));
  }

  Future<void> _toggleArchive(StockItem item) async {
    final nextArchived = !item.archived;
    await _save(() => widget.storage.setItemArchived(item.id!, nextArchived));
    if (!mounted) return;
    if (!nextArchived &&
        _filter == _StockFilter.archived &&
        (_items?.every((entry) => !entry.archived) ?? true)) {
      setState(() => _filter = _StockFilter.all);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextArchived
              ? '${item.name} diarsipkan.'
              : '${item.name} dipulihkan dari arsip.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Text('Barang'),
        bottom: _saving
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: SafeArea(
        child: items == null ? _buildLoading() : _buildInventory(items),
      ),
      floatingActionButton: items == null
          ? null
          : FloatingActionButton(
              onPressed: _saving ? null : () => _edit(),
              tooltip: 'Tambah barang',
              child: const Icon(Icons.add, size: StoklyTheme.addIconSize),
            ),
    );
  }

  Widget _buildLoading() {
    if (!_loadFailed) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const StoklyIconBadge(
            icon: Icons.error_outline,
            color: StoklyTheme.expenseColor,
            background: StoklyTheme.expenseBg,
            size: 52,
            iconSize: 26,
            radius: 16,
          ),
          const SizedBox(height: 12),
          const Text('Daftar stok gagal dimuat.'),
          TextButton(
            onPressed: () {
              setState(() => _loadFailed = false);
              _load();
            },
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }

  Widget _buildInventory(List<StockItem> items) {
    final activeItems = items.where((item) => !item.archived).toList();
    final archivedCount = items.length - activeItems.length;
    final totalUnits = activeItems.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );
    final lowCount = activeItems
        .where((item) => item.quantity > 0 && item.quantity <= 5)
        .length;
    final emptyCount = activeItems.where((item) => item.quantity == 0).length;
    final showArchiveAction = emptyCount > 0 || archivedCount > 0;

    final query = _query.trim().toLowerCase();
    final filtered = items.where((item) {
      if (query.isNotEmpty && !item.name.toLowerCase().contains(query)) {
        return false;
      }
      return switch (_filter) {
        _StockFilter.all => !item.archived,
        _StockFilter.low =>
          !item.archived && item.quantity > 0 && item.quantity <= 5,
        _StockFilter.empty => !item.archived && item.quantity == 0,
        _StockFilter.archived => item.archived,
      };
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              sliver: SliverToBoxAdapter(
                child: StoklyHeroCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Stok barang',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _HeroPill(
                            label: '${activeItems.length} jenis',
                            color: Colors.white.withValues(alpha: 0.16),
                            textColor: Colors.white,
                          ),
                          _HeroPill(
                            label: '$totalUnits total PCS',
                            color: Colors.white.withValues(alpha: 0.16),
                            textColor: Colors.white,
                          ),
                          if (lowCount > 0)
                            _HeroPill(
                              label: '$lowCount menipis',
                              color: StoklyTheme.warningBg,
                              textColor: StoklyTheme.warningColor,
                            ),
                          if (emptyCount > 0)
                            _HeroPill(
                              label: '$emptyCount habis',
                              color: StoklyTheme.expenseBg,
                              textColor: StoklyTheme.expenseColor,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (items.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _search,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText: 'Cari nama barang…',
                          prefixIcon: const Icon(
                            Icons.search,
                            size: 20,
                            color: StoklyTheme.muted,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                          fillColor: StoklyTheme.surface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterChip(
                              label: 'Semua (${activeItems.length})',
                              selected: _filter == _StockFilter.all,
                              onTap: () =>
                                  setState(() => _filter = _StockFilter.all),
                            ),
                            const SizedBox(width: 8),
                            _FilterChip(
                              label: 'Menipis ($lowCount)',
                              selected: _filter == _StockFilter.low,
                              onTap: () =>
                                  setState(() => _filter = _StockFilter.low),
                            ),
                            const SizedBox(width: 8),
                            _FilterChip(
                              label: 'Habis ($emptyCount)',
                              selected: _filter == _StockFilter.empty,
                              onTap: () =>
                                  setState(() => _filter = _StockFilter.empty),
                            ),
                            if (archivedCount > 0 ||
                                _filter == _StockFilter.archived) ...[
                              const SizedBox(width: 8),
                              _FilterChip(
                                label: 'Diarsipkan ($archivedCount)',
                                selected: _filter == _StockFilter.archived,
                                onTap: () => setState(
                                  () => _filter = _StockFilter.archived,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24, 16, 24, 90),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StoklyIconBadge(
                          icon: Icons.inventory_2_outlined,
                          color: StoklyTheme.stockColor,
                          background: StoklyTheme.stockBg,
                          size: 64,
                          iconSize: 30,
                          radius: 20,
                        ),
                        SizedBox(height: 14),
                        Text(
                          'Belum ada barang',
                          style: TextStyle(
                            color: StoklyTheme.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Tambahkan barang untuk mulai mencatat stok.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: StoklyTheme.muted,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (filtered.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24, 16, 24, 90),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StoklyIconBadge(
                          icon: Icons.search_off_rounded,
                          color: StoklyTheme.muted,
                          background: StoklyTheme.surfaceAlt,
                          size: 56,
                          iconSize: 26,
                          radius: 18,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Barang tidak ditemukan',
                          style: TextStyle(
                            color: StoklyTheme.ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Coba kata kunci lain atau ubah filter.',
                          style: TextStyle(
                            color: StoklyTheme.muted,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: _StockTableHeader(
                        showArchiveAction: showArchiveAction,
                      ),
                    ),
                    SliverList.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return _StockTableRow(
                          item: item,
                          showArchiveAction: showArchiveAction,
                          onTap: _saving ? null : () => _edit(item),
                          onArchive: _saving ? null : () => _toggleArchive(item),
                          onDelete: _saving ? null : () => _remove(item),
                        );
                      },
                    ),
                    SliverToBoxAdapter(
                      child: _StockTableTotal(
                        items: filtered,
                        showArchiveAction: showArchiveAction,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({
    required this.label,
    required this.color,
    required this.textColor,
  });

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? StoklyTheme.forest : StoklyTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? StoklyTheme.forest : StoklyTheme.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : StoklyTheme.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _StockTableHeader extends StatelessWidget {
  const _StockTableHeader({required this.showArchiveAction});

  final bool showArchiveAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: StoklyTheme.stockBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        border: Border.all(color: StoklyTheme.border),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          color: StoklyTheme.forest,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        child: _StockTableColumns(
          showArchiveAction: showArchiveAction,
          name: _heading('Nama'),
          cost: _heading('Harga modal', align: TextAlign.end),
          sale: _heading('Harga jual', align: TextAlign.end),
          stock: _heading('Stok', align: TextAlign.end),
          action: const SizedBox(height: 42),
        ),
      ),
    );
  }

  Widget _heading(String label, {TextAlign? align}) =>
      Semantics(header: true, child: Text(label, textAlign: align));
}

class _StockTableColumns extends StatelessWidget {
  const _StockTableColumns({
    required this.showArchiveAction,
    required this.name,
    required this.cost,
    required this.sale,
    required this.stock,
    required this.action,
  });

  final bool showArchiveAction;
  final Widget name;
  final Widget cost;
  final Widget sale;
  final Widget stock;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 10, end: 2),
      child: Row(
        children: [
          Expanded(flex: 34, child: name),
          const SizedBox(width: 4),
          Expanded(flex: 25, child: cost),
          const SizedBox(width: 4),
          Expanded(flex: 25, child: sale),
          const SizedBox(width: 4),
          Expanded(flex: 16, child: stock),
          SizedBox(width: showArchiveAction ? 72 : 44, child: action),
        ],
      ),
    );
  }
}

class _StockTableTotal extends StatelessWidget {
  const _StockTableTotal({
    required this.items,
    required this.showArchiveAction,
  });

  final List<StockItem> items;
  final bool showArchiveAction;

  @override
  Widget build(BuildContext context) {
    var units = BigInt.zero;
    var cost = BigInt.zero;
    var sale = BigInt.zero;
    var missingCost = false;
    var missingSale = false;
    for (final item in items) {
      final quantity = BigInt.from(item.quantity);
      if (quantity == BigInt.zero) continue;

      units += quantity;
      final costPrice = item.costPrice;
      final salePrice = item.salePrice;
      if (costPrice == null) {
        missingCost = true;
      } else {
        cost += quantity * BigInt.from(costPrice);
      }
      if (salePrice == null) {
        missingSale = true;
      } else {
        sale += quantity * BigInt.from(salePrice);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            color: StoklyTheme.stockBg,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(14)),
            border: Border(
              left: BorderSide(color: StoklyTheme.border),
              right: BorderSide(color: StoklyTheme.border),
              bottom: BorderSide(color: StoklyTheme.border),
            ),
          ),
          child: DefaultTextStyle(
            style: const TextStyle(
              color: StoklyTheme.forest,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            child: _StockTableColumns(
              showArchiveAction: showArchiveAction,
              name: const Text('Total'),
              cost: Text(
                missingCost ? '—' : rupiah(cost),
                textAlign: TextAlign.end,
              ),
              sale: Text(
                missingSale ? '—' : rupiah(sale),
                textAlign: TextAlign.end,
              ),
              stock: Text(
                units.toString(),
                semanticsLabel: '$units PCS',
                textAlign: TextAlign.end,
              ),
              action: const SizedBox.shrink(),
            ),
          ),
        ),
        if (missingCost || missingSale)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: StoklyTheme.surface,
                borderRadius: BorderRadius.circular(StoklyTheme.radiusSm),
                border: Border.all(color: StoklyTheme.border),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 16, color: StoklyTheme.muted),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Total harga tersedia setelah harga semua barang yang punya stok diisi.',
                      style: TextStyle(color: StoklyTheme.muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _StockTableRow extends StatelessWidget {
  const _StockTableRow({
    required this.item,
    required this.showArchiveAction,
    required this.onTap,
    required this.onArchive,
    required this.onDelete,
  });

  final StockItem item;
  final bool showArchiveAction;
  final VoidCallback? onTap;
  final VoidCallback? onArchive;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final stockColor = item.quantity == 0
        ? StoklyTheme.expenseColor
        : item.quantity <= 5
        ? StoklyTheme.warningColor
        : StoklyTheme.ink;

    return Material(
      color: StoklyTheme.surface,
      child: InkWell(
        onTap: onTap,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: StoklyTheme.border),
              right: BorderSide(color: StoklyTheme.border),
              bottom: BorderSide(color: StoklyTheme.border),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _StockTableColumns(
              showArchiveAction: showArchiveAction,
              name: Row(
                children: [
                  if (item.photo != null) ...[
                    StockPhotoThumbnail(photo: item.photo, size: 28),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: StoklyTheme.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              cost: _price(item.costPrice),
              sale: _price(item.salePrice),
              stock: Text(
                '${item.quantity} PCS',
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: stockColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              action: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (item.quantity == 0 || item.archived)
                    IconButton(
                      tooltip: item.archived
                          ? 'Pulihkan ${item.name}'
                          : 'Arsipkan ${item.name}',
                      onPressed: onArchive,
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 40,
                      ),
                      icon: Icon(
                        item.archived
                            ? Icons.unarchive_outlined
                            : Icons.archive_outlined,
                        color: StoklyTheme.forest,
                        size: 18,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Hapus ${item.name}',
                    onPressed: onDelete,
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    constraints: BoxConstraints(
                      minWidth: showArchiveAction ? 34 : 44,
                      minHeight: 40,
                    ),
                    icon: const Icon(
                      Icons.delete_outline,
                      color: StoklyTheme.muted,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _price(int? value) => Text(
    value == null ? '—' : rupiah(BigInt.from(value)),
    textAlign: TextAlign.end,
    style: const TextStyle(
      color: StoklyTheme.ink,
      fontSize: 12,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
  );
}

class StockItemDialog extends StatefulWidget {
  const StockItemDialog({
    super.key,
    this.item,
    this.existingNames = const {},
  });

  final StockItem? item;
  final Set<String> existingNames;

  @override
  State<StockItemDialog> createState() => _StockItemDialogState();
}

class _StockItemDialogState extends State<StockItemDialog> {
  late Uint8List? _photo = widget.item?.photo;
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name);
  late final _costPrice = TextEditingController(
    text: formatRupiahInput(widget.item?.costPrice),
  );
  late final _salePrice = TextEditingController(
    text: formatRupiahInput(widget.item?.salePrice),
  );
  late final _quantity = TextEditingController(
    text: widget.item?.quantity.toString(),
  );

  @override
  void dispose() {
    _name.dispose();
    _costPrice.dispose();
    _salePrice.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      StockItem(
        _name.text.trim(),
        int.parse(_quantity.text),
        costPrice: parseRupiahInput(_costPrice.text),
        salePrice: parseRupiahInput(_salePrice.text),
        photo: _photo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.item != null;
    return AlertDialog(
      constraints: StoklyTheme.formDialogConstraints,
      insetPadding: StoklyTheme.formDialogInset,
      contentPadding: StoklyTheme.formDialogContent,
      scrollable: true,
      title: Row(
        children: [
          const StoklyIconBadge(
            icon: Icons.inventory_2_outlined,
            color: StoklyTheme.stockColor,
            background: StoklyTheme.stockBg,
            size: 38,
            iconSize: 19,
            radius: 11,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(isEdit ? 'Ubah barang' : 'Tambah barang')),
        ],
      ),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StockItemFields(
              name: _name,
              costPrice: _costPrice,
              salePrice: _salePrice,
              quantity: _quantity,
              existingNames: widget.existingNames,
              allowMissingCostPrice: isEdit && widget.item?.costPrice == null,
              allowMissingSalePrice: isEdit && widget.item?.salePrice == null,
              onSubmitted: _submit,
              photo: _photo,
              onPhotoChanged: (photo) => setState(() => _photo = photo),
            ),
            if (!isEdit || (widget.item?.archived ?? false)) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: StoklyTheme.surfaceAlt,
                  borderRadius: BorderRadius.circular(StoklyTheme.radiusSm),
                  border: Border.all(color: StoklyTheme.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 16,
                      color: StoklyTheme.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        (widget.item?.archived ?? false)
                            ? 'Menambah stok lebih dari 0 akan otomatis memulihkan barang dari arsip.'
                            : 'Tambah barang di sini untuk stok awal (tidak memotong saldo kas). Untuk pembelian stok baru, catat lewat menu Pengeluaran.',
                        style: const TextStyle(
                          color: StoklyTheme.muted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}
