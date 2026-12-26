import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/utils/utils.dart';
import '../../../providers/providers.dart';
import 'private_amount.dart';

/// Shared layout metrics for the overlapping curved-sheet screens.
abstract final class ArtaLayout {
  /// How far the off-white sheet tucks into the gradient header (reference
  /// `-mt-6` = 24px).
  static const double sheetOverlap = 24;
}

/// Top gradient header (Deep Forest → Emerald) with safe-area aware padding.
///
/// The default bottom padding (44px) leaves room for [OverlappingSheet] to
/// tuck 24px underneath while keeping 20px of breathing room.
class ArtaGradientHeader extends StatelessWidget {
  const ArtaGradientHeader({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
      padding:
          padding ??
          EdgeInsets.fromLTRB(
            AppSpacing.pageX,
            topInset + AppSpacing.cardPad,
            AppSpacing.pageX,
            44,
          ),
      child: child,
    );
  }
}

/// Off-white sheet with 28px top-rounded corners.
class CurvedSheet extends StatelessWidget {
  const CurvedSheet({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.color = AppColors.offWhiteSheet,
    this.radius = AppRadii.sheet,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
      ),
      child: child,
    );
  }
}

/// Off-white sheet shifted upward so it overlaps the bottom of the header by
/// [ArtaLayout.sheetOverlap] pixels. The rounded corners let the gradient peek
/// through behind them, matching the reference screens.
class OverlappingSheet extends StatelessWidget {
  const OverlappingSheet({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: const Offset(0, -ArtaLayout.sheetOverlap),
      child: CurvedSheet(padding: padding, child: child),
    );
  }
}

/// Bottom padding that clears the floating glass navigation bar plus the
/// system gesture inset.
double artaBottomClearance(BuildContext context) {
  return MediaQuery.paddingOf(context).bottom + AppSpacing.navClearance;
}

/// Pill-shaped period selector used in gradient headers (`< Desember 2026 >`).
class PeriodSelectorPill extends StatelessWidget {
  const PeriodSelectorPill({
    super.key,
    required this.label,
    required this.onPrevious,
    required this.onNext,
    this.previousTooltip = 'Sebelumnya',
    this.nextTooltip = 'Berikutnya',
  });

  final String label;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final String previousTooltip;
  final String nextTooltip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.primaryGradientEnd.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PeriodChevron(
            icon: Icons.chevron_left_rounded,
            tooltip: previousTooltip,
            onTap: onPrevious,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              label,
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.pureWhite,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
          _PeriodChevron(
            icon: Icons.chevron_right_rounded,
            tooltip: nextTooltip,
            onTap: onNext,
          ),
        ],
      ),
    );
  }
}

class _PeriodChevron extends StatelessWidget {
  const _PeriodChevron({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 26,
            height: 26,
            child: Icon(icon, size: 17, color: AppColors.pureWhite),
          ),
        ),
      ),
    );
  }
}

/// Two-column translucent summary bar inside the gradient header.
class GradientSummaryBar extends ConsumerWidget {
  const GradientSummaryBar({
    super.key,
    required this.income,
    required this.expense,
    this.incomeLabel = 'Total Masuk',
    this.expenseLabel = 'Total Keluar Murni',
  });

  final int income;
  final int expense;
  final String incomeLabel;
  final String expenseLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider).value ?? false;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.primaryGradientEnd.withValues(alpha: 0.45),
        borderRadius: AppRadii.cardRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _SummaryMetric(
              label: incomeLabel,
              value: hidden ? maskedRupiah : formatRupiahSignedIncome(income),
            ),
          ),
          Container(
            width: 1,
            height: 40,
            margin: const EdgeInsets.only(
              left: AppSpacing.md,
              right: AppSpacing.md,
            ),
            color: Colors.white.withValues(alpha: 0.15),
          ),
          Expanded(
            child: _SummaryMetric(
              label: expenseLabel,
              value: hidden ? maskedRupiah : formatRupiahSignedExpense(expense),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTypography.labelSmall.copyWith(color: AppColors.softMint),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTypography.tabular(
              AppTypography.headlineSmall.copyWith(color: AppColors.pureWhite),
            ),
          ),
        ),
      ],
    );
  }
}

/// Formats pure income for summary bars: `+Rp1.850.000` (or `Rp0`).
String formatRupiahSignedIncome(int amount) =>
    formatRupiah(amount, withSign: true);

/// Formats pure expense for summary bars: `-Rp490.000` (or `Rp0`).
String formatRupiahSignedExpense(int amount) => formatRupiah(-amount);

/// Compact rupiah label for chart annotations (`650rb`, `1,5jt`).
String formatCompactRupiah(int amount) {
  if (amount <= 0) return '0';
  if (amount >= 1000000000) {
    return '${_decimal(amount / 1000000000)}m';
  }
  if (amount >= 1000000) {
    return '${_decimal(amount / 1000000)}jt';
  }
  if (amount >= 1000) {
    return '${_decimal(amount / 1000)}rb';
  }
  return amount.toString();
}

String _decimal(double value) {
  final rounded = (value * 10).round() / 10;
  final text = rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(0)
      : rounded.toStringAsFixed(1);
  return text.replaceAll('.', ',');
}
