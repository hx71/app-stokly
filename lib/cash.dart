import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'rupiah.dart';
import 'stock_item_fields.dart';
import 'storage.dart';
import 'theme.dart';

const _monthsId = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _formatTime(DateTime local) =>
    '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';

String _formatDateHeading(DateTime local) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final date = DateTime(local.year, local.month, local.day);
  final full = '${local.day} ${_monthsId[local.month - 1]} ${local.year}';
  if (date == today) return 'Hari ini · $full';
  if (date == today.subtract(const Duration(days: 1))) {
    return 'Kemarin · $full';
  }
  return full;
}

String _formatShortDateTime(DateTime local) =>
    '${local.day} ${_monthsId[local.month - 1]} · ${_formatTime(local)}';

String _originLabel(CashKind kind, String? origin) => switch (kind) {
  CashKind.income =>
    origin == CashOrigin.sale.name ? 'Dari barang' : 'Manual',
  CashKind.expense =>
    origin == CashOrigin.purchase.name ? 'Beli stok' : 'Operasional',
  CashKind.capital => 'Modal',
};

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
    this.onNavigate,
    this.onOpenUnpaidSales,
    this.unpaidFocusVersion = 0,
    this.refreshVersion = 0,
  });

  final StoklyStorage storage;
  final CashKind? kind;
  final ShopProfile profile;
  final VoidCallback onProfile;
  final ValueChanged<int>? onNavigate;
  final VoidCallback? onOpenUnpaidSales;
  final int unpaidFocusVersion;
  final int refreshVersion;

  @override
  State<CashScreen> createState() => _CashScreenState();
}

enum _PeriodFilter {
  all('Semua'),
  today('Hari ini'),
  week('7 hari'),
  month('Bulan ini');

  const _PeriodFilter(this.label);
  final String label;
}

enum _PaymentFilter { all, paid, unpaid }

typedef _ItemSalesReport = ({
  String name,
  bool archived,
  bool deleted,
  int soldQuantity,
  BigInt profitOrLoss,
  bool hasMissingCost,
});

typedef _DashboardData = ({
  List<Map<String, Object?>> cash,
  List<Map<String, Object?>> items,
  BigInt? stockCapital,
});

