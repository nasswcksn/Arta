import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/theme.dart';
import '../../core/utils/csv_exporter.dart';
import '../../core/utils/utils.dart';
import '../../data/models/category.dart';
import '../../data/models/transaction_item.dart';
import '../../data/models/wallet.dart';
import '../../data/services/migration_import_service.dart';
import '../../providers/providers.dart';
import '../migration/migration_screen.dart';
import '../shared/display/app_icons.dart';
import '../shared/display/transaction_display.dart';
import '../shared/display/wallet_visual.dart';
import '../shared/widgets/arta_layout.dart';
import '../shared/widgets/feedback.dart';
import '../shared/widgets/private_amount.dart';
import '../shared/widgets/sheet_chrome.dart';
import '../shared/widgets/wallet_picker_sheet.dart';
import 'add_wallet_sheet.dart';
import 'reconcile_wallet_sheet.dart';

/// Which reimbursement entries are listed in the Reimburse panel.
enum ReimburseFilter {
  pending('Pending'),
  lunas('Lunas');

  const ReimburseFilter(this.label);

  final String label;
}

/// Dompet tab: narrow emerald top band + tall curved sheet containing the
/// wallet carousel, all-wallet list, and the Reimburse panel.
class WalletsScreen extends ConsumerStatefulWidget {
  const WalletsScreen({super.key});

