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
    this.refreshVersion = 0,
  });

  final StoklyStorage storage;
  final CashKind? kind;
  final ShopProfile profile;
  final VoidCallback onProfile;
  final int refreshVersion;

  @override
  State<CashScreen> createState() => _CashScreenState();
}

typedef _ItemSalesReport = ({
  String name,
  bool archived,
  int soldQuantity,
  BigInt profitOrLoss,
  bool hasMissingCost,
});

typedef _DashboardData = ({
  List<Map<String, Object?>> cash,
  BigInt? stockCapital,
  List<_ItemSalesReport> salesReport,
});

class _CashScreenState extends State<CashScreen> {
  static final _saleNotePattern = RegExp(r'^(\d+)x\s+(.+)$');
  late Future<_DashboardData> _data = _read();
  bool _saving = false;

  @override
  void didUpdateWidget(CashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshVersion != oldWidget.refreshVersion) {
      _data = _read();
    }
  }

  Future<_DashboardData> _read() async {
    final cash = await widget.storage.cash();
    if (widget.kind != null) {
      return (
        cash: cash,
        stockCapital: BigInt.zero,
        salesReport: const <_ItemSalesReport>[],
      );
    }
    final items = await widget.storage.items(
      includePhotos: false,
      includeArchived: true,
    );
    return (
      cash: cash,
      stockCapital: _computeStockCapital(items),
      salesReport: _computeSalesReport(items, cash),
    );
  }

  static BigInt? _computeStockCapital(List<Map<String, Object?>> items) {
    var total = BigInt.zero;
    for (final row in items) {
      final quantity = row['quantity'] as int;
      if (quantity <= 0) continue;
      final costPrice = row['cost_price'] as int?;
      if (costPrice == null) return null;
      total += BigInt.from(quantity) * BigInt.from(costPrice);
    }
    return total;
  }

  static List<_ItemSalesReport> _computeSalesReport(
    List<Map<String, Object?>> items,
    List<Map<String, Object?>> cash,
  ) {
    final idByName = <String, int>{};
    final soldQtyById = <int, int>{};
    final profitById = <int, BigInt>{};
    final missingCostIds = <int>{};

    for (final item in items) {
      final id = item['id'] as int;
      idByName[item['name'] as String] = id;
    }

    for (final row in cash) {
      if (row['kind'] != CashKind.income.name ||
          row['origin'] != CashOrigin.sale.name) {
        continue;
      }
      var itemId = row['item_id'] as int?;
      var qty = row['quantity'] as int? ?? 0;

      if (itemId == null || qty <= 0) {
        final note = (row['note'] as String).trim();
        final match = _saleNotePattern.firstMatch(note);
        if (match != null) {
          if (qty <= 0) qty = int.tryParse(match.group(1)!) ?? 0;
          if (itemId == null) {
            final rawName = match.group(2)!;
            final divider = rawName.indexOf(' · ');
            itemId =
                idByName[rawName] ??
                (divider == -1
                    ? null
                    : idByName[rawName.substring(0, divider)]);
          }
        }
      }

      if (itemId == null || !idByName.containsValue(itemId)) continue;

      soldQtyById[itemId] = (soldQtyById[itemId] ?? 0) + qty;
      final cost = row['cost_of_goods'] as int?;
      if (cost == null) {
        missingCostIds.add(itemId);
      } else {
        final gain = BigInt.from(row['amount'] as int) - BigInt.from(cost);
        profitById[itemId] = (profitById[itemId] ?? BigInt.zero) + gain;
      }
    }

    return [
      for (final item in items)
        (
          name: item['name'] as String,
          archived: (item['archived'] as int? ?? 0) == 1,
          soldQuantity: soldQtyById[item['id'] as int] ?? 0,
          profitOrLoss: profitById[item['id'] as int] ?? BigInt.zero,
          hasMissingCost: missingCostIds.contains(item['id'] as int),
        ),
    ];
  }

  Future<void> _openTransactionForm(
    CashKind kind, {
    Map<String, Object?>? entry,
  }) async {
    final availableItems = entry != null
        ? const <Map<String, Object?>>[]
        : switch (kind) {
            CashKind.income ||
            CashKind.expense => await widget.storage.items(includePhotos: false),
            CashKind.capital => const <Map<String, Object?>>[],
          };
    if (!mounted) return;

    final result = await showDialog<_CashDialogResult>(
      context: context,
      builder: (_) => _CashDialog(
        kind: kind,
        availableItems: availableItems,
        initialEntry: entry == null
            ? null
            : _ManualCashResult(
                amount: entry['amount'] as int,
                note: entry['note'] as String,
              ),
        isStockOrigin:
            entry?['origin'] == CashOrigin.purchase.name ||
            entry?['origin'] == CashOrigin.sale.name,
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _saving = true);
    try {
      switch (result) {
        case _ManualCashResult(:final amount, :final note):
          if (entry == null) {
            await widget.storage.recordCash(kind, amount, note);
          } else {
            final id = entry['id'] as int;
            switch (kind) {
              case CashKind.capital:
                await widget.storage.updateCapital(
                  id: id,
                  amount: amount,
                  note: note,
                );
              case CashKind.income:
                await widget.storage.updateIncome(
                  id: id,
                  amount: amount,
                  note: note,
                );
              case CashKind.expense:
                await widget.storage.updateExpense(
                  id: id,
                  amount: amount,
                  note: note,
                );
            }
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
          return _buildCashListBody(context, kind, data.cash, totals);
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
          padding: const EdgeInsets.only(right: 16),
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
      titleSpacing: 16,
      title: Text(kind.label),
      bottom: _saving
          ? const PreferredSize(
              preferredSize: Size.fromHeight(3),
              child: LinearProgressIndicator(),
            )
          : null,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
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
    _DashboardData data,
    Map<String, BigInt> totals,
  ) {
    final cash = data.cash;
    final stockCapital = data.stockCapital;
    final capital = totals['capital']!;
    final income = totals['income']!;
    final expense = totals['expense']!;
    final remainingCapital = capital - expense;
    final balance = remainingCapital + income;
    var result = BigInt.zero;
    var included = 0;
    var excluded = 0;
    for (final row in cash) {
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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          children: [
            StoklyHeroCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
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
                          size: 14,
                          color: StoklyTheme.mint,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Saldo kas',
                          style: TextStyle(
                            color: StoklyTheme.mint,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      rupiah(balance),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Modal + penjualan − pengeluaran',
                    style: TextStyle(
                      color: StoklyTheme.mint.withValues(alpha: 0.82),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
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
            const SizedBox(height: 10),
            _DashboardStatCard(
              label: 'Modal dalam barang',
              value: stockCapital == null ? '—' : rupiah(stockCapital),
              icon: Icons.inventory_2_outlined,
              color: StoklyTheme.stockColor,
              background: StoklyTheme.stockBg,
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
              const SizedBox(height: 10),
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
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 16,
                      color: StoklyTheme.warningColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$excluded transaksi belum masuk laba rugi karena jenis transaksi atau harga modal saat penjualan belum tercatat.',
                        style: const TextStyle(
                          color: StoklyTheme.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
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
            Row(
              children: [
                for (var i = 0; i < 2; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _DashboardStatCard(
                      label: [CashKind.income, CashKind.expense][i].label,
                      value: rupiah(
                        totals[[CashKind.income, CashKind.expense][i].name]!,
                      ),
                      icon: _kindStyle(
                        [CashKind.income, CashKind.expense][i],
                      ).dashIcon,
                      color: _kindStyle(
                        [CashKind.income, CashKind.expense][i],
                      ).color,
                      background: _kindStyle(
                        [CashKind.income, CashKind.expense][i],
                      ).bg,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            _CashFlowSummaryCard(
              capital: capital,
              income: income,
              expense: expense,
              transactionCount: cash.length,
            ),
            const SizedBox(height: 16),
            _SalesReportSection(entries: data.salesReport),
          ],
        ),
      ),
    );
  }

  Widget _buildCashListBody(
    BuildContext context,
    CashKind kind,
    List<Map<String, Object?>> cash,
    Map<String, BigInt> totals,
  ) {
    final style = _kindStyle(kind);
    final entries = cash.where((row) => row['kind'] == kind.name).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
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
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: _CashTableHeader(
                        color: style.color,
                        background: style.bg,
                      ),
                    ),
                    SliverList.builder(
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final row = entries[index];
                        final date = MaterialLocalizations.of(context)
                            .formatCompactDate(
                              DateTime.parse(
                                row['created_at'] as String,
                              ).toLocal(),
                            );
                        final note = (row['note'] as String).trim();
                        return _CashTableRow(
                          date: date,
                          note: note,
                          amount: rupiah(BigInt.from(row['amount'] as int)),
                          isLast: index == entries.length - 1,
                          editTooltip: 'Ubah ${kind.label.toLowerCase()}',
                          onTap: _saving
                              ? null
                              : () => _openTransactionForm(kind, entry: row),
                        );
                      },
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

class _CashTableHeader extends StatelessWidget {
  const _CashTableHeader({required this.color, required this.background});

  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        border: Border.all(color: StoklyTheme.border),
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        child: _CashTableColumns(
          date: _heading('Tanggal'),
          note: _heading('Keterangan'),
          amount: _heading('Nominal', align: TextAlign.end),
          action: const SizedBox(height: 42),
        ),
      ),
    );
  }

  Widget _heading(String label, {TextAlign? align}) =>
      Semantics(header: true, child: Text(label, textAlign: align));
}

class _CashTableColumns extends StatelessWidget {
  const _CashTableColumns({
    required this.date,
    required this.note,
    required this.amount,
    required this.action,
  });

  final Widget date;
  final Widget note;
  final Widget amount;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 12, end: 2),
      child: Row(
        children: [
          Expanded(flex: 25, child: date),
          const SizedBox(width: 6),
          Expanded(flex: 43, child: note),
          const SizedBox(width: 6),
          Expanded(flex: 32, child: amount),
          SizedBox(width: 44, child: action),
        ],
      ),
    );
  }
}

class _CashTableRow extends StatelessWidget {
  const _CashTableRow({
    required this.date,
    required this.note,
    required this.amount,
    required this.isLast,
    required this.editTooltip,
    required this.onTap,
  });

  final String date;
  final String note;
  final String amount;
  final bool isLast;
  final String editTooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = isLast
        ? const BorderRadius.vertical(bottom: Radius.circular(14))
        : BorderRadius.zero;
    return Material(
      color: StoklyTheme.surface,
      borderRadius: radius,
      clipBehavior: isLast ? Clip.antiAlias : Clip.none,
      child: InkWell(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: const Border(
              left: BorderSide(color: StoklyTheme.border),
              right: BorderSide(color: StoklyTheme.border),
              bottom: BorderSide(color: StoklyTheme.border),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: _CashTableColumns(
              date: Text(
                date,
                style: const TextStyle(
                  color: StoklyTheme.muted,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              note: Text(
                note.isEmpty ? '—' : note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: StoklyTheme.ink,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              amount: Text(
                amount,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  color: StoklyTheme.ink,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              action: IconButton(
                tooltip: editTooltip,
                onPressed: onTap,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(
                  Icons.edit_outlined,
                  color: StoklyTheme.muted,
                  size: 18,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SalesReportSection extends StatelessWidget {
  const _SalesReportSection({required this.entries});

  final List<_ItemSalesReport> entries;

  @override
  Widget build(BuildContext context) {
    var totalQty = 0;
    var totalProfit = BigInt.zero;
    var hasMissingCost = false;
    for (final entry in entries) {
      totalQty += entry.soldQuantity;
      if (entry.hasMissingCost) {
        hasMissingCost = true;
      } else {
        totalProfit += entry.profitOrLoss;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Laporan penjualan barang',
              style: TextStyle(
                color: StoklyTheme.ink,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${entries.length} barang',
              style: const TextStyle(
                color: StoklyTheme.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(StoklyTheme.radiusMd),
              side: const BorderSide(color: StoklyTheme.border),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Text(
                'Belum ada barang untuk dilaporkan.',
                textAlign: TextAlign.center,
                style: TextStyle(color: StoklyTheme.muted, fontSize: 13),
              ),
            ),
          )
        else ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: StoklyTheme.stockBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              border: Border.all(color: StoklyTheme.border),
            ),
            child: DefaultTextStyle(
              style: const TextStyle(
                color: StoklyTheme.forest,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              child: _SalesReportColumns(
                name: Semantics(header: true, child: const Text('Nama barang')),
                quantity: Semantics(
                  header: true,
                  child: const Text('Jumlah', textAlign: TextAlign.end),
                ),
                profit: Semantics(
                  header: true,
                  child: const Text('Untung/rugi', textAlign: TextAlign.end),
                ),
              ),
            ),
          ),
          for (final entry in entries)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: const BoxDecoration(
                color: StoklyTheme.surface,
                border: Border(
                  left: BorderSide(color: StoklyTheme.border),
                  right: BorderSide(color: StoklyTheme.border),
                  bottom: BorderSide(color: StoklyTheme.border),
                ),
              ),
              child: _SalesReportColumns(
                name: Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: StoklyTheme.ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (entry.archived) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: StoklyTheme.surfaceAlt,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: StoklyTheme.border),
                        ),
                        child: const Text(
                          'Arsip',
                          style: TextStyle(
                            color: StoklyTheme.muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                quantity: Text(
                  '${entry.soldQuantity} PCS',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: StoklyTheme.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                profit: _ProfitLossText(
                  amount: entry.profitOrLoss,
                  missing: entry.hasMissingCost,
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
              child: _SalesReportColumns(
                name: const Text('Total'),
                quantity: Text('$totalQty PCS', textAlign: TextAlign.end),
                profit: _ProfitLossText(
                  amount: totalProfit,
                  missing: hasMissingCost,
                  bold: true,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SalesReportColumns extends StatelessWidget {
  const _SalesReportColumns({
    required this.name,
    required this.quantity,
    required this.profit,
  });

  final Widget name;
  final Widget quantity;
  final Widget profit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(flex: 44, child: name),
        const SizedBox(width: 6),
        Expanded(flex: 24, child: quantity),
        const SizedBox(width: 6),
        Expanded(flex: 32, child: profit),
      ],
    );
  }
}

class _ProfitLossText extends StatelessWidget {
  const _ProfitLossText({
    required this.amount,
    required this.missing,
    this.bold = false,
  });

  final BigInt amount;
  final bool missing;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    if (missing) {
      return Text(
        '—',
        textAlign: TextAlign.end,
        style: TextStyle(
          color: StoklyTheme.muted,
          fontSize: 12,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
        ),
      );
    }
    final color = amount > BigInt.zero
        ? StoklyTheme.incomeColor
        : amount.isNegative
        ? StoklyTheme.expenseColor
        : StoklyTheme.muted;
    final text = amount > BigInt.zero ? '+${rupiah(amount)}' : rupiah(amount);
    return Text(
      text,
      textAlign: TextAlign.end,
      style: TextStyle(
        color: color,
        fontSize: 12,
        fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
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
                height: 10,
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
                _LegendDot(label: 'Penjualan', color: StoklyTheme.incomeColor),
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
    this.initialEntry,
    this.isStockOrigin = false,
  });

  final CashKind kind;
  final List<Map<String, Object?>> availableItems;
  final _ManualCashResult? initialEntry;
  final bool isStockOrigin;

  @override
  State<_CashDialog> createState() => _CashDialogState();
}

class _CashDialogState extends State<_CashDialog> {
  static final _wholeNumber = RegExp(r'^[0-9]+$');
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: formatRupiahInput(widget.initialEntry?.amount),
  );
  final _itemName = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _unitPrice = TextEditingController();
  final _salePrice = TextEditingController();
  late final _note = TextEditingController(text: widget.initialEntry?.note);

  bool get _hasSellableItems =>
      widget.availableItems.any((item) => (item['quantity'] as int) > 0);

  late bool _fromItem =
      widget.initialEntry == null &&
      ((widget.kind == CashKind.income && _hasSellableItems) ||
          (widget.kind == CashKind.expense && widget.availableItems.isNotEmpty));
  int? _selectedItemId;
  Uint8List? _photo;

  bool get _isPurchase => widget.kind == CashKind.expense;

  @override
  void initState() {
    super.initState();
    final initialItem = _firstSelectableItem();
    if (initialItem != null) {
      _selectItem(initialItem['id'] as int);
    }
    _quantity.addListener(_refreshTotal);
    _unitPrice.addListener(_refreshTotal);
  }

  Map<String, Object?>? _firstSelectableItem() {
    for (final item in widget.availableItems) {
      if (_isPurchase || (item['quantity'] as int) > 0) {
        return item;
      }
    }
    return null;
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
    final isEditing = widget.initialEntry != null;
    final showModeToggle =
        !isEditing &&
        (_isPurchase ||
            (widget.kind == CashKind.income &&
                widget.availableItems.isNotEmpty));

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
              isEditing
                  ? 'Ubah ${widget.kind.label.toLowerCase()}'
                  : 'Tambah ${widget.kind.label.toLowerCase()}',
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
                          selected:
                              _fromItem &&
                              (_isPurchase
                                  ? _selectedItemId != null
                                  : true),
                          onTap: () => setState(() {
                            _fromItem = true;
                            if (_selectedItemId == null) {
                              final first = _firstSelectableItem();
                              if (first != null) {
                                _selectItem(first['id'] as int);
                              }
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
              if (!_isPurchase || _selectedItemId != null) ...[
                DropdownButtonFormField<int>(
                  initialValue: _selectedItemId,
                  isExpanded: true,
                  hint: Text(
                    _hasSellableItems
                        ? 'Pilih barang'
                        : 'Semua stok barang habis',
                  ),
                  decoration: StoklyTheme.fieldDecoration(
                    label: _isPurchase ? 'Barang dibeli' : 'Barang terjual',
                    icon: Icons.inventory_outlined,
                  ),
                  items: [
                    for (final row in widget.availableItems)
                      DropdownMenuItem<int>(
                        value: row['id'] as int,
                        enabled: _isPurchase || (row['quantity'] as int) > 0,
                        child: Text(
                          (row['quantity'] as int) == 0 && !_isPurchase
                              ? '${row['name']} (Habis)'
                              : '${row['name']} (${row['quantity']} PCS)',
                          overflow: TextOverflow.ellipsis,
                          style: (row['quantity'] as int) == 0 && !_isPurchase
                              ? const TextStyle(color: StoklyTheme.muted)
                              : null,
                        ),
                      ),
                  ],
                  validator: (value) {
                    if (!_isPurchase && value == null) {
                      return 'Pilih barang yang masih memiliki stok.';
                    }
                    return null;
                  },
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
                        return 'Stok tersisa hanya $stock PCS.';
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
                        _isPurchase ? 'Total pengeluaran' : 'Total penjualan',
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
            if (isEditing && widget.isStockOrigin) ...[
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
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: StoklyTheme.muted,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Perubahan nominal dan catatan tidak mengubah jumlah stok barang.',
                        style: TextStyle(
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
    return Material(
      color: selected ? StoklyTheme.forest : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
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
      ),
    );
  }
}
