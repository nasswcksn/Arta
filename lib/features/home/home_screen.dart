import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/theme.dart';
import '../../core/utils/utils.dart';
import '../../data/models/category.dart';
import '../../data/models/quick_preset.dart';
import '../../data/models/transaction_item.dart';
import '../../data/models/wallet.dart';
import '../../providers/providers.dart';
import '../shared/display/app_icons.dart';
import '../shared/display/transaction_display.dart';
import '../shared/widgets/arta_layout.dart';
import '../shared/widgets/feedback.dart';
import '../shared/widgets/filter_pill.dart';
import '../shared/widgets/private_amount.dart';
import '../shared/widgets/sheet_chrome.dart';
import '../shared/widgets/transaction_actions_sheet.dart';
import '../shared/widgets/transaction_row.dart';
import '../transactions/transaction_form_sheet.dart';
import 'manage_quick_log_sheet.dart';

/// Home tab: gradient header with balance + Quick Log 3 Detik, followed by an
/// overlapping off-white sheet with the latest ledger entries.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const int _latestLimit = 12;

  HomeTxFilter _filter = HomeTxFilter.all;

  Future<void> _openManageQuickLog() {
    return showManageQuickLogSheet(context);
  }

  Future<void> _toggleAmountsHidden() async {
    final hidden = ref.read(amountsHiddenProvider).value ?? false;
    try {
      await ref.read(amountsHiddenProvider.notifier).setHidden(!hidden);
    } catch (error) {
      if (!mounted) return;
      showArtaMessage(context, friendlyErrorMessage(error));
    }
  }

  Future<void> _logPreset(QuickPreset preset) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final tx = await ref
          .read(transactionsProvider.notifier)
          .logQuickPreset(preset);
      if (!mounted) return;
      final hidden = ref.read(amountsHiddenProvider).value ?? false;
      final amountLabel = hidden ? maskedRupiah : formatRupiah(preset.amount);
      showArtaSnackBar(
        context,
        duration: const Duration(seconds: 4),
        content: Row(
          children: [
            Expanded(
              child: Text(
                '${preset.name} dicatat • $amountLabel',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.pureWhite,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SnackActionButton(
              label: 'Edit',
              onTap: () {
                messenger.hideCurrentSnackBar();
                showTransactionFormSheet(context, editing: tx);
              },
            ),
            SnackActionButton(
              label: 'Undo',
              onTap: () async {
                messenger.hideCurrentSnackBar();
                final id = tx.id;
                if (id == null) return;
                try {
                  await ref
                      .read(transactionsProvider.notifier)
                      .deleteTransaction(id);
                  if (!mounted) return;
                  showArtaMessage(context, '${preset.name} dibatalkan.');
                } catch (error) {
                  if (!mounted) return;
                  showArtaMessage(context, friendlyErrorMessage(error));
                }
              },
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showArtaMessage(context, friendlyErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final walletsAsync = ref.watch(walletsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final transactionsAsync = ref.watch(transactionsProvider);
    final presetsAsync = ref.watch(quickPresetsProvider);
    final totalAsync = ref.watch(totalBalanceProvider);
    final pendingAsync = ref.watch(pendingReimbursementsProvider);
    final amountsHidden = ref.watch(amountsHiddenProvider).value ?? false;

    final wallets = walletsAsync.value ?? const <Wallet>[];
    final categories = categoriesAsync.value ?? const <Category>[];
    final presets = presetsAsync.value ?? const <QuickPreset>[];
    final pending = pendingAsync.value ?? const <TransactionItem>[];

    final walletsById = indexWallets(wallets);
    final categoriesById = indexCategories(categories);
    final categoriesByIdOrNull = <int, Category>{
      for (final category in categories)
        if (category.id != null) category.id!: category,
    };

    final pendingCount = pending.length;
    final pendingTotal = pending.fold<int>(0, (sum, tx) => sum + tx.amount);

    final total = totalAsync.value;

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
                  _BrandRow(
                    hasPending: pendingCount > 0,
                    onNotificationTap: () =>
                        ref.read(navigationProvider.notifier).openReimburse(),
                  ),
                  const SizedBox(height: AppSpacing.cardPad),
                  Row(
                    children: [
                      Text(
                        'Total Saldo',
                        style: AppTypography.labelLarge.copyWith(
                          color: AppColors.softMint,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _EyeToggleButton(
                        hidden: amountsHidden,
                        onTap: _toggleAmountsHidden,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: total == null
                        ? Text(
                            amountsHidden ? maskedRupiah : 'Rp…',
                            style: AppTypography.moneyDisplay.copyWith(
                              color: AppColors.pureWhite,
                            ),
                          )
                        : ArtaAnimatedAmount(
                            value: total,
                            hidden: amountsHidden,
                            hiddenText: maskedRupiah,
                            style: AppTypography.moneyDisplay.copyWith(
                              color: AppColors.pureWhite,
                            ),
                          ),
                  ),
                  const SizedBox(height: AppSpacing.cardPad),
                  Text(
                    'PINTASAN PENGELUARAN',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.softMint,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _QuickLogRow(
                    presets: presets.take(3).toList(growable: false),
                    categories: categoriesByIdOrNull,
                    onPresetTap: _logPreset,
                    onPresetLongPress: (_) => _openManageQuickLog(),
                    onManageTap: _openManageQuickLog,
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
                  if (pendingCount > 0) ...[
                    _PendingReimburseBanner(
                      count: pendingCount,
                      total: pendingTotal,
                      onTap: () =>
                          ref.read(navigationProvider.notifier).openReimburse(),
                    ),
                    const SizedBox(height: AppSpacing.sectionGap),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Transaksi Terakhir',
                          style: AppTypography.headlineSmall,
                        ),
                      ),
                      _TextLink(
                        label: 'Lihat semua',
                        onTap: () => ref
                            .read(navigationProvider.notifier)
                            .selectTab(MainTab.history),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(
                      children: [
                        for (
                          var i = 0;
                          i < HomeTxFilter.values.length;
                          i++
                        ) ...[
                          if (i > 0) const SizedBox(width: AppSpacing.sm),
                          FilterPill(
                            label: HomeTxFilter.values[i].label,
                            selected: _filter == HomeTxFilter.values[i],
                            dotColor: HomeTxFilter.values[i].dotColor,
                            onTap: () => setState(
                              () => _filter = HomeTxFilter.values[i],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _buildFeed(
                    transactionsAsync: transactionsAsync,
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

  Widget _buildFeed({
    required AsyncValue<List<TransactionItem>> transactionsAsync,
    required Map<int, Wallet> wallets,
    required Map<int, Category> categories,
  }) {
    final items = transactionsAsync.value;
    if (items == null) {
      if (transactionsAsync.hasError) {
        return _FeedError(
          message: friendlyErrorMessage(transactionsAsync.error!),
          onRetry: () => ref.invalidate(transactionsProvider),
        );
      }
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final filtered = items
        .where(isFeedTransaction)
        .where((tx) => matchesHomeFilter(tx, _filter))
        .take(_latestLimit)
        .toList(growable: false);

    if (filtered.isEmpty) {
      final message = switch (_filter) {
        HomeTxFilter.all =>
          'Mulai catat pengeluaran pertamamu lewat tombol + di bawah.',
        HomeTxFilter.masuk => 'Belum ada pemasukan yang tercatat.',
        HomeTxFilter.keluar => 'Belum ada pengeluaran yang tercatat.',
        HomeTxFilter.transfer => 'Belum ada transfer antar dompet.',
      };
      return EmptyStateCard(
        icon: Icons.receipt_long_rounded,
        title: 'Belum ada transaksi',
        message: message,
      );
    }

    final groups = <DateTime, List<TransactionItem>>{};
    for (final tx in filtered) {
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
          ArtaStaggerEntrance(
            key: ValueKey('home-feed-${_filter.name}-$g'),
            index: g,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  formatFeedDayLabel(days[g]),
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.mutedText,
                    letterSpacing: 0.8,
                  ),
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
                      for (var i = 0; i < groups[days[g]]!.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 1,
                            color: AppColors.outlineVariant,
                          ),
                        TransactionRow(
                          transaction: groups[days[g]]![i],
                          wallets: wallets,
                          categories: categories,
                          onTap: () => openTransactionActions(
                            context,
                            transaction: groups[days[g]]![i],
                            wallets: wallets,
                            categories: categories,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _BrandRow extends StatelessWidget {
  const _BrandRow({required this.hasPending, required this.onNotificationTap});

  final bool hasPending;
  final VoidCallback onNotificationTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SvgPicture.asset('assets/logo/arta_mark.svg', width: 24, height: 24),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'Arta',
          style: AppTypography.titleMedium.copyWith(
            color: AppColors.pureWhite,
            letterSpacing: -0.2,
          ),
        ),
        const Spacer(),
        Tooltip(
          message: 'Notifikasi reimburse',
          child: Material(
            color: Colors.white.withValues(alpha: 0.15),
            shape: CircleBorder(
              side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onNotificationTap,
              child: SizedBox(
                width: 36,
                height: 36,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(
                      Icons.notifications_rounded,
                      size: 20,
                      color: AppColors.pureWhite,
                    ),
                    if (hasPending)
                      Positioned(
                        top: 6,
                        right: 7,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.reimburse,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.softMint,
            shape: BoxShape.circle,
          ),
          child: Text(
            'RK',
            style: AppTypography.labelLarge.copyWith(
              color: AppColors.deepHeading,
            ),
          ),
        ),
      ],
    );
  }
}

class _EyeToggleButton extends StatelessWidget {
  const _EyeToggleButton({required this.hidden, required this.onTap});

  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: hidden ? 'Tampilkan saldo' : 'Sembunyikan saldo',
      child: Material(
        color: Colors.white.withValues(alpha: 0.15),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 24,
            height: 24,
            child: Icon(
              hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded,
              size: 15,
              color: AppColors.pureWhite,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickLogRow extends StatelessWidget {
  const _QuickLogRow({
    required this.presets,
    required this.categories,
    required this.onPresetTap,
    required this.onPresetLongPress,
    required this.onManageTap,
  });

  final List<QuickPreset> presets;
  final Map<int, Category> categories;
  final ValueChanged<QuickPreset> onPresetTap;
  final ValueChanged<QuickPreset> onPresetLongPress;
  final VoidCallback onManageTap;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[
      for (final preset in presets)
        _QuickPresetButton(
          preset: preset,
          category: preset.categoryId == null
              ? null
              : categories[preset.categoryId],
          onTap: () => onPresetTap(preset),
          onLongPress: () => onPresetLongPress(preset),
        ),
      _QuickLogManageButton(onTap: onManageTap),
      for (var i = presets.length + 1; i < 4; i++) const SizedBox.shrink(),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length && i < 4; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.md),
          Expanded(child: items[i]),
        ],
      ],
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.semanticsLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final tile = Material(
      color: AppColors.pureWhite,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 56,
          height: 56,
          child: Icon(icon, size: 24, color: AppColors.deepHeading),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      child: ArtaPressable(
        pressedScale: 0.93,
        haptic: ArtaHaptic.lightImpact,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x2E0D3B2E),
                      blurRadius: 20,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: tile,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelSmall.copyWith(
                  color: AppColors.softMint,
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickPresetButton extends StatelessWidget {
  const _QuickPresetButton({
    required this.preset,
    required this.category,
    required this.onTap,
    required this.onLongPress,
  });

  final QuickPreset preset;
  final Category? category;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return _QuickTile(
      icon: presetIcon(preset, category),
      label: preset.name,
      onTap: onTap,
      onLongPress: onLongPress,
      semanticsLabel: 'Quick log ${preset.name}',
    );
  }
}

class _QuickLogManageButton extends StatelessWidget {
  const _QuickLogManageButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _QuickTile(
      icon: Icons.tune_rounded,
      label: 'Kelola',
      onTap: onTap,
      semanticsLabel: 'Kelola Quick Log',
    );
  }
}

class _PendingReimburseBanner extends StatelessWidget {
  const _PendingReimburseBanner({
    required this.count,
    required this.total,
    required this.onTap,
  });

  final int count;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.reimburseTint,
      shape: const StadiumBorder(
        side: BorderSide(color: AppColors.reimburseBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.cardPad,
            vertical: AppSpacing.md,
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
                  total,
                  prefix: '$count Reimburse Pending • ',
                  style: AppTypography.titleMedium.copyWith(
                    color: AppColors.reimburseText,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.reimburseText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextLink extends StatelessWidget {
  const _TextLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: AppRadii.smRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Text(
            label,
            style: AppTypography.labelLarge.copyWith(color: AppColors.primary),
          ),
        ),
      ),
    );
  }
}

class _FeedError extends StatelessWidget {
  const _FeedError({required this.message, required this.onRetry});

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
