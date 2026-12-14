import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'rupiah.dart';
import 'stock_item_fields.dart';
import 'storage.dart';
import 'theme.dart';

({
  Color color,
  Color bg,
  List<Color> gradient,
  IconData icon,
  IconData dashIcon,
})
_kindStyle(CashKind kind) => switch (kind) {
  CashKind.capital => (
    color: StoklyTheme.capitalColor,
    bg: StoklyTheme.capitalBg,
    gradient: const [Color(0xFF2B4ACB), Color(0xFF4263EB)],
    icon: Icons.account_balance_wallet_outlined,
    dashIcon: Icons.account_balance_wallet_outlined,
  ),
  CashKind.income => (
    color: StoklyTheme.incomeColor,
    bg: StoklyTheme.incomeBg,
    gradient: const [Color(0xFF0A7C59), Color(0xFF10B981)],
    icon: Icons.south_west,
    dashIcon: Icons.trending_up_rounded,
  ),
  CashKind.expense => (
    color: StoklyTheme.expenseColor,
    bg: StoklyTheme.expenseBg,
    gradient: const [Color(0xFFC8374A), Color(0xFFE04F5F)],
    icon: Icons.north_east,
    dashIcon: Icons.trending_down_rounded,
  ),
};

class CashScreen extends StatefulWidget {
  const CashScreen({
    super.key,
    required this.storage,
    required this.kind,
    required this.profile,
    required this.onProfile,
  });

  final StoklyStorage storage;
  final CashKind? kind;
  final ShopProfile profile;
  final VoidCallback onProfile;