class _CashScreenState extends State<CashScreen> {
  static final _saleNotePattern = RegExp(r'^(\d+)x\s+(.+)$');
  late Future<_DashboardData> _data = _read();
  bool _saving = false;
  _PeriodFilter _period = _PeriodFilter.all;
  _PaymentFilter _paymentFilter = _PaymentFilter.all;
  String _query = '';
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.kind == CashKind.income && widget.unpaidFocusVersion > 0) {
      _paymentFilter = _PaymentFilter.unpaid;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(CashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshVersion != oldWidget.refreshVersion) {
      _data = _read();
    }
    if (widget.kind == CashKind.income &&
        widget.unpaidFocusVersion != oldWidget.unpaidFocusVersion &&
        widget.unpaidFocusVersion > 0) {
      _paymentFilter = _PaymentFilter.unpaid;
    }
  }

  Future<_DashboardData> _read() async {
    final cash = await widget.storage.cash();
    if (widget.kind != null) {
      return (
        cash: cash,
        items: const <Map<String, Object?>>[],
        stockCapital: BigInt.zero,
      );
    }
    final items = await widget.storage.items(
      includePhotos: false,
      includeArchived: true,
    );
    return (
      cash: cash,
      items: items,
      stockCapital: _computeStockCapital(items),
    );
  }

  static bool _matchesPeriod(String isoCreatedAt, _PeriodFilter period) {
    if (period == _PeriodFilter.all) return true;
    final date = DateTime.tryParse(isoCreatedAt)?.toLocal();
    if (date == null) return false;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    return switch (period) {
      _PeriodFilter.all => true,
      _PeriodFilter.today =>
        date.year == now.year && date.month == now.month && date.day == now.day,
      _PeriodFilter.week =>
        !date.isBefore(todayStart.subtract(const Duration(days: 6))),
      _PeriodFilter.month => date.year == now.year && date.month == now.month,
    };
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

  static String _extractItemNameFromNote(String note) {
    final match = _saleNotePattern.firstMatch(note.trim());
    if (match == null) return 'Barang dihapus';
    final rawName = match.group(2)!;
    final divider = rawName.indexOf(' · ');
    final name = (divider == -1 ? rawName : rawName.substring(0, divider))
        .trim();
    return name.isEmpty ? 'Barang dihapus' : name;
  }

  static String _extractExtraNote(String note) {
    final divider = note.indexOf(' · ');
    if (divider == -1) return '';
    return note.substring(divider + 3).trim();
  }

  static List<_ItemSalesReport> _computeSalesReport(
    List<Map<String, Object?>> items,
    List<Map<String, Object?>> cash,
  ) {
    final idByName = <String, int>{};
    final validItemIds = <int>{};
    final soldQtyById = <int, int>{};
    final profitById = <int, BigInt>{};
    final missingCostIds = <int>{};

    final deletedNames = <String, String>{};
    final deletedQty = <String, int>{};
    final deletedProfit = <String, BigInt>{};
    final deletedMissingCost = <String>{};

    for (final item in items) {
      final id = item['id'] as int;
      validItemIds.add(id);
      idByName[item['name'] as String] = id;
    }

    for (final row in cash) {
      if (row['kind'] != CashKind.income.name ||
          row['origin'] != CashOrigin.sale.name) {
        continue;
      }
      var itemId = row['item_id'] as int?;
      var qty = row['quantity'] as int? ?? 0;
      final note = (row['note'] as String).trim();

      if (itemId == null || qty <= 0) {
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

      final cost = row['cost_of_goods'] as int?;
      if (itemId != null && validItemIds.contains(itemId)) {
        soldQtyById[itemId] = (soldQtyById[itemId] ?? 0) + qty;
        if (cost == null) {
          missingCostIds.add(itemId);
        } else {
          final gain = BigInt.from(row['amount'] as int) - BigInt.from(cost);
          profitById[itemId] = (profitById[itemId] ?? BigInt.zero) + gain;
        }
      } else {
        final parsedName = _extractItemNameFromNote(note);
        final key = itemId != null ? 'id:$itemId' : 'name:$parsedName';
        deletedNames.putIfAbsent(key, () => parsedName);
        deletedQty[key] = (deletedQty[key] ?? 0) + qty;
        if (cost == null) {
          deletedMissingCost.add(key);
        } else {
          final gain = BigInt.from(row['amount'] as int) - BigInt.from(cost);
          deletedProfit[key] = (deletedProfit[key] ?? BigInt.zero) + gain;
        }
      }
    }

    return [
      for (final item in items)
        (
          name: item['name'] as String,
          archived: (item['archived'] as int? ?? 0) == 1,
          deleted: false,
          soldQuantity: soldQtyById[item['id'] as int] ?? 0,
          profitOrLoss: profitById[item['id'] as int] ?? BigInt.zero,
          hasMissingCost: missingCostIds.contains(item['id'] as int),
        ),
      for (final key in deletedNames.keys)
        (
          name: deletedNames[key]!,
          archived: false,
          deleted: true,
          soldQuantity: deletedQty[key] ?? 0,
          profitOrLoss: deletedProfit[key] ?? BigInt.zero,
          hasMissingCost: deletedMissingCost.contains(key),
        ),
    ];
  }

  Future<void> _openTransactionForm(
    CashKind kind, {
    Map<String, Object?>? entry,
  }) async {
    final allItems = switch (kind) {
      CashKind.income || CashKind.expense => await widget.storage.items(
        includePhotos: false,
        includeArchived: true,
      ),
      CashKind.capital => const <Map<String, Object?>>[],
    };
    if (!mounted) return;

    final availableItems = entry != null
        ? const <Map<String, Object?>>[]
        : allItems.where((row) => (row['archived'] as int? ?? 0) == 0).toList();
    final existingNames = {
      for (final row in allItems) (row['name'] as String).trim().toLowerCase(),
    };

    _SyncedEditContext? syncedEdit;
    if (entry != null &&
        (entry['origin'] == CashOrigin.sale.name ||
            entry['origin'] == CashOrigin.purchase.name)) {
      final itemId = entry['item_id'] as int?;
      final oldQty = entry['quantity'] as int?;
      if (itemId != null && oldQty != null && oldQty > 0) {
        final match = allItems.where((row) => row['id'] == itemId).firstOrNull;
        if (match != null) {
          final amount = entry['amount'] as int;
          syncedEdit = _SyncedEditContext(
            itemName: match['name'] as String,
            currentStock: match['quantity'] as int,
            oldQuantity: oldQty,
            unitPrice: (amount / oldQty).round(),
            extraNote: _extractExtraNote(entry['note'] as String),
          );
        }
      }
    }

    final result = await showDialog<_CashDialogResult>(
      context: context,
      builder: (_) => _CashDialog(
        kind: kind,
        availableItems: availableItems,
        existingNames: existingNames,
        initialEntry: entry == null
            ? null
            : _ManualCashResult(
                amount: entry['amount'] as int,
                note: entry['note'] as String,
                customerName: entry['customer_name'] as String?,
                paidAmount: kind == CashKind.income
                    ? cashPaidAmount(entry)
                    : null,
              ),
        syncedEdit: syncedEdit,
        isStockOrigin:
            entry?['origin'] == CashOrigin.purchase.name ||
            entry?['origin'] == CashOrigin.sale.name,
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _saving = true);
    try {
      switch (result) {
        case _ManualCashResult(
          :final amount,
          :final note,
          :final customerName,
          :final paidAmount,
        ):
          if (entry == null) {
            await widget.storage.recordCash(
              kind,
              amount,
              note,
              customerName: customerName,
              paidAmount: paidAmount,
            );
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
                  customerName: customerName,
                  paidAmount: paidAmount,
                );
              case CashKind.expense:
                await widget.storage.updateExpense(
                  id: id,
                  amount: amount,
                  note: note,
                );
            }
          }
        case _SyncedStockEditResult(
          :final quantity,
          :final unitPrice,
          :final note,
          :final customerName,
          :final paidAmount,
        ):
          final id = entry!['id'] as int;
          if (kind == CashKind.income) {
            await widget.storage.updateSale(
              id: id,
              quantity: quantity,
              unitPrice: unitPrice,
              note: note,
              customerName: customerName,
              paidAmount: paidAmount,
            );
          } else {
            await widget.storage.updatePurchase(
              id: id,
              quantity: quantity,
              unitCost: unitPrice,
              note: note,
            );
          }
        case _SaleCashResult(
          :final itemId,
          :final quantity,
          :final unitPrice,
          :final note,
          :final customerName,
          :final paidAmount,
        ):
          await widget.storage.recordSale(
            itemId: itemId,
            quantity: quantity,
            unitPrice: unitPrice,
            note: note,
            customerName: customerName,
            paidAmount: paidAmount,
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

  Future<void> _addSalePayment(Map<String, Object?> entry) async {
    final payment = await showDialog<int>(
      context: context,
      builder: (_) => _SalePaymentDialog(entry: entry),
    );
    if (!mounted || payment == null) return;
    setState(() => _saving = true);
    try {
      await widget.storage.addSalePayment(
        id: entry['id'] as int,
        payment: payment,
      );
      final remainingAfter = cashRemainingAmount(entry) - payment;
      if (mounted) {
        setState(() {
          _data = _read();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              remainingAfter <= 0
                  ? 'Pembayaran lunas tercatat.'
                  : 'Pembayaran ${rupiah(BigInt.from(payment))} tercatat.',
            ),
          ),
        );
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
          const SnackBar(
            content: Text('Pembayaran gagal disimpan. Coba lagi.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyUnpaidBill(Map<String, Object?> entry) async {
    final customer = (entry['customer_name'] as String? ?? '').trim();
    final note = (entry['note'] as String).trim();
    final total = entry['amount'] as int;
    final paid = cashPaidAmount(entry);
    final remaining = cashRemainingAmount(entry);
    final lines = <String>[
      'Tagihan ${widget.profile.name}',
      if (customer.isNotEmpty) 'Pembeli: $customer',
      'Pesanan: ${note.isEmpty ? 'Penjualan' : note}',
      'Total: ${rupiah(BigInt.from(total))}',
      'Sudah dibayar: ${rupiah(BigInt.from(paid))}',
      'Sisa tagihan: ${rupiah(BigInt.from(remaining))}',
    ];
    try {
      await Clipboard.setData(ClipboardData(text: lines.join('\n')));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ringkasan tagihan disalin.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyalin tagihan.')),
        );
      }
    }
  }

  Future<void> _deleteTransaction(
    CashKind kind,
    Map<String, Object?> entry,
  ) async {
    final origin = entry['origin'] as String?;
    final itemId = entry['item_id'] as int?;
    final qty = entry['quantity'] as int?;
    final hasStockLink =
        itemId != null &&
        qty != null &&
        qty > 0 &&
        (origin == CashOrigin.sale.name || origin == CashOrigin.purchase.name);
    var adjustStock = hasStockLink;
    final amountText = rupiah(BigInt.from(entry['amount'] as int));
    final note = (entry['note'] as String).trim();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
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
              Expanded(child: Text('Hapus transaksi?')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                note.isEmpty
                    ? '${kind.label} sebesar $amountText akan dihapus.'
                    : '${kind.label} "$note" sebesar $amountText akan dihapus.',
              ),
              if (hasStockLink) ...[
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: adjustStock,
                  onChanged: (value) =>
                      setDialogState(() => adjustStock = value ?? true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    origin == CashOrigin.sale.name
                        ? 'Kembalikan stok barang (+$qty PCS)'
                        : 'Kurangi stok barang (−$qty PCS)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: StoklyTheme.expenseColor,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Hapus'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    try {
      await widget.storage.deleteCash(
        entry['id'] as int,
        adjustStock: adjustStock,
      );
      if (mounted) {
        setState(() {
          _data = _read();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${kind.label} berhasil dihapus.')),
        );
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
          const SnackBar(content: Text('Transaksi gagal dihapus. Coba lagi.')),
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
      floatingActionButton: kind == null
          ? null
          : FloatingActionButton(
              backgroundColor: _kindStyle(kind).color,
              foregroundColor: Colors.white,
              onPressed: _saving ? null : () => _openTransactionForm(kind),
              tooltip: 'Tambah ${kind.label.toLowerCase()}',
              child: const Icon(Icons.add, size: StoklyTheme.addIconSize),
            ),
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
                totals[category]! + BigInt.from(cashPaidAmount(row));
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
    return AppBar(
      titleSpacing: 16,
      title: Text(kind.label),
      bottom: _saving
          ? const PreferredSize(
              preferredSize: Size.fromHeight(3),
              child: LinearProgressIndicator(),
            )
          : null,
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
    final unpaidIncome = cash.fold<BigInt>(
      BigInt.zero,
      (sum, row) => sum + BigInt.from(cashRemainingAmount(row)),
    );

    final periodCash = _period == _PeriodFilter.all
        ? cash
        : cash
              .where(
                (row) => _matchesPeriod(row['created_at'] as String, _period),
              )
              .toList();
    final periodTotals = {
      for (final item in CashKind.values) item.name: BigInt.zero,
    };
    for (final row in periodCash) {
      final category = row['kind'] as String;
      periodTotals[category] =
          periodTotals[category]! + BigInt.from(cashPaidAmount(row));
    }
    final salesReport = _computeSalesReport(data.items, periodCash);
    final recentCash = periodCash
        .where(
          (row) =>
              row['kind'] == CashKind.income.name ||
              row['kind'] == CashKind.expense.name,
        )
        .take(5)
        .toList();

    var result = BigInt.zero;
    var included = 0;
    var excluded = 0;
    for (final row in periodCash) {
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
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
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
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      rupiah(balance),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Modal + penjualan − pengeluaran',
                    style: TextStyle(
                      color: StoklyTheme.mint.withValues(alpha: 0.82),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _HeroActionButton(
                          label: 'Catat penjualan',
                          icon: Icons.south_west,
                          onTap: _saving
                              ? null
                              : () => _openTransactionForm(CashKind.income),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _HeroActionButton(
                          label: 'Catat pengeluaran',
                          icon: Icons.north_east,
                          onTap: _saving
                              ? null
                              : () => _openTransactionForm(CashKind.expense),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _DashboardStatCard(
                    label: 'Total modal',
                    value: rupiah(capital),
                    icon: Icons.account_balance_wallet_outlined,
                    color: StoklyTheme.capitalColor,
                    background: StoklyTheme.capitalBg,
                    onTap: widget.onNavigate == null
                        ? null
                        : () => widget.onNavigate!(2),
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
                    onTap: widget.onNavigate == null
                        ? null
                        : () => widget.onNavigate!(2),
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
              onTap: widget.onNavigate == null
                  ? null
                  : () => widget.onNavigate!(1),
            ),
            if (unpaidIncome > BigInt.zero) ...[
              const SizedBox(height: 10),
              _DashboardStatCard(
                label: 'Belum lunas',
                value: rupiah(unpaidIncome),
                icon: Icons.schedule_rounded,
                color: StoklyTheme.warningColor,
                background: StoklyTheme.warningBg,
                onTap: widget.onOpenUnpaidSales ??
                    (widget.onNavigate == null
                        ? null
                        : () => widget.onNavigate!(3)),
              ),
            ],
            if (remainingCapital.isNegative && balance >= BigInt.zero) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: StoklyTheme.surface,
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
                        'Sisa modal negatif karena pengeluaran telah melebihi modal awal dan ditutup dari hasil penjualan.',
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
            if (cash.isNotEmpty) ...[
              const SizedBox(height: 10),
              _PeriodFilterBar(
                selected: _period,
                onSelected: (period) => setState(() => _period = period),
              ),
            ],
            const SizedBox(height: 10),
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
                        periodTotals[[
                          CashKind.income,
                          CashKind.expense,
                        ][i].name]!,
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
                      onTap: widget.onNavigate == null
                          ? null
                          : () => widget.onNavigate!(i == 0 ? 3 : 4),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            _CashFlowSummaryCard(
              capital: periodTotals['capital']!,
              income: periodTotals['income']!,
              expense: periodTotals['expense']!,
              transactionCount: periodCash.length,
            ),
            if (recentCash.isNotEmpty) ...[
              const SizedBox(height: 16),
              _RecentCashSection(
                entries: recentCash,
                onTapEntry: widget.onNavigate == null
                    ? null
                    : (kind) => widget.onNavigate!(
                        kind == CashKind.income ? 3 : 4,
                      ),
              ),
            ],
            const SizedBox(height: 16),
            _SalesReportSection(entries: salesReport),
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
    final allKindEntries = cash
        .where((row) => row['kind'] == kind.name)
        .toList();
    final periodKindEntries = allKindEntries
        .where((row) => _matchesPeriod(row['created_at'] as String, _period))
        .toList();
    final unpaidCount = kind == CashKind.income
        ? periodKindEntries
              .where((row) => cashRemainingAmount(row) > 0)
              .length
        : 0;
    final activePaymentFilter = kind == CashKind.income && unpaidCount > 0
        ? _paymentFilter
        : _PaymentFilter.all;

    final query = _query.trim().toLowerCase();
    final entries = periodKindEntries.where((row) {
      if (kind == CashKind.income) {
        final remaining = cashRemainingAmount(row);
        if (activePaymentFilter == _PaymentFilter.paid && remaining > 0) {
          return false;
        }
        if (activePaymentFilter == _PaymentFilter.unpaid && remaining == 0) {
          return false;
        }
      }
      if (query.isNotEmpty) {
        final note = (row['note'] as String).toLowerCase();
        final customer = (row['customer_name'] as String? ?? '').toLowerCase();
        if (!note.contains(query) && !customer.contains(query)) return false;
      }
      return true;
    }).toList();
    final filteredPaidTotal = entries.fold<BigInt>(
      BigInt.zero,
      (sum, row) => sum + BigInt.from(cashPaidAmount(row)),
    );
    final filteredBilledTotal = entries.fold<BigInt>(
      BigInt.zero,
      (sum, row) => sum + BigInt.from(row['amount'] as int),
    );
    final filteredUnpaidTotal = filteredBilledTotal - filteredPaidTotal;

    var stockTotal = BigInt.zero;
    var manualTotal = BigInt.zero;
    if (kind == CashKind.income || kind == CashKind.expense) {
      for (final row in entries) {
        final amount = BigInt.from(cashPaidAmount(row));
        final origin = row['origin'] as String?;
        if (origin == CashOrigin.sale.name ||
            origin == CashOrigin.purchase.name) {
          stockTotal += amount;
        } else {
          manualTotal += amount;
        }
      }
    }
    final showBreakdown =
        filteredUnpaidTotal == BigInt.zero &&
        stockTotal > BigInt.zero &&
        manualTotal > BigInt.zero;
    final dayGroups = _groupByDay(entries);
    final periodTitle = _period == _PeriodFilter.all
        ? 'Total ${kind.label.toLowerCase()}'
        : 'Total ${kind.label.toLowerCase()} · ${_period.label}';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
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
                              periodTitle,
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
                          rupiah(filteredPaidTotal),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (kind == CashKind.income &&
                          filteredUnpaidTotal > BigInt.zero) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Tagihan ${rupiah(filteredBilledTotal)} · Belum lunas ${rupiah(filteredUnpaidTotal)}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ] else if (showBreakdown) ...[
                        const SizedBox(height: 8),
                        Text(
                          kind == CashKind.income
                              ? 'Dari barang ${rupiah(stockTotal)} · Manual ${rupiah(manualTotal)}'
                              : 'Beli stok ${rupiah(stockTotal)} · Operasional ${rupiah(manualTotal)}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (allKindEntries.isNotEmpty)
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
                          hintText: kind == CashKind.income
                              ? 'Cari nama atau keterangan…'
                              : 'Cari keterangan…',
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
                      _PeriodFilterBar(
                        selected: _period,
                        onSelected: (period) =>
                            setState(() => _period = period),
                      ),
                      if (kind == CashKind.income && unpaidCount > 0) ...[
                        const SizedBox(height: 8),
                        _PaymentStatusFilterBar(
                          selected: activePaymentFilter,
                          unpaidCount: unpaidCount,
                          onSelected: (filter) =>
                              setState(() => _paymentFilter = filter),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (allKindEntries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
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
                          'Ketuk tombol + untuk mencatat ${kind.label.toLowerCase()}.',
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
            else if (entries.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24, 16, 24, 96),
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
                          'Transaksi tidak ditemukan',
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
                sliver: SliverList.separated(
                  itemCount: dayGroups.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final group = dayGroups[index];
                    return _CashDayGroupCard(
                      day: group.day,
                      subtotal: group.subtotal,
                      kind: kind,
                      entries: group.entries,
                      disabled: _saving,
                      onEdit: (row) => _openTransactionForm(kind, entry: row),
                      onDelete: (row) => _deleteTransaction(kind, row),
                      onPay: kind == CashKind.income ? _addSalePayment : null,
                      onCopyBill:
                          kind == CashKind.income ? _copyUnpaidBill : null,
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  static List<
    ({DateTime day, BigInt subtotal, List<Map<String, Object?>> entries})
  >
  _groupByDay(List<Map<String, Object?>> entries) {
    final groups =
        <
          DateTime,
          ({DateTime day, BigInt subtotal, List<Map<String, Object?>> entries})
        >{};
    for (final row in entries) {
      final local = DateTime.parse(row['created_at'] as String).toLocal();
      final day = DateTime(local.year, local.month, local.day);
      final amount = BigInt.from(cashPaidAmount(row));
      final existing = groups[day];
      if (existing == null) {
        groups[day] = (day: day, subtotal: amount, entries: [row]);
      } else {
        existing.entries.add(row);
        groups[day] = (
          day: existing.day,
          subtotal: existing.subtotal + amount,
          entries: existing.entries,
        );
      }
    }
    return groups.values.toList();
  }
}

class _PeriodFilterBar extends StatelessWidget {
  const _PeriodFilterBar({required this.selected, required this.onSelected});

  final _PeriodFilter selected;
  final ValueChanged<_PeriodFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < _PeriodFilter.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Material(
              color: selected == _PeriodFilter.values[i]
                  ? StoklyTheme.forest
                  : StoklyTheme.surface,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                onTap: () => onSelected(_PeriodFilter.values[i]),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: selected == _PeriodFilter.values[i]
                          ? StoklyTheme.forest
                          : StoklyTheme.border,
                    ),
                  ),
                  child: Text(
                    _PeriodFilter.values[i].label,
                    style: TextStyle(
                      color: selected == _PeriodFilter.values[i]
                          ? Colors.white
                          : StoklyTheme.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PaymentStatusFilterBar extends StatelessWidget {
  const _PaymentStatusFilterBar({
    required this.selected,
    required this.unpaidCount,
    required this.onSelected,
  });

  final _PaymentFilter selected;
  final int unpaidCount;
  final ValueChanged<_PaymentFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final items = [
      (_PaymentFilter.all, 'Semua status'),
      (_PaymentFilter.paid, 'Lunas'),
      (_PaymentFilter.unpaid, 'Belum lunas ($unpaidCount)'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Material(
              color: selected == items[i].$1
                  ? (items[i].$1 == _PaymentFilter.unpaid
                        ? StoklyTheme.warningColor
                        : StoklyTheme.forest)
                  : StoklyTheme.surface,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                onTap: () => onSelected(items[i].$1),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: selected == items[i].$1
                          ? (items[i].$1 == _PaymentFilter.unpaid
                                ? StoklyTheme.warningColor
                                : StoklyTheme.forest)
                          : StoklyTheme.border,
                    ),
                  ),
                  child: Text(
                    items[i].$2,
                    style: TextStyle(
                      color: selected == items[i].$1
                          ? Colors.white
                          : StoklyTheme.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroActionButton extends StatelessWidget {
  const _HeroActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(11),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: StoklyTheme.mint),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentCashSection extends StatelessWidget {
  const _RecentCashSection({required this.entries, this.onTapEntry});

  final List<Map<String, Object?>> entries;
  final ValueChanged<CashKind>? onTapEntry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Catatan terbaru',
          style: TextStyle(
            color: StoklyTheme.ink,
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: StoklyTheme.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, color: StoklyTheme.border),
                _buildRow(entries[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRow(Map<String, Object?> row) {
    final kind = row['kind'] == CashKind.income.name
        ? CashKind.income
        : CashKind.expense;
    final style = _kindStyle(kind);
    final local = DateTime.parse(row['created_at'] as String).toLocal();
    final note = (row['note'] as String).trim();
    final customer = (row['customer_name'] as String? ?? '').trim();
    final paid = cashPaidAmount(row);
    final remaining = cashRemainingAmount(row);
    final signedAmount = kind == CashKind.income
        ? '+${rupiah(BigInt.from(paid))}'
        : '−${rupiah(BigInt.from(paid))}';
    final metaParts = [
      if (customer.isNotEmpty) customer,
      _formatShortDateTime(local),
      _originLabel(kind, row['origin'] as String?),
      if (remaining > 0) 'Belum lunas',
    ];
    final meta = metaParts.join(' · ');

    return InkWell(
      onTap: onTapEntry == null ? null : () => onTapEntry!(kind),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            StoklyIconBadge(
              icon: style.icon,
              color: style.color,
              background: style.bg,
              size: 34,
              iconSize: 16,
              radius: 10,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.isEmpty ? kind.label : note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: StoklyTheme.ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: StoklyTheme.muted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  signedAmount,
                  style: TextStyle(
                    color: style.color,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (remaining > 0)
                  Text(
                    'Sisa ${rupiah(BigInt.from(remaining))}',
                    style: const TextStyle(
                      color: StoklyTheme.warningColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CashDayGroupCard extends StatelessWidget {
  const _CashDayGroupCard({
    required this.day,
    required this.subtotal,
    required this.kind,
    required this.entries,
    required this.disabled,
    required this.onEdit,
    required this.onDelete,
    this.onPay,
    this.onCopyBill,
  });

  final DateTime day;
  final BigInt subtotal;
  final CashKind kind;
  final List<Map<String, Object?>> entries;
  final bool disabled;
  final ValueChanged<Map<String, Object?>> onEdit;
  final ValueChanged<Map<String, Object?>> onDelete;
  final ValueChanged<Map<String, Object?>>? onPay;
  final ValueChanged<Map<String, Object?>>? onCopyBill;

  @override
  Widget build(BuildContext context) {
    final style = _kindStyle(kind);
    final subtotalText = kind == CashKind.expense
        ? '−${rupiah(subtotal)}'
        : '+${rupiah(subtotal)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _formatDateHeading(day),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: StoklyTheme.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                subtotalText,
                style: TextStyle(
                  color: style.color,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: StoklyTheme.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: StoklyTheme.border),
                _CashEntryTile(
                  row: entries[i],
                  kind: kind,
                  color: style.color,
                  editTooltip: 'Ubah ${kind.label.toLowerCase()}',
                  deleteTooltip: 'Hapus ${kind.label.toLowerCase()}',
                  onTap: disabled ? null : () => onEdit(entries[i]),
                  onDelete: disabled ? null : () => onDelete(entries[i]),
                  onPay: disabled || onPay == null
                      ? null
                      : () => onPay!(entries[i]),
                  onCopyBill: disabled || onCopyBill == null
                      ? null
                      : () => onCopyBill!(entries[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CashEntryTile extends StatelessWidget {
  const _CashEntryTile({
    required this.row,
    required this.kind,
    required this.color,
    required this.editTooltip,
    required this.deleteTooltip,
    required this.onTap,
    required this.onDelete,
    this.onPay,
    this.onCopyBill,
  });

  final Map<String, Object?> row;
  final CashKind kind;
  final Color color;
  final String editTooltip;
  final String deleteTooltip;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final VoidCallback? onPay;
  final VoidCallback? onCopyBill;

  @override
  Widget build(BuildContext context) {
    final local = DateTime.parse(row['created_at'] as String).toLocal();
    final note = (row['note'] as String).trim();
    final customer = (row['customer_name'] as String? ?? '').trim();
    final amountText = rupiah(BigInt.from(row['amount'] as int));
    final originText = _originLabel(kind, row['origin'] as String?);
    final isSale = kind == CashKind.income;
    final paid = cashPaidAmount(row);
    final remaining = cashRemainingAmount(row);
    final isUnpaid = isSale && remaining > 0;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        note.isEmpty ? kind.label : note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: StoklyTheme.ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      if (customer.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.person_outline,
                              size: 13,
                              color: StoklyTheme.muted,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                customer,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: StoklyTheme.muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    amountText,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: isUnpaid ? StoklyTheme.ink : color,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            if (isUnpaid) ...[
              const SizedBox(height: 6),
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: StoklyTheme.warningBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: StoklyTheme.warningColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Dibayar ${rupiah(BigInt.from(paid))}',
                      style: const TextStyle(
                        color: StoklyTheme.ink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      'Sisa ${rupiah(BigInt.from(remaining))}',
                      style: const TextStyle(
                        color: StoklyTheme.warningColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  _formatTime(local),
                  style: const TextStyle(
                    color: StoklyTheme.muted,
                    fontSize: 11.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: StoklyTheme.surfaceAlt,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: StoklyTheme.border),
                  ),
                  child: Text(
                    originText,
                    style: const TextStyle(
                      color: StoklyTheme.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isSale) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isUnpaid
                          ? StoklyTheme.warningBg
                          : StoklyTheme.incomeBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isUnpaid ? 'Belum lunas' : 'Lunas',
                      style: TextStyle(
                        color: isUnpaid
                            ? StoklyTheme.warningColor
                            : StoklyTheme.incomeColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (isUnpaid && onPay != null) ...[
                  Material(
                    color: StoklyTheme.stockBg,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onPay,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        child: Text(
                          'Bayar',
                          style: TextStyle(
                            color: StoklyTheme.forest,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onCopyBill != null)
                    IconButton(
                      tooltip: 'Salin tagihan',
                      onPressed: onCopyBill,
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      icon: const Icon(
                        Icons.copy_rounded,
                        color: StoklyTheme.muted,
                        size: 16,
                      ),
                    ),
                ],
                IconButton(
                  tooltip: editTooltip,
                  onPressed: onTap,
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: StoklyTheme.muted,
                    size: 17,
                  ),
                ),
                IconButton(
                  tooltip: deleteTooltip,
                  onPressed: onDelete,
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: StoklyTheme.muted,
                    size: 17,
                  ),
                ),
              ],
            ),
          ],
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
                    if (entry.archived || entry.deleted) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: entry.deleted
                              ? StoklyTheme.expenseBg
                              : StoklyTheme.surfaceAlt,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: entry.deleted
                                ? StoklyTheme.expenseColor.withValues(
                                    alpha: 0.25,
                                  )
                                : StoklyTheme.border,
                          ),
                        ),
                        child: Text(
                          entry.deleted ? 'Dihapus' : 'Arsip',
                          style: TextStyle(
                            color: entry.deleted
                                ? StoklyTheme.expenseColor
                                : StoklyTheme.muted,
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
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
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
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: StoklyTheme.border),
      ),
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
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
  const _ManualCashResult({
    required this.amount,
    required this.note,
    this.customerName,
    this.paidAmount,
  });

  final int amount;
  final String note;
  final String? customerName;
  final int? paidAmount;
}

class _SyncedStockEditResult extends _CashDialogResult {
  const _SyncedStockEditResult({
    required this.quantity,
    required this.unitPrice,
    required this.note,
    this.customerName,
    this.paidAmount,
  });

  final int quantity;
  final int unitPrice;
  final String note;
  final String? customerName;
  final int? paidAmount;
}

class _SaleCashResult extends _CashDialogResult {
  const _SaleCashResult({
    required this.itemId,
    required this.quantity,
    required this.unitPrice,
    required this.note,
    this.customerName,
    this.paidAmount,
  });

  final int itemId;
  final int quantity;
  final int unitPrice;
  final String note;
  final String? customerName;
  final int? paidAmount;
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

class _SyncedEditContext {
  const _SyncedEditContext({
    required this.itemName,
    required this.currentStock,
    required this.oldQuantity,
    required this.unitPrice,
    required this.extraNote,
  });

  final String itemName;
  final int currentStock;
  final int oldQuantity;
  final int unitPrice;
  final String extraNote;
}

class _CashDialog extends StatefulWidget {
  const _CashDialog({
    required this.kind,
    this.availableItems = const [],
    this.existingNames = const {},
    this.initialEntry,
    this.syncedEdit,
    this.isStockOrigin = false,
  });

  final CashKind kind;
  final List<Map<String, Object?>> availableItems;
  final Set<String> existingNames;
  final _ManualCashResult? initialEntry;
  final _SyncedEditContext? syncedEdit;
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
  late final _quantity = TextEditingController(
    text: widget.syncedEdit?.oldQuantity.toString() ?? '1',
  );
  late final _unitPrice = TextEditingController(
    text: formatRupiahInput(widget.syncedEdit?.unitPrice),
  );
  final _salePrice = TextEditingController();
  late final _note = TextEditingController(
    text: widget.syncedEdit?.extraNote ?? widget.initialEntry?.note,
  );
  late final _customerName = TextEditingController(
    text: widget.initialEntry?.customerName,
  );
  late bool _isPaidFull = _initialIsPaidFull();
  late final _paidAmount = TextEditingController(
    text: _isPaidFull ? '' : formatRupiahInput(widget.initialEntry?.paidAmount),
  );

  bool _initialIsPaidFull() {
    final entry = widget.initialEntry;
    if (widget.kind != CashKind.income || entry == null) return true;
    final paid = entry.paidAmount;
    return paid == null || paid >= entry.amount;
  }

  bool get _hasSellableItems =>
      widget.availableItems.any((item) => (item['quantity'] as int) > 0);

  late bool _fromItem =
      widget.initialEntry == null &&
      ((widget.kind == CashKind.income && _hasSellableItems) ||
          (widget.kind == CashKind.expense && widget.availableItems.isNotEmpty));
  int? _selectedItemId;
  Uint8List? _photo;

  bool get _isPurchase => widget.kind == CashKind.expense;
  bool get _isSale => widget.kind == CashKind.income;
  bool get _isSyncedEdit => widget.syncedEdit != null;

  @override
  void initState() {
    super.initState();
    if (!_isSyncedEdit) {
      final initialItem = _firstSelectableItem();
      if (initialItem != null) {
        _selectItem(initialItem['id'] as int);
      }
    }
    _amount.addListener(_refreshTotal);
    _quantity.addListener(_refreshTotal);
    _unitPrice.addListener(_refreshTotal);
    _paidAmount.addListener(_refreshTotal);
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

  void _stepQuantity(int delta, {int minQty = 1, int? maxQty}) {
    final current = int.tryParse(_quantity.text.trim()) ?? 0;
    var next = current + delta;
    if (next < minQty) next = minQty;
    if (maxQty != null && next > maxQty) next = maxQty;
    final nextText = next.toString();
    _quantity.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
  }

  Widget _quantityStepper({int minQty = 1, int? maxQty}) {
    final current = int.tryParse(_quantity.text.trim()) ?? 0;
    final canDecrement = current > minQty;
    final canIncrement = maxQty == null || current < maxQty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Kurangi jumlah',
          onPressed: canDecrement
              ? () => _stepQuantity(-1, minQty: minQty, maxQty: maxQty)
              : null,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          icon: const Icon(Icons.remove_rounded, size: 18),
        ),
        IconButton(
          tooltip: 'Tambah jumlah',
          onPressed: canIncrement
              ? () => _stepQuantity(1, minQty: minQty, maxQty: maxQty)
              : null,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          icon: const Icon(Icons.add_rounded, size: 18),
        ),
        const SizedBox(width: 4),
      ],
    );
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
    if (_isPurchase) {
      final sale = row['sale_price'] as int?;
      _salePrice.text = sale != null && sale > 0 ? formatRupiahInput(sale) : '';
    }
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
    _amount.removeListener(_refreshTotal);
    _quantity.removeListener(_refreshTotal);
    _unitPrice.removeListener(_refreshTotal);
    _paidAmount.removeListener(_refreshTotal);
    _amount.dispose();
    _itemName.dispose();
    _quantity.dispose();
    _unitPrice.dispose();
    _salePrice.dispose();
    _note.dispose();
    _customerName.dispose();
    _paidAmount.dispose();
    super.dispose();
  }

  BigInt _currentTotal() {
    if (_isSyncedEdit || _fromItem) {
      final qty = BigInt.tryParse(_quantity.text.trim()) ?? BigInt.zero;
      final price = parseRupiahInput(_unitPrice.text);
      return qty > BigInt.zero && price != null && price > 0
          ? qty * BigInt.from(price)
          : BigInt.zero;
    }
    final amount = parseRupiahInput(_amount.text);
    return amount != null && amount > 0 ? BigInt.from(amount) : BigInt.zero;
  }

  int? _resolvedPaidAmount() {
    if (!_isSale || _isPaidFull) return null;
    final text = _paidAmount.text.trim();
    if (text.isEmpty) return 0;
    return parseRupiahInput(text) ?? 0;
  }

  String? _resolvedCustomerName() {
    if (!_isSale) return null;
    final trimmed = _customerName.text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final customerName = _resolvedCustomerName();
    final paidAmount = _resolvedPaidAmount();
    if (_isSyncedEdit) {
      Navigator.pop(
        context,
        _SyncedStockEditResult(
          quantity: int.parse(_quantity.text.trim()),
          unitPrice: parseRupiahInput(_unitPrice.text)!,
          note: _note.text.trim(),
          customerName: customerName,
          paidAmount: paidAmount,
        ),
      );
    } else if (_fromItem && _isPurchase) {
      final parsedSale = _salePrice.text.trim().isEmpty
          ? null
          : parseRupiahInput(_salePrice.text);
      Navigator.pop(
        context,
        _PurchaseCashResult(
          itemId: _selectedItemId,
          itemName: _selectedItemId == null ? _itemName.text.trim() : null,
          quantity: int.parse(_quantity.text.trim()),
          unitCost: parseRupiahInput(_unitPrice.text)!,
          salePrice: parsedSale,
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
          customerName: customerName,
          paidAmount: paidAmount,
        ),
      );
    } else {
      Navigator.pop(
        context,
        _ManualCashResult(
          amount: parseRupiahInput(_amount.text)!,
          note: _note.text.trim(),
          customerName: customerName,
          paidAmount: paidAmount,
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

    final qty = BigInt.tryParse(_quantity.text.trim()) ?? BigInt.zero;
    final price = parseRupiahInput(_unitPrice.text);
    final total = qty > BigInt.zero && price != null && price > 0
        ? qty * BigInt.from(price)
        : BigInt.zero;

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
                              (_isPurchase ? _selectedItemId != null : true),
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
            if (_isSyncedEdit) ...[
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
                  children: [
                    const Icon(
                      Icons.inventory_2_outlined,
                      size: 18,
                      color: StoklyTheme.forest,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.syncedEdit!.itemName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: StoklyTheme.ink,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Stok saat ini: ${widget.syncedEdit!.currentStock} PCS',
                            style: const TextStyle(
                              color: StoklyTheme.muted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _quantity,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: StoklyTheme.fieldDecoration(
                  label: _isPurchase ? 'Jumlah dibeli' : 'Jumlah terjual',
                  icon: Icons.numbers_rounded,
                ).copyWith(
                  suffixIcon: _quantityStepper(
                    minQty: _isPurchase
                        ? (widget.syncedEdit!.oldQuantity -
                                  widget.syncedEdit!.currentStock)
                              .clamp(1, widget.syncedEdit!.oldQuantity)
                        : 1,
                    maxQty: _isPurchase
                        ? null
                        : widget.syncedEdit!.currentStock +
                              widget.syncedEdit!.oldQuantity,
                  ),
                ),
                validator: (value) {
                  final digits = value?.trim() ?? '';
                  final parsed = int.tryParse(digits);
                  if (!_wholeNumber.hasMatch(digits) ||
                      parsed == null ||
                      parsed <= 0) {
                    return 'Masukkan jumlah lebih dari 0.';
                  }
                  final synced = widget.syncedEdit!;
                  if (!_isPurchase) {
                    final maxQty = synced.currentStock + synced.oldQuantity;
                    if (parsed > maxQty) {
                      return 'Stok tersedia maksimal $maxQty PCS.';
                    }
                  } else if (synced.currentStock + (parsed - synced.oldQuantity) <
                      0) {
                    final minQty = synced.oldQuantity - synced.currentStock;
                    return 'Minimal $minQty PCS agar stok tidak negatif.';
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
                        rupiah(total),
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
            ] else if (_fromItem) ...[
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
                  existingNames: widget.existingNames,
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
                  ).copyWith(
                    suffixIcon: _quantityStepper(
                      maxQty: _isPurchase
                          ? null
                          : (_selectedItem?['quantity'] as int?),
                    ),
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
                if (_isPurchase) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _salePrice,
                    inputFormatters: const [RupiahInputFormatter()],
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: StoklyTheme.fieldDecoration(
                      label: 'Harga jual satuan (opsional)',
                      prefixText: 'Rp ',
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return null;
                      if (parseRupiahInput(text) == null) {
                        return 'Masukkan harga jual yang valid.';
                      }
                      return null;
                    },
                  ),
                ],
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
                        rupiah(total),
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
            if (_isSale) ...[
              const SizedBox(height: 14),
              const Text(
                'Status pembayaran',
                style: TextStyle(
                  color: StoklyTheme.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: StoklyTheme.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: StoklyTheme.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeButton(
                        label: 'Lunas',
                        selected: _isPaidFull,
                        onTap: () => setState(() => _isPaidFull = true),
                      ),
                    ),
                    Expanded(
                      child: _ModeButton(
                        label: 'Belum lunas',
                        selected: !_isPaidFull,
                        onTap: () => setState(() => _isPaidFull = false),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_isPaidFull) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _paidAmount,
                  inputFormatters: const [RupiahInputFormatter()],
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  decoration: StoklyTheme.fieldDecoration(
                    label: 'Sudah dibayar (Rp)',
                    hint: '0',
                    prefixText: 'Rp ',
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return null;
                    final parsed = parseRupiahInput(text);
                    if (parsed == null) {
                      return 'Masukkan nominal pembayaran yang valid.';
                    }
                    final currentTotal = _currentTotal();
                    if (currentTotal > BigInt.zero) {
                      final paidBig = BigInt.from(parsed);
                      if (paidBig > currentTotal) {
                        return 'Nominal melebihi total penjualan.';
                      }
                      if (paidBig == currentTotal) {
                        return 'Untuk pembayaran penuh, pilih status Lunas.';
                      }
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Builder(
                  builder: (context) {
                    final currentTotal = _currentTotal();
                    final paid = BigInt.from(
                      parseRupiahInput(_paidAmount.text) ?? 0,
                    );
                    final remaining = currentTotal > paid
                        ? currentTotal - paid
                        : BigInt.zero;
                    final half = currentTotal >= BigInt.two
                        ? currentTotal ~/ BigInt.two
                        : BigInt.zero;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (half > BigInt.zero && half.isValidInt) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: ActionChip(
                              label: Text('DP 50% (${rupiah(half)})'),
                              visualDensity: VisualDensity.compact,
                              backgroundColor: StoklyTheme.surfaceAlt,
                              side: const BorderSide(color: StoklyTheme.border),
                              labelStyle: const TextStyle(
                                color: StoklyTheme.forest,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                              onPressed: () {
                                final text = formatRupiahInput(half.toInt());
                                _paidAmount.value = TextEditingValue(
                                  text: text,
                                  selection: TextSelection.collapsed(
                                    offset: text.length,
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: StoklyTheme.warningBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: StoklyTheme.warningColor.withValues(
                                alpha: 0.25,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Sisa belum dibayar',
                                style: TextStyle(
                                  color: StoklyTheme.ink,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                rupiah(remaining),
                                style: const TextStyle(
                                  color: StoklyTheme.warningColor,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _customerName,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: StoklyTheme.fieldDecoration(
                  label: 'Nama pembeli (opsional)',
                  icon: Icons.person_outline,
                ),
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
                        _isSyncedEdit
                            ? 'Perubahan jumlah otomatis menyesuaikan stok barang.'
                            : 'Perubahan nominal dan catatan tidak mengubah jumlah stok barang.',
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

class _SalePaymentDialog extends StatefulWidget {
  const _SalePaymentDialog({required this.entry});

  final Map<String, Object?> entry;

  @override
  State<_SalePaymentDialog> createState() => _SalePaymentDialogState();
}

class _SalePaymentDialogState extends State<_SalePaymentDialog> {
  final _form = GlobalKey<FormState>();
  late final int _total = widget.entry['amount'] as int;
  late final int _paid = cashPaidAmount(widget.entry);
  late final int _remaining = _total - _paid;
  late final _payment = TextEditingController(
    text: formatRupiahInput(_remaining),
  );

  @override
  void initState() {
    super.initState();
    _payment.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _payment.removeListener(_refresh);
    _payment.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, parseRupiahInput(_payment.text)!);
  }

  @override
  Widget build(BuildContext context) {
    final customer = (widget.entry['customer_name'] as String? ?? '').trim();
    final note = (widget.entry['note'] as String).trim();
    final entered = parseRupiahInput(_payment.text) ?? 0;
    final afterRemaining = (_remaining - entered).clamp(0, _remaining);

    return AlertDialog(
      constraints: StoklyTheme.formDialogConstraints,
      insetPadding: StoklyTheme.formDialogInset,
      contentPadding: StoklyTheme.formDialogContent,
      scrollable: true,
      title: const Row(
        children: [
          StoklyIconBadge(
            icon: Icons.payments_outlined,
            color: StoklyTheme.incomeColor,
            background: StoklyTheme.incomeBg,
            size: 38,
            iconSize: 19,
            radius: 11,
          ),
          SizedBox(width: 12),
          Expanded(child: Text('Catat pembayaran')),
        ],
      ),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: StoklyTheme.surfaceAlt,
                borderRadius: BorderRadius.circular(StoklyTheme.radiusSm),
                border: Border.all(color: StoklyTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (customer.isNotEmpty) ...[
                    Text(
                      customer,
                      style: const TextStyle(
                        color: StoklyTheme.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    note.isEmpty ? 'Penjualan' : note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: StoklyTheme.muted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total tagihan',
                        style: TextStyle(
                          color: StoklyTheme.muted,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        rupiah(BigInt.from(_total)),
                        style: const TextStyle(
                          color: StoklyTheme.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Sudah dibayar',
                        style: TextStyle(
                          color: StoklyTheme.muted,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        rupiah(BigInt.from(_paid)),
                        style: const TextStyle(
                          color: StoklyTheme.incomeColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Sisa tagihan',
                        style: TextStyle(
                          color: StoklyTheme.ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        rupiah(BigInt.from(_remaining)),
                        style: const TextStyle(
                          color: StoklyTheme.warningColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _payment,
              inputFormatters: const [RupiahInputFormatter()],
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: StoklyTheme.fieldDecoration(
                label: 'Nominal pembayaran (Rp)',
                prefixText: 'Rp ',
              ),
              validator: (value) {
                final parsed = parseRupiahInput(value);
                if (parsed == null || parsed <= 0) {
                  return 'Masukkan nominal pembayaran lebih dari 0.';
                }
                if (parsed > _remaining) {
                  return 'Maksimal ${rupiah(BigInt.from(_remaining))}.';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (_remaining >= 2)
                  ActionChip(
                    label: Text('50% (${rupiah(BigInt.from(_remaining ~/ 2))})'),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: StoklyTheme.surfaceAlt,
                    side: const BorderSide(color: StoklyTheme.border),
                    labelStyle: const TextStyle(
                      color: StoklyTheme.forest,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                    onPressed: () {
                      final text = formatRupiahInput(_remaining ~/ 2);
                      _payment.value = TextEditingValue(
                        text: text,
                        selection: TextSelection.collapsed(offset: text.length),
                      );
                    },
                  ),
                ActionChip(
                  label: const Text('Lunas semua'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: StoklyTheme.incomeBg,
                  side: BorderSide(
                    color: StoklyTheme.incomeColor.withValues(alpha: 0.25),
                  ),
                  labelStyle: const TextStyle(
                    color: StoklyTheme.incomeColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                  onPressed: () {
                    final text = formatRupiahInput(_remaining);
                    _payment.value = TextEditingValue(
                      text: text,
                      selection: TextSelection.collapsed(offset: text.length),
                    );
                  },
                ),
              ],
            ),
            if (entered > 0 && entered <= _remaining) ...[
              const SizedBox(height: 10),
              Text(
                afterRemaining == 0
                    ? 'Status penjualan akan menjadi Lunas.'
                    : 'Sisa setelah bayar: ${rupiah(BigInt.from(afterRemaining))}',
                style: TextStyle(
                  color: afterRemaining == 0
                      ? StoklyTheme.incomeColor
                      : StoklyTheme.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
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
