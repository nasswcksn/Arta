import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme.dart';
import '../../core/utils/utils.dart';
import '../../data/models/category.dart';
import '../../data/models/transaction_item.dart';
import '../../data/models/wallet.dart';
import '../../providers/providers.dart';
import '../shared/display/transaction_display.dart';
import '../shared/widgets/arta_layout.dart';
import '../shared/widgets/filter_pill.dart';
import '../shared/widgets/private_amount.dart';
import '../shared/widgets/sheet_chrome.dart';
import '../shared/widgets/transaction_actions_sheet.dart';
import '../shared/widgets/transaction_row.dart';

/// History tab: month selector, pure income/expense summary, and a searchable
/// date-grouped ledger filtered by wallet or reimbursement.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();

  DateTime _month = _currentMonth();
  String _query = '';
  int? _walletFilterId;
  bool _reimburseOnly = false;

  static DateTime _currentMonth() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  void _selectAll() {
    setState(() {
      _walletFilterId = null;
      _reimburseOnly = false;
    });
  }

  void _selectWallet(int? walletId) {
    setState(() {
      _walletFilterId = walletId;
      _reimburseOnly = false;
    });
  }

  void _selectReimburse() {
    setState(() {
      _walletFilterId = null;
      _reimburseOnly = true;
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  List<TransactionItem> _applyFilters(
    List<TransactionItem> monthTransactions, {
    required Map<int, Wallet> walletsById,
    required Map<int, Category> categoriesById,
  }) {
    final query = _query.trim().toLowerCase();
    return monthTransactions
        .where((tx) {
          if (!isFeedTransaction(tx)) return false;
          if (_reimburseOnly) {
            if (tx.type != TransactionType.reimburseOut) return false;
          } else if (_walletFilterId != null) {
            final id = _walletFilterId;
            final touchesWallet =
                tx.walletId == id ||
                (tx.type == TransactionType.transfer && tx.toWalletId == id);
            if (!touchesWallet) return false;
          }
          if (query.isEmpty) return true;
          final haystack = <String?>[
            transactionTitle(
              tx,
              wallets: walletsById,
              categories: categoriesById,
            ),
            tx.note,
            tx.counterparty,
            walletNameOf(tx, walletsById),
            destinationWalletName(tx, walletsById),
            categoriesById[tx.categoryId]?.name,
            formatRupiah(tx.amount.abs()),
          ].whereType<String>().join(' ').toLowerCase();
          return haystack.contains(query);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(transactionsProvider);
    final walletsAsync = ref.watch(walletsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);

    final wallets = walletsAsync.value ?? const <Wallet>[];
    final categories = categoriesAsync.value ?? const <Category>[];
    final walletsById = indexWallets(wallets);
    final categoriesById = indexCategories(categories);
    final allTransactions = transactionsAsync.value;

    final range = monthRange(_month);
    final monthTransactions = allTransactions == null
        ? const <TransactionItem>[]
        : allTransactions
              .where((tx) => range.contains(tx.createdAt))
              .toList(growable: false);
    final totalIncome = monthTransactions.fold<int>(
      0,
      (sum, tx) => sum + pureIncomeOf(tx),
    );
    final totalExpense = monthTransactions.fold<int>(
      0,
      (sum, tx) => sum + pureExpenseOf(tx),
    );

    return Scaffold(
      backgroundColor: AppColors.offWhiteSheet,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ArtaGradientHeader(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Riwayat',
                          style: AppTypography.headlineLargeMobile.copyWith(
                            color: AppColors.pureWhite,
                          ),
                        ),
                      ),
                      PeriodSelectorPill(
                        label: formatMonthYear(_month),
                        previousTooltip: 'Bulan sebelumnya',
                        nextTooltip: 'Bulan berikutnya',
                        onPrevious: () => _shiftMonth(-1),
                        onNext: () => _shiftMonth(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  GradientSummaryBar(
                    income: totalIncome,
                    expense: totalExpense,
                  ),
                ],
              ),
            ),
            OverlappingSheet(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.pageX,
                AppSpacing.cardPad,
                AppSpacing.pageX,
                artaBottomClearance(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SearchBar(
                    controller: _searchController,
                    hasQuery: _query.isNotEmpty,
                    onChanged: (value) => setState(() => _query = value),
                    onClear: _clearSearch,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(
                      children: [
                        FilterPill(
                          label: 'Semua',
                          variant: FilterPillVariant.history,
                          selected: _walletFilterId == null && !_reimburseOnly,
                          onTap: _selectAll,
                        ),
                        for (final wallet in wallets) ...[
                          const SizedBox(width: AppSpacing.sm),
                          FilterPill(
                            label: wallet.name,
                            variant: FilterPillVariant.history,
                            dotColor: AppColors.fromHex(wallet.colorHex),
                            selected:
                                !_reimburseOnly && _walletFilterId == wallet.id,
                            onTap: () => _selectWallet(wallet.id),
                          ),
                        ],
                        const SizedBox(width: AppSpacing.sm),
                        FilterPill(
                          label: 'Reimburse',
                          variant: FilterPillVariant.history,
                          dotColor: AppColors.reimburse,
                          selected: _reimburseOnly,
                          onTap: _selectReimburse,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.cardPad),
                  _buildBody(
                    transactionsAsync: transactionsAsync,
                    monthTransactions: monthTransactions,
                    wallets: walletsById,
                    categories: categoriesById,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required AsyncValue<List<TransactionItem>> transactionsAsync,
    required List<TransactionItem> monthTransactions,
    required Map<int, Wallet> wallets,
    required Map<int, Category> categories,
  }) {
    if (transactionsAsync.value == null) {
      if (transactionsAsync.hasError) {
        return AppCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 28,
                color: AppColors.expenseText,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                friendlyErrorMessage(transactionsAsync.error!),
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.expenseText,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton(
                onPressed: () => ref.invalidate(transactionsProvider),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        );
      }
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final visible = _applyFilters(
      monthTransactions,
      walletsById: wallets,
      categoriesById: categories,
    );

    if (visible.isEmpty) {
      final hasExtraFilter =
          _query.trim().isNotEmpty || _walletFilterId != null || _reimburseOnly;
      return EmptyStateCard(
        icon: Icons.receipt_long_rounded,
        title: 'Tidak ada transaksi',
        message: hasExtraFilter
            ? 'Tidak ada transaksi yang cocok di ${formatMonthYear(_month)}. Coba ubah filter, pencarian, atau bulan.'
            : 'Belum ada transaksi di ${formatMonthYear(_month)}. Catat transaksi baru lewat tombol + di bawah.',
      );
    }

    final groups = <DateTime, List<TransactionItem>>{};
    for (final tx in visible) {
      final local = tx.createdAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      groups.putIfAbsent(day, () => <TransactionItem>[]).add(tx);
    }
    final days = groups.keys.toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var g = 0; g < days.length; g++) ...[
          if (g > 0) const SizedBox(height: AppSpacing.md),
          _DayGroup(
            day: days[g],
            transactions: groups[days[g]]!,
            wallets: wallets,
            categories: categories,
          ),
        ],
      ],
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.hasQuery,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool hasQuery;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: BorderRadius.circular(999),
        boxShadow: AppShadows.ambient,
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: AppTypography.bodyMedium,
        textInputAction: TextInputAction.search,
        cursorColor: AppColors.primary,
        decoration: InputDecoration(
          hintText: 'Cari transaksi atau dompet...',
          hintStyle: AppTypography.bodyMedium.copyWith(
            color: AppColors.mutedText,
          ),
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 14, right: 8),
            child: Icon(
              Icons.search_rounded,
              size: 20,
              color: AppColors.mutedText,
            ),
          ),
          prefixIconConstraints: const BoxConstraints(minHeight: 20),
          suffixIcon: hasQuery
              ? IconButton(
                  tooltip: 'Hapus pencarian',
                  onPressed: onClear,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppColors.mutedText,
                  ),
                )
              : null,
          filled: true,
          fillColor: AppColors.pureWhite,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.cardPad,
            vertical: 13,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
        ),
      ),
    );
  }
}

class _DayGroup extends StatelessWidget {
  const _DayGroup({
    required this.day,
    required this.transactions,
    required this.wallets,
    required this.categories,
  });

  final DateTime day;
  final List<TransactionItem> transactions;
  final Map<int, Wallet> wallets;
  final Map<int, Category> categories;

  int get _net {
    var net = 0;
    for (final tx in transactions) {
      net += pureIncomeOf(tx) - pureExpenseOf(tx);
    }
    return net;
  }

  @override
  Widget build(BuildContext context) {
    final net = _net;
    final netColor = net > 0
        ? AppColors.incomeText
        : net < 0
        ? AppColors.expenseText
        : AppColors.mutedText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                formatDayHeading(day),
                style: AppTypography.labelSmall.copyWith(
                  color: AppColors.mutedText,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            PrivateRupiahText(
              net,
              withSign: true,
              style: AppTypography.tabular(
                AppTypography.labelLarge.copyWith(color: netColor),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            color: AppColors.pureWhite,
            borderRadius: AppRadii.cardRadius,
            boxShadow: AppShadows.ambient,
          ),
          child: Column(
            children: [
              for (var i = 0; i < transactions.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, color: AppColors.outlineVariant),
                TransactionRow(
                  transaction: transactions[i],
                  wallets: wallets,
                  categories: categories,
                  variant: TransactionRowVariant.history,
                  onTap: () => openTransactionActions(
                    context,
                    transaction: transactions[i],
                    wallets: wallets,
                    categories: categories,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