  @override
  ConsumerState<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends ConsumerState<WalletsScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.88);

  int _carouselIndex = 0;
  ReimburseFilter _reimburseFilter = ReimburseFilter.pending;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _reconcile(Wallet wallet) async {
    final outcome = await showReconcileWalletSheet(context, wallet: wallet);
    if (!mounted || outcome == null) return;
    if (outcome == ReconcileOutcome.adjusted) {
      showArtaMessage(context, 'Saldo ${wallet.name} berhasil disesuaikan.');
    } else {
      showArtaMessage(
        context,
        'Saldo ${wallet.name} sudah sesuai. Tidak ada penyesuaian dicatat.',
      );
    }
  }

  Future<void> _openAddWallet() async {
    final wallet = await showAddWalletSheet(context);
    if (!mounted || wallet == null) return;
    showArtaMessage(context, 'Dompet ${wallet.name} berhasil ditambahkan.');
  }

  Future<void> _openWalletMenu(
    List<Wallet> wallets,
    List<TransactionItem> transactions,
    List<Category> categories,
  ) async {
    if (wallets.isEmpty) return;
    final service = MigrationImportService(ref.read(appDatabaseProvider));
    String? latestBatchId;
    try {
      latestBatchId = await service.latestBatchId();
    } catch (_) {
      latestBatchId = null;
    }
    if (!mounted) return;
    final action = await showArtaBottomSheet<_WalletMenuAction>(
      context,
      builder: (sheetContext) =>
          _WalletMenuSheet(hasImportBatch: latestBatchId != null),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _WalletMenuAction.reconcile:
        final picked = await showWalletPickerSheet(
          context,
          wallets: wallets,
          title: 'Sesuaikan Saldo',
          subtitle: 'Pilih dompet untuk disesuaikan saldonya',
        );
        if (!mounted || picked == null) return;
        await _reconcile(picked);
      case _WalletMenuAction.migrate:
        await _openMigration();
      case _WalletMenuAction.exportCsv:
        await _exportCsv(transactions, wallets, categories);
      case _WalletMenuAction.undoImport:
        await _undoLastImport();
    }
  }

  Future<void> _openMigration() async {
    await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const MigrationScreen()));
    if (!mounted) return;
    ref.invalidate(transactionsProvider);
    ref.invalidate(walletsProvider);
    ref.invalidate(categoriesProvider);
  }

  Future<void> _undoLastImport() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Batalkan Impor Terakhir?',
      message:
          'Semua transaksi dari impor terakhir akan dihapus dan saldo dompet '
          'dikembalikan ke kondisi sebelumnya.',
      confirmLabel: 'Batalkan Impor',
    );
    if (!mounted || !confirmed) return;
    try {
      final service = MigrationImportService(ref.read(appDatabaseProvider));
      final undone = await service.undoImportBatch();
      await ref.read(transactionsProvider.notifier).reload();
      ref.invalidate(walletsProvider);
      ref.invalidate(categoriesProvider);
      if (!mounted) return;
      showArtaMessage(
        context,
        'Impor terakhir dibatalkan (${undone.removedCount} transaksi dihapus).',
      );
    } catch (error) {
      if (!mounted) return;
      showArtaMessage(context, friendlyErrorMessage(error));
    }
  }

  Future<void> _exportCsv(
    List<TransactionItem> transactions,
    List<Wallet> wallets,
    List<Category> categories,
  ) async {
    if (transactions.isEmpty) {
      showArtaMessage(context, 'Belum ada transaksi untuk diekspor.');
      return;
    }
    try {
      await shareTransactionsCsv(
        transactions: transactions,
        wallets: wallets,
        categories: categories,
      );
    } catch (error) {
      if (!mounted) return;
      showArtaMessage(
        context,
        'Gagal mengekspor CSV: ${friendlyErrorMessage(error)}',
      );
    }
  }

  Future<void> _settleReimburse(
    TransactionItem transaction,
    List<Wallet> wallets,
  ) async {
    final counterparty = _counterpartyOf(transaction);
    final target = await showWalletPickerSheet(
      context,
      wallets: wallets,
      title: 'Pilih Dompet Penerima',
      subtitle: 'Dompet yang menerima penggantian dari $counterparty',
    );
    if (!mounted || target == null) return;
    final targetId = target.id;
    final txId = transaction.id;
    if (targetId == null || txId == null) return;
    try {
      await ref
          .read(transactionsProvider.notifier)
          .settleReimburse(txId, targetId);
      if (!mounted) return;
      showArtaMessage(
        context,
        'Reimburse $counterparty ditandai lunas ke ${target.name}.',
      );
    } catch (error) {
      if (!mounted) return;
      showArtaMessage(context, friendlyErrorMessage(error));
    }
  }

  String _counterpartyOf(TransactionItem transaction) {
    final raw = transaction.counterparty?.trim();
    if (raw == null || raw.isEmpty) return 'Tanpa Nama';
    return raw;
  }

  String _noteOf(TransactionItem transaction) {
    final raw = transaction.note?.trim();
    if (raw == null || raw.isEmpty) return 'Tanpa catatan';
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final walletsAsync = ref.watch(walletsProvider);
    final transactionsAsync = ref.watch(transactionsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final panel = ref.watch(navigationProvider).walletPanel;

    final wallets = walletsAsync.value ?? const <Wallet>[];
    final transactions = transactionsAsync.value ?? const <TransactionItem>[];
    final categories = categoriesAsync.value ?? const <Category>[];
    final walletsById = indexWallets(wallets);
    final categoriesById = indexCategories(categories);

    final cashCount = wallets.where((wallet) => wallet.isCash).length;
    final ewalletCount = wallets.where((wallet) => wallet.isEwallet).length;
    final totalBalance = wallets.fold<int>(
      0,
      (sum, wallet) => sum + wallet.balance,
    );

    final pending = transactions
        .where((tx) => tx.isPendingReimburse)
        .toList(growable: false);
    final settled = transactions
        .where(
          (tx) =>
              tx.type == TransactionType.reimburseOut && tx.isSettledReimburse,
        )
        .toList(growable: false);
    final pendingTotal = pending.fold<int>(0, (sum, tx) => sum + tx.amount);

    final settledWalletById = <int, Wallet>{};
    for (final tx in transactions) {
      if (tx.type == TransactionType.reimburseIn &&
          tx.linkedTransactionId != null) {
        final wallet = walletsById[tx.walletId];
        if (wallet != null) settledWalletById[tx.linkedTransactionId!] = wallet;
      }
    }

    final activeCarouselIndex = wallets.isEmpty
        ? 0
        : _carouselIndex.clamp(0, wallets.length - 1);

    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: AppColors.offWhiteSheet,
      body: Column(
        children: [
          Container(
            height: topInset + 48,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
            ),
          ),
          Expanded(
            child: Transform.translate(
              offset: const Offset(0, -20),
              child: CurvedSheet(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    top: AppSpacing.cardPad,
                    bottom: artaBottomClearance(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _padded(
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Dompet Saya',
                                    style: AppTypography.headlineLargeMobile,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$cashCount tunai, $ewalletCount e-wallet',
                                    style: AppTypography.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            _RoundMenuButton(
                              key: const ValueKey('add-wallet-button'),
                              icon: Icons.add_rounded,
                              iconColor: AppColors.primary,
                              tooltip: 'Tambah dompet',
                              onTap: _openAddWallet,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _RoundMenuButton(
                              onTap: () => _openWalletMenu(
                                wallets,
                                transactions,
                                categories,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.cardPad),
                      _padded(
                        _PanelSwitcher(
                          walletCount: wallets.length,
                          pendingCount: pending.length,
                          selected: panel,
                          onChanged: (next) => ref
                              .read(navigationProvider.notifier)
                              .setWalletPanel(next),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sectionGap),
                      if (walletsAsync.value == null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: walletsAsync.hasError
                              ? _ErrorCard(
                                  message: friendlyErrorMessage(
                                    walletsAsync.error!,
                                  ),
                                  onRetry: () =>
                                      ref.invalidate(walletsProvider),
                                )
                              : const Center(
                                  child: CircularProgressIndicator(),
                                ),
                        )
                      else if (panel == WalletPanel.wallets)
                        ..._buildWalletsPanel(
                          wallets: wallets,
                          activeIndex: activeCarouselIndex,
                          totalBalance: totalBalance,
                        )
                      else
                        ..._buildReimbursePanel(
                          pending: pending,
                          settled: settled,
                          pendingTotal: pendingTotal,
                          transactionsLoaded: transactionsAsync.value != null,
                          transactionsError: transactionsAsync.error,
                          walletsById: walletsById,
                          categoriesById: categoriesById,
                          settledWalletById: settledWalletById,
                          wallets: wallets,
                          onSettle: (tx) => _settleReimburse(tx, wallets),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _padded(Widget child) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageX),
      child: child,
    );
  }

  List<Widget> _buildWalletsPanel({
    required List<Wallet> wallets,
    required int activeIndex,
    required int totalBalance,
  }) {
    if (wallets.isEmpty) {
      return [
        _padded(
          const EmptyStateCard(
            icon: Icons.account_balance_wallet_rounded,
            title: 'Belum ada dompet',
            message: 'Tambahkan dompet untuk mulai mencatat saldo.',
          ),
        ),
      ];
    }

    final activeWalletId = wallets[activeIndex].id;

    return [
      SizedBox(
        height: 204,
        child: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.pageX),
          child: PageView.builder(
            controller: _pageController,
            padEnds: false,
            itemCount: wallets.length,
            onPageChanged: (index) => setState(() => _carouselIndex = index),
            itemBuilder: (context, index) {
              final wallet = wallets[index];
              final active =
                  index == activeIndex || wallet.id == activeWalletId;
              return Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: ArtaPressable(
                  pressedScale: 0.96,
                  haptic: ArtaHaptic.selectionClick,
                  child: _WalletCarouselCard(
                    wallet: wallet,
                    active: active,
                    onReconcile: () => _reconcile(wallet),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _padded(
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < wallets.length; i++)
              Semantics(
                button: true,
                selected: i == activeIndex,
                label: wallets[i].name,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pageController.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      width: i == activeIndex ? 20 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == activeIndex
                            ? AppColors.primary
                            : AppColors.outlineVariant,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _padded(
        Row(
          children: [
            Expanded(
              child: Text(
                'Semua Penyimpanan',
                style: AppTypography.headlineSmall,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            PrivateRupiahText(
              totalBalance,
              prefix: 'Total ',
              style: AppTypography.tabular(AppTypography.bodySmall),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _padded(
        Column(
          children: [
            for (var i = 0; i < wallets.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.md),
              _WalletListCard(
                wallet: wallets[i],
                onTap: () => _reconcile(wallets[i]),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildReimbursePanel({
    required List<TransactionItem> pending,
    required List<TransactionItem> settled,
    required int pendingTotal,
    required bool transactionsLoaded,
    required Object? transactionsError,
    required Map<int, Wallet> walletsById,
    required Map<int, Category> categoriesById,
    required Map<int, Wallet> settledWalletById,
    required List<Wallet> wallets,
    required ValueChanged<TransactionItem> onSettle,
  }) {
    final items = _reimburseFilter == ReimburseFilter.pending
        ? pending
        : settled;

    return [
      _padded(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.cardPad),
              decoration: BoxDecoration(
                color: AppColors.reimburseTint,
                borderRadius: AppRadii.cardRadius,
                border: Border.all(color: AppColors.reimburseBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: AppColors.reimburse,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: PrivateRupiahText(
                      pendingTotal,
                      prefix: '${pending.length} Reimburse Pending • ',
                      style: AppTypography.tabular(
                        AppTypography.titleMedium.copyWith(
                          color: AppColors.reimburseText,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _ReimburseFilterToggle(
              selected: _reimburseFilter,
              onChanged: (next) => setState(() => _reimburseFilter = next),
            ),
            const SizedBox(height: AppSpacing.cardPad),
            if (!transactionsLoaded)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: transactionsError != null
                    ? _ErrorCard(
                        message: friendlyErrorMessage(transactionsError),
                        onRetry: () => ref.invalidate(transactionsProvider),
                      )
                    : const Center(child: CircularProgressIndicator()),
              )
            else if (items.isEmpty)
              EmptyStateCard(
                icon: Icons.receipt_long_rounded,
                title: _reimburseFilter == ReimburseFilter.pending
                    ? 'Tidak ada reimburse pending'
                    : 'Belum ada reimburse lunas',
                message: _reimburseFilter == ReimburseFilter.pending
                    ? 'Semua reimburse sudah lunas. Catat reimburse baru lewat tombol +.'
                    : 'Reimburse yang ditandai lunas akan muncul di sini.',
              )
            else
              Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.md),
                    _ReimburseCard(
                      transaction: items[i],
                      counterparty: _counterpartyOf(items[i]),
                      note: _noteOf(items[i]),
                      category: categoriesById[items[i].categoryId],
                      settledWallet: settledWalletById[items[i].id],
                      onSettle:
                          items[i].isPendingReimburse && wallets.isNotEmpty
                          ? () => onSettle(items[i])
                          : null,
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    ];
  }
}

enum _WalletMenuAction { reconcile, migrate, exportCsv, undoImport }

class _WalletMenuSheet extends StatelessWidget {
  const _WalletMenuSheet({required this.hasImportBatch});

  final bool hasImportBatch;

  @override
  Widget build(BuildContext context) {
    return AppSheetSurface(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageX,
        AppSpacing.md,
        AppSpacing.pageX,
        MediaQuery.paddingOf(context).bottom + AppSpacing.cardPad,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHandle(),
          const SizedBox(height: AppSpacing.cardPad),
          const Text('Menu Dompet', style: AppTypography.headlineSmall),
          const SizedBox(height: 2),
          Text(
            'Kelola saldo atau bagikan salinan catatanmu.',
            style: AppTypography.bodySmall,
          ),
          const SizedBox(height: AppSpacing.cardPad),
          Container(
            decoration: const BoxDecoration(
              color: AppColors.pureWhite,
              borderRadius: AppRadii.cardRadius,
              boxShadow: AppShadows.ambient,
            ),
            child: Column(
              children: [
                _WalletMenuTile(
                  icon: Icons.tune_rounded,
                  title: 'Sesuaikan Saldo',
                  subtitle: 'Samakan saldo tercatat dengan uang sebenarnya',
                  onTap: () =>
                      Navigator.of(context).pop(_WalletMenuAction.reconcile),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 60),
                  child: Divider(height: 1, thickness: 1),
                ),
                _WalletMenuTile(
                  key: const ValueKey('wallet-menu-migrate'),
                  icon: Icons.swap_horiz_rounded,
                  title: 'Migrasi / Impor Riwayat',
                  subtitle: 'Pindahkan catatan lama dari file atau AI',
                  onTap: () =>
                      Navigator.of(context).pop(_WalletMenuAction.migrate),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 60),
                  child: Divider(height: 1, thickness: 1),
                ),
                _WalletMenuTile(
                  icon: Icons.ios_share_rounded,
                  title: 'Ekspor CSV',
                  subtitle: 'Bagikan backup seluruh transaksi',
                  onTap: () =>
                      Navigator.of(context).pop(_WalletMenuAction.exportCsv),
                ),
                if (hasImportBatch) ...[
                  const Padding(
                    padding: EdgeInsets.only(left: 60),
                    child: Divider(height: 1, thickness: 1),
                  ),
                  _WalletMenuTile(
                    key: const ValueKey('wallet-menu-undo-import'),
                    icon: Icons.undo_rounded,
                    title: 'Batalkan Impor Terakhir',
                    subtitle:
                        'Hapus transaksi impor terakhir dan pulihkan saldo',
                    onTap: () =>
                        Navigator.of(context).pop(_WalletMenuAction.undoImport),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletMenuTile extends StatelessWidget {
  const _WalletMenuTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: AppRadii.cardRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: BorderRadius.circular(AppRadii.iconBox),
                ),
                child: Icon(icon, size: 20, color: AppColors.primary),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.titleMedium),
                    const SizedBox(height: 1),
                    Text(subtitle, style: AppTypography.bodySmall),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundMenuButton extends StatelessWidget {
  const _RoundMenuButton({
    super.key,
    required this.onTap,
    this.icon = Icons.more_vert_rounded,
    this.iconColor = AppColors.mutedText,
    this.tooltip = 'Menu dompet',
  });

  final VoidCallback onTap;
  final IconData icon;
  final Color iconColor;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x0F082E20),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: AppColors.pureWhite,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(icon, size: 20, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelSwitcher extends StatelessWidget {
  const _PanelSwitcher({
    required this.walletCount,
    required this.pendingCount,
    required this.selected,
    required this.onChanged,
  });

  final int walletCount;
  final int pendingCount;
  final WalletPanel selected;
  final ValueChanged<WalletPanel> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.softMint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          Expanded(
            child: _PanelTab(
              label: 'Dompet ($walletCount)',
              selected: selected == WalletPanel.wallets,
              onTap: () => onChanged(WalletPanel.wallets),
            ),
          ),
          Expanded(
            child: _PanelTab(
              label: 'Reimburse',
              badgeCount: pendingCount,
              selected: selected == WalletPanel.reimburse,
              onTap: () => onChanged(WalletPanel.reimburse),
            ),
          ),
        ],
      ),
    );
  }
}

class _PanelTab extends StatelessWidget {
  const _PanelTab({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.pureWhite : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x1A082E20),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.tabular(
                    AppTypography.labelLarge.copyWith(
                      color: selected
                          ? AppColors.deepHeading
                          : AppColors.mutedText,
                    ),
                  ),
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.reimburse,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: AppTypography.tabular(
                      AppTypography.labelSmall.copyWith(
                        color: AppColors.deepHeading,
                        height: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WalletCarouselCard extends StatelessWidget {
  const _WalletCarouselCard({
    required this.wallet,
    required this.active,
    required this.onReconcile,
  });

  final Wallet wallet;
  final bool active;
  final VoidCallback onReconcile;

  String get _groupLabel {
    switch (wallet.group) {
      case WalletGroup.cash:
        return 'DOMPET TUNAI';
      case WalletGroup.ewallet:
        return 'E-WALLET';
      case WalletGroup.bank:
        return 'REKENING BANK';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = walletPaletteForHex(wallet.colorHex);
    final foreground = palette.foreground;
    final muted = palette.mutedForeground;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadii.lgRadius,
        boxShadow: [
          BoxShadow(
            color: palette.base.withValues(alpha: active ? 0.36 : 0.18),
            blurRadius: active ? 28 : 18,
            offset: Offset(0, active ? 12 : 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadii.lgRadius,
        child: Container(
          decoration: BoxDecoration(gradient: palette.gradient),
          child: Stack(
            children: [
              if (active)
                Positioned(
                  right: -14,
                  bottom: -22,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: 0.08,
                      child: SvgPicture.asset(
                        'assets/logo/arta_mark.svg',
                        width: 156,
                        height: 156,
                        colorFilter: ColorFilter.mode(
                          foreground,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.cardPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: foreground.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: foreground.withValues(
                                alpha: active ? 0.45 : 0.16,
                              ),
                            ),
                          ),
                          child: Icon(
                            active ? Icons.check_rounded : walletIcon(wallet),
                            size: 16,
                            color: foreground,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: foreground.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _groupLabel,
                            style: AppTypography.labelSmall.copyWith(
                              color: foreground,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          wallet.name,
                          style: AppTypography.bodySmall.copyWith(color: muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: PrivateAnimatedAmount(
                            value: wallet.balance,
                            style: AppTypography.moneyDisplay.copyWith(
                              color: foreground,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Divider(
                          height: 1,
                          color: foreground.withValues(alpha: 0.2),
                        ),
                        const SizedBox(height: AppSpacing.sm + 2),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                formatLastUpdated(wallet.updatedAt),
                                style: AppTypography.bodySmall.copyWith(
                                  color: muted,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _ReconcilePillButton(
                              palette: palette,
                              onTap: onReconcile,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReconcilePillButton extends StatelessWidget {
  const _ReconcilePillButton({required this.palette, required this.onTap});

  final WalletPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = palette.foreground;
    return Material(
      color: foreground.withValues(alpha: 0.14),
      shape: StadiumBorder(
        side: BorderSide(color: foreground.withValues(alpha: 0.24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            'Sesuaikan Saldo',
            style: AppTypography.labelSmall.copyWith(color: foreground),
          ),
        ),
      ),
    );
  }
}

class _WalletListCard extends StatelessWidget {
  const _WalletListCard({required this.wallet, required this.onTap});

  final Wallet wallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = walletPaletteForHex(wallet.colorHex);
    final foreground = palette.foreground;
    return ArtaPressable(
      pressedScale: 0.96,
      haptic: ArtaHaptic.selectionClick,
      child: Material(
        color: AppColors.pureWhite,
        borderRadius: AppRadii.cardRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.cardPad),
            decoration: const BoxDecoration(
              borderRadius: AppRadii.cardRadius,
              boxShadow: AppShadows.ambient,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: palette.gradient,
                    borderRadius: AppRadii.iconBoxRadius,
                  ),
                  child: Icon(walletIcon(wallet), size: 20, color: foreground),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        wallet.name,
                        style: AppTypography.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      PrivateRupiahText(
                        wallet.balance,
                        style: AppTypography.tabular(AppTypography.bodySmall),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: palette.tint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Sesuaikan',
                        style: AppTypography.labelSmall.copyWith(
                          color: palette.accent,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: palette.accent,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReimburseFilterToggle extends StatelessWidget {
  const _ReimburseFilterToggle({
    required this.selected,
    required this.onChanged,
  });

  final ReimburseFilter selected;
  final ValueChanged<ReimburseFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.softMint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          for (final filter in ReimburseFilter.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: filter == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(filter),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: filter == selected
                          ? AppColors.pureWhite
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: filter == selected
                          ? const [
                              BoxShadow(
                                color: Color(0x14082E20),
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      filter.label,
                      textAlign: TextAlign.center,
                      style: AppTypography.labelLarge.copyWith(
                        color: filter == selected
                            ? AppColors.deepHeading
                            : AppColors.mutedText,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReimburseCard extends StatelessWidget {
  const _ReimburseCard({
    required this.transaction,
    required this.counterparty,
    required this.note,
    required this.category,
    required this.settledWallet,
    required this.onSettle,
  });

  final TransactionItem transaction;
  final String counterparty;
  final String note;
  final Category? category;
  final Wallet? settledWallet;
  final VoidCallback? onSettle;

  @override
  Widget build(BuildContext context) {
    final pending = transaction.isPendingReimburse;
    final date = formatShortDate(transaction.createdAt);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.cardPad),
      decoration: const BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: AppRadii.cardRadius,
        boxShadow: AppShadows.ambient,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.softMint,
              borderRadius: AppRadii.iconBoxRadius,
            ),
            child: Icon(
              pending
                  ? transactionIcon(transaction, category)
                  : Icons.check_circle_rounded,
              size: 20,
              color: pending ? AppColors.deepHeading : AppColors.incomeText,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  counterparty,
                  style: AppTypography.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '$note • $date',
                  style: AppTypography.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (!pending && settledWallet != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Lunas ke ${settledWallet!.name}',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.incomeText,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 4),
                PrivateRupiahText(
                  transaction.amount,
                  style: AppTypography.tabular(
                    AppTypography.titleMedium.copyWith(
                      color: AppColors.reimburseText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (pending)
            Material(
              color: onSettle == null
                  ? AppColors.outlineVariant
                  : AppColors.primary,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onSettle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: AppColors.pureWhite,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Tandai Lunas',
                        style: AppTypography.labelSmall.copyWith(
                          color: AppColors.pureWhite,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.incomeTint,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 14,
                    color: AppColors.incomeText,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Lunas',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.incomeText,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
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
            message,
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.expenseText,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}