  @override
  State<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends State<CashScreen> {
  late Future<({List<Map<String, Object?>> cash, int itemCount})> _data =
      _read();
  bool _saving = false;

  Future<({List<Map<String, Object?>> cash, int itemCount})> _read() async => (
    cash: await widget.storage.cash(),
    itemCount: widget.kind == null ? await widget.storage.itemCount() : 0,
  );

  Future<void> _openTransactionForm(
    CashKind kind, {
    Map<String, Object?>? capitalEntry,
  }) async {
    final availableItems = switch (kind) {
      CashKind.income => (await widget.storage.items(
        includePhotos: false,
      )).where((row) => (row['quantity'] as int) > 0).toList(),
      CashKind.expense => await widget.storage.items(includePhotos: false),
      CashKind.capital => const <Map<String, Object?>>[],
    };
    if (!mounted) return;

    final result = await showDialog<_CashDialogResult>(
      context: context,
      builder: (_) => _CashDialog(
        kind: kind,
        availableItems: availableItems,
        initialCapital: capitalEntry == null
            ? null
            : _ManualCashResult(
                amount: capitalEntry['amount'] as int,
                note: capitalEntry['note'] as String,
              ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _saving = true);
    try {
      switch (result) {
        case _ManualCashResult(:final amount, :final note):
          if (capitalEntry == null) {
            await widget.storage.recordCash(kind, amount, note);
          } else {
            await widget.storage.updateCapital(
              id: capitalEntry['id'] as int,
              amount: amount,
              note: note,
            );
          }
        case _SaleCashResult(
          :final itemId,
          :final quantity,
          :final unitPrice,
          :final note,
        ):
          await widget.storage.recordSale(
            itemId: itemId,
            quantity: quantity,
            unitPrice: unitPrice,
            note: note,
          );
        case _PurchaseCashResult(
          :final itemId,
          :final itemName,
          :final quantity,
          :final unitCost,
          :final salePrice,
          :final photo,
          :final note,
        ):
          await widget.storage.recordPurchase(
            itemId: itemId,
            itemName: itemName,
            quantity: quantity,
            unitCost: unitCost,
            salePrice: salePrice,
            photo: photo,
            note: note,
          );
      }
      if (mounted) {
        setState(() {
          _data = _read();
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transaksi gagal disimpan. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    return Scaffold(
      appBar: kind == null ? _buildDashboardAppBar() : _buildCashAppBar(kind),
      body: FutureBuilder(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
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
                    TextButton(
                      onPressed: () => setState(() {
                        _data = _read();
                      }),
                      child: const Text('Data gagal dimuat. Coba lagi'),
                    ),
                  ],
                ),
              ),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final totals = {
            for (final item in CashKind.values) item.name: BigInt.zero,
          };
          for (final row in data.cash) {
            final category = row['kind'] as String;
            totals[category] =
                totals[category]! + BigInt.from(row['amount'] as int);
          }
          if (kind == null) {
            return _buildDashboardBody(context, data, totals);
          }
          return _buildCashListBody(context, kind, data, totals);
        },
      ),
    );
  }

  PreferredSizeWidget _buildDashboardAppBar() {
    return AppBar(
      toolbarHeight: 58,
      titleSpacing: 16,
      title: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Image.asset('assets/stokly-icon.png', width: 36, height: 36),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: StoklyTheme.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.profile.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: StoklyTheme.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: StoklyTheme.surface,
              shape: BoxShape.circle,
              border: Border.all(color: StoklyTheme.border),
            ),
            child: IconButton(
              tooltip: 'Profil',
              onPressed: widget.onProfile,
              icon: const Icon(
                Icons.person_outline,
                color: StoklyTheme.forest,
                size: 22,
              ),
            ),
          ),
        ),
      ],
    );
  }

  PreferredSizeWidget _buildCashAppBar(CashKind kind) {
    final style = _kindStyle(kind);
    return AppBar(
      titleSpacing: 20,
      title: Text(kind.label),
      bottom: _saving
          ? const PreferredSize(
              preferredSize: Size.fromHeight(3),
              child: LinearProgressIndicator(),
            )
          : null,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: style.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: style.color.withValues(alpha: 0.22)),
            ),
            child: IconButton(
              onPressed: _saving ? null : () => _openTransactionForm(kind),
              tooltip: 'Tambah ${kind.label.toLowerCase()}',
              icon: Icon(
                Icons.add,
                color: style.color,
                size: StoklyTheme.addIconSize,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDashboardBody(
    BuildContext context,
    ({List<Map<String, Object?>> cash, int itemCount}) data,
    Map<String, BigInt> totals,
  ) {
    final capital = totals['capital']!;
    final income = totals['income']!;
    final expense = totals['expense']!;
    final remainingCapital = capital - expense;
    final balance = remainingCapital + income;
    var result = BigInt.zero;
    var included = 0;
    var excluded = 0;
    for (final row in data.cash) {
      final kind = row['kind'];
      final origin = row['origin'];
      if (kind == CashKind.capital.name || origin == CashOrigin.purchase.name) {
        continue;
      }
      final amount = BigInt.from(row['amount'] as int);
      final cost = row['cost_of_goods'] as int?;
      if (origin == CashOrigin.sale.name && cost != null) {
        result += amount - BigInt.from(cost);
      } else if (origin == CashOrigin.manual.name) {
        result += kind == CashKind.income.name ? amount : -amount;
      } else {
        excluded++;
        continue;
      }
      included++;
    }
    final profit = result.isNegative ? BigInt.zero : result;
    final loss = result.isNegative ? -result : BigInt.zero;
    final hasResult = included > 0 || excluded == 0;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            StoklyHeroCard(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.account_balance_outlined,
                              size: 13,
                              color: StoklyTheme.mint,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Saldo kas',
                              style: TextStyle(
                                color: StoklyTheme.mint,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: Text(
                          'Modal + pemasukan − pengeluaran',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: StoklyTheme.mint.withValues(alpha: 0.8),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      rupiah(balance),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _DashboardStatCard(
                    label: 'Total modal',
                    value: rupiah(capital),
                    icon: Icons.account_balance_wallet_outlined,
                    color: StoklyTheme.capitalColor,
                    background: StoklyTheme.capitalBg,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _DashboardStatCard(
                    label: 'Sisa modal',
                    value: rupiah(remainingCapital),
                    icon: Icons.savings_outlined,
                    color: remainingCapital.isNegative
                        ? StoklyTheme.expenseColor
                        : StoklyTheme.capitalColor,
                    background: remainingCapital.isNegative
                        ? StoklyTheme.expenseBg
                        : StoklyTheme.capitalBg,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Laba & Rugi',
                  style: TextStyle(
                    color: StoklyTheme.ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Pendapatan − HPP − biaya',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: StoklyTheme.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _DashboardStatCard(
                    label: 'Keuntungan',
                    value: hasResult ? rupiah(profit) : '—',
                    icon: Icons.trending_up_rounded,
                    color: StoklyTheme.incomeColor,
                    background: StoklyTheme.incomeBg,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _DashboardStatCard(
                    label: 'Kerugian',
                    value: hasResult ? rupiah(loss) : '—',
                    icon: Icons.trending_down_rounded,
                    color: StoklyTheme.expenseColor,
                    background: StoklyTheme.expenseBg,
                  ),
                ),
              ],
            ),
            if (excluded > 0) ...[
              const SizedBox(height: 8),
              Text(
                '$excluded transaksi belum masuk laba rugi karena jenis transaksi atau harga modal saat penjualan belum tercatat.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Ringkasan',
              style: TextStyle(
                color: StoklyTheme.ink,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = (constraints.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final category in [CashKind.income, CashKind.expense])
                      SizedBox(
                        width: cardWidth,
                        child: _DashboardStatCard(
                          label: category.label,
                          value: rupiah(totals[category.name]!),
                          icon: _kindStyle(category).dashIcon,
                          color: _kindStyle(category).color,
                          background: _kindStyle(category).bg,
                        ),
                      ),
                    SizedBox(
                      width: cardWidth,
                      child: _DashboardStatCard(
                        label: 'Jenis barang',
                        value: '${data.itemCount}',
                        icon: Icons.inventory_rounded,
                        color: StoklyTheme.stockColor,
                        background: StoklyTheme.stockBg,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            _CashFlowSummaryCard(
              capital: capital,
              income: income,
              expense: expense,
              transactionCount: data.cash.length,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCashListBody(
    BuildContext context,
    CashKind kind,
    ({List<Map<String, Object?>> cash, int itemCount}) data,
    Map<String, BigInt> totals,
  ) {
    final style = _kindStyle(kind);
    final entries = data.cash.where((row) => row['kind'] == kind.name).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              sliver: SliverToBoxAdapter(
                child: StoklyHeroCard(
                  colors: style.gradient,
                  ringColor: Colors.white.withValues(alpha: 0.16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Total ${kind.label.toLowerCase()}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${entries.length} transaksi',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          rupiah(totals[kind.name]!),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 80),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StoklyIconBadge(
                          icon: style.icon,
                          color: style.color,
                          background: style.bg,
                          size: 60,
                          iconSize: 28,
                          radius: 18,
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Belum ada transaksi',
                          style: TextStyle(
                            color: StoklyTheme.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Ketuk tombol + di kanan atas untuk mencatat ${kind.label.toLowerCase()}.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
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
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                sliver: SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final row = entries[index];
                    final date = MaterialLocalizations.of(context)
                        .formatCompactDate(
                          DateTime.parse(row['created_at'] as String).toLocal(),
                        );
                    final note = (row['note'] as String).trim();
                    final subtitle = [
                      date,
                      if (note.isNotEmpty) note,
                    ].join(' · ');

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: const BorderSide(color: StoklyTheme.border),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              StoklyIconBadge(
                                icon: style.icon,
                                color: style.color,
                                background: style.bg,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      rupiah(BigInt.from(row['amount'] as int)),
                                      style: const TextStyle(
                                        color: StoklyTheme.ink,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      subtitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: StoklyTheme.muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (kind == CashKind.capital)
                                IconButton(
                                  tooltip: 'Ubah modal',
                                  onPressed: _saving
                                      ? null
                                      : () => _openTransactionForm(
                                          kind,
                                          capitalEntry: row,
                                        ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DashboardStatCard extends StatelessWidget {
  const _DashboardStatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: StoklyTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            StoklyIconBadge(
              icon: icon,
              color: color,
              background: background,
              size: 34,
              iconSize: 17,
              radius: 10,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: StoklyTheme.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: const TextStyle(
                        color: StoklyTheme.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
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

class _CashFlowSummaryCard extends StatelessWidget {
  const _CashFlowSummaryCard({
    required this.capital,
    required this.income,
    required this.expense,
    required this.transactionCount,
  });

  final BigInt capital;
  final BigInt income;
  final BigInt expense;
  final int transactionCount;

  @override
  Widget build(BuildContext context) {
    final totalFlow = capital + income + expense;
    final hasFlow = totalFlow > BigInt.zero;

    int flexFor(BigInt part) {
      if (!hasFlow || part <= BigInt.zero) return 0;
      final scaled = (part * BigInt.from(1000)) ~/ totalFlow;
      return scaled.toInt().clamp(1, 1000);
    }

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: StoklyTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text(
                    'Komposisi arus kas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: StoklyTheme.ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$transactionCount transaksi',
                  style: const TextStyle(
                    color: StoklyTheme.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 8,
                child: !hasFlow
                    ? const ColoredBox(color: StoklyTheme.border)
                    : Row(
                        children: [
                          if (capital > BigInt.zero)
                            Expanded(
                              flex: flexFor(capital),
                              child: const ColoredBox(
                                color: StoklyTheme.capitalColor,
                              ),
                            ),
                          if (income > BigInt.zero)
                            Expanded(
                              flex: flexFor(income),
                              child: const ColoredBox(
                                color: StoklyTheme.incomeColor,
                              ),
                            ),
                          if (expense > BigInt.zero)
                            Expanded(
                              flex: flexFor(expense),
                              child: const ColoredBox(
                                color: StoklyTheme.expenseColor,
                              ),
                            ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 12),
            const Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _LegendDot(label: 'Modal', color: StoklyTheme.capitalColor),
                _LegendDot(label: 'Pemasukan', color: StoklyTheme.incomeColor),
                _LegendDot(
                  label: 'Pengeluaran',
                  color: StoklyTheme.expenseColor,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: StoklyTheme.muted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

sealed class _CashDialogResult {
  const _CashDialogResult();
}

class _ManualCashResult extends _CashDialogResult {
  const _ManualCashResult({required this.amount, required this.note});
  final int amount;
  final String note;
}

class _SaleCashResult extends _CashDialogResult {
  const _SaleCashResult({
    required this.itemId,
    required this.quantity,
    required this.unitPrice,
    required this.note,
  });

  final int itemId;
  final int quantity;
  final int unitPrice;
  final String note;
}

class _PurchaseCashResult extends _CashDialogResult {
  const _PurchaseCashResult({
    this.itemId,
    this.itemName,
    required this.quantity,
    required this.unitCost,
    this.salePrice,
    this.photo,
    required this.note,
  });

  final int? itemId;
  final String? itemName;
  final int quantity;
  final int unitCost;
  final int? salePrice;
  final Uint8List? photo;
  final String note;
}

class _CashDialog extends StatefulWidget {
  const _CashDialog({
    required this.kind,
    this.availableItems = const [],
    this.initialCapital,
  });

  final CashKind kind;
  final List<Map<String, Object?>> availableItems;
  final _ManualCashResult? initialCapital;

  @override
  State<_CashDialog> createState() => _CashDialogState();
}

class _CashDialogState extends State<_CashDialog> {
  static final _wholeNumber = RegExp(r'^[0-9]+$');
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: formatRupiahInput(widget.initialCapital?.amount),
  );
  final _itemName = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _unitPrice = TextEditingController();
  final _salePrice = TextEditingController();
  late final _note = TextEditingController(text: widget.initialCapital?.note);

  late bool _fromItem =
      (widget.kind == CashKind.income || widget.kind == CashKind.expense) &&
      widget.availableItems.isNotEmpty;
  int? _selectedItemId;
  Uint8List? _photo;

  bool get _isPurchase => widget.kind == CashKind.expense;

  @override
  void initState() {
    super.initState();
    if (widget.availableItems.isNotEmpty) {
      _selectItem(widget.availableItems.first['id'] as int);
    }
    _quantity.addListener(_refreshTotal);
    _unitPrice.addListener(_refreshTotal);
  }

  void _refreshTotal() {
    if (mounted) setState(() {});
  }

  void _selectItem(int? id) {
    _selectedItemId = id;
    if (id == null) {
      _unitPrice.clear();
      _salePrice.clear();
      return;
    }
    final row = widget.availableItems.firstWhere((item) => item['id'] == id);
    final price = _isPurchase
        ? row['cost_price'] as int?
        : row['sale_price'] as int?;
    _unitPrice.text = price != null && price > 0
        ? formatRupiahInput(price)
        : '';
  }

  Map<String, Object?>? get _selectedItem {
    final id = _selectedItemId;
    if (id == null) return null;
    for (final item in widget.availableItems) {
      if (item['id'] == id) return item;
    }
    return null;
  }

  @override
  void dispose() {
    _quantity.removeListener(_refreshTotal);
    _unitPrice.removeListener(_refreshTotal);
    _amount.dispose();
    _itemName.dispose();
    _quantity.dispose();
    _unitPrice.dispose();
    _salePrice.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    if (_fromItem && _isPurchase) {
      Navigator.pop(
        context,
        _PurchaseCashResult(
          itemId: _selectedItemId,
          itemName: _selectedItemId == null ? _itemName.text.trim() : null,
          quantity: int.parse(_quantity.text.trim()),
          unitCost: parseRupiahInput(_unitPrice.text)!,
          salePrice: _selectedItemId == null
              ? parseRupiahInput(_salePrice.text)
              : null,
          photo: _selectedItemId == null ? _photo : null,
          note: _note.text.trim(),
        ),
      );
    } else if (_fromItem) {
      Navigator.pop(
        context,
        _SaleCashResult(
          itemId: _selectedItemId!,
          quantity: int.parse(_quantity.text.trim()),
          unitPrice: parseRupiahInput(_unitPrice.text)!,
          note: _note.text.trim(),
        ),
      );
    } else {
      Navigator.pop(
        context,
        _ManualCashResult(
          amount: parseRupiahInput(_amount.text)!,
          note: _note.text.trim(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = _kindStyle(widget.kind);
    final showModeToggle =
        _isPurchase ||
        (widget.kind == CashKind.income && widget.availableItems.isNotEmpty);

    final qty = int.tryParse(_quantity.text.trim()) ?? 0;
    final price = parseRupiahInput(_unitPrice.text) ?? 0;
    final total = qty > 0 && price > 0 ? qty * price : 0;

    return AlertDialog(
      constraints: StoklyTheme.formDialogConstraints,
      insetPadding: StoklyTheme.formDialogInset,
      contentPadding: StoklyTheme.formDialogContent,
      scrollable: true,
      title: Row(
        children: [
          StoklyIconBadge(
            icon: style.icon,
            color: style.color,
            background: style.bg,
            size: 38,
            iconSize: 19,
            radius: 11,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.initialCapital == null
                  ? 'Tambah ${widget.kind.label.toLowerCase()}'
                  : 'Ubah modal',
            ),
          ),
        ],
      ),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showModeToggle) ...[
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: StoklyTheme.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: StoklyTheme.border),
                ),
                child: Row(
                  children: [
                    if (widget.availableItems.isNotEmpty)
                      Expanded(
                        child: _ModeButton(
                          label: _isPurchase ? 'Beli barang' : 'Dari barang',
                          selected: _fromItem && _selectedItemId != null,
                          onTap: () => setState(() {
                            _fromItem = true;
                            if (_selectedItemId == null) {
                              _selectItem(
                                widget.availableItems.first['id'] as int,
                              );
                            }
                          }),
                        ),
                      ),
                    if (_isPurchase)
                      Expanded(
                        child: _ModeButton(
                          label: 'Barang baru',
                          selected: _fromItem && _selectedItemId == null,
                          onTap: () => setState(() {
                            _fromItem = true;
                            if (_selectedItemId != null) _selectItem(null);
                          }),
                        ),
                      ),
                    Expanded(
                      child: _ModeButton(
                        label: 'Manual',
                        selected: !_fromItem,
                        onTap: () => setState(() => _fromItem = false),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_fromItem) ...[
              if (_selectedItemId != null) ...[
                DropdownButtonFormField<int>(
                  initialValue: _selectedItemId,
                  isExpanded: true,
                  decoration: StoklyTheme.fieldDecoration(
                    label: _isPurchase ? 'Barang dibeli' : 'Barang terjual',
                    icon: Icons.inventory_outlined,
                  ),
                  items: [
                    for (final row in widget.availableItems)
                      DropdownMenuItem<int>(
                        value: row['id'] as int,
                        child: Text(
                          '${row['name']} (${row['quantity']} unit)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _selectItem(value)),
                ),
                const SizedBox(height: 12),
              ],
              if (_isPurchase && _selectedItemId == null)
                StockItemFields(
                  name: _itemName,
                  costPrice: _unitPrice,
                  salePrice: _salePrice,
                  quantity: _quantity,
                  isPurchase: true,
                  photo: _photo,
                  onPhotoChanged: (photo) => setState(() => _photo = photo),
                )
              else ...[
                TextFormField(
                  controller: _quantity,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  decoration: StoklyTheme.fieldDecoration(
                    label: _isPurchase ? 'Jumlah dibeli' : 'Jumlah terjual',
                    icon: Icons.numbers_rounded,
                  ),
                  validator: (value) {
                    final digits = value?.trim() ?? '';
                    final parsed = int.tryParse(digits);
                    if (!_wholeNumber.hasMatch(digits) ||
                        parsed == null ||
                        parsed <= 0) {
                      return 'Masukkan jumlah lebih dari 0.';
                    }
                    if (!_isPurchase) {
                      final stock = (_selectedItem?['quantity'] as int?) ?? 0;
                      if (parsed > stock) {
                        return 'Stok tersisa hanya $stock unit.';
                      }
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _unitPrice,
                  inputFormatters: const [RupiahInputFormatter()],
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  decoration: StoklyTheme.fieldDecoration(
                    label: _isPurchase
                        ? 'Harga beli satuan (Rp)'
                        : 'Harga jual satuan (Rp)',
                    prefixText: 'Rp ',
                  ),
                  validator: (value) {
                    if ((parseRupiahInput(value) ?? 0) <= 0) {
                      return _isPurchase
                          ? 'Masukkan harga beli lebih dari 0.'
                          : 'Masukkan harga jual lebih dari 0.';
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: style.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: style.color.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _isPurchase ? 'Total pengeluaran' : 'Total pemasukan',
                        style: const TextStyle(
                          color: StoklyTheme.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        rupiah(BigInt.from(total)),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: style.color,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              TextFormField(
                controller: _amount,
                inputFormatters: const [RupiahInputFormatter()],
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: StoklyTheme.fieldDecoration(
                  label: 'Nominal (Rp)',
                  prefixText: 'Rp ',
                ),
                validator: (value) {
                  if ((parseRupiahInput(value) ?? 0) <= 0) {
                    return 'Masukkan nominal rupiah lebih dari 0.';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: StoklyTheme.fieldDecoration(
                label: 'Catatan (opsional)',
                icon: Icons.notes_rounded,
              ),
            ),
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

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? StoklyTheme.forest : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? Colors.white : StoklyTheme.muted,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
