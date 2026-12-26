import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme.dart';
import '../../core/utils/utils.dart';
import '../../data/models/analytics_snapshot.dart';
import '../../data/models/transaction_item.dart';
import '../../providers/providers.dart';
import '../shared/display/app_icons.dart';
import '../shared/widgets/arta_layout.dart';
import '../shared/widgets/private_amount.dart';
import '../shared/widgets/sheet_chrome.dart';

/// Reporting period shown on the Analytics screen.
enum AnalyticsPeriod {
  weekly('Mingguan'),
  monthly('Bulanan'),
  yearly('Tahunan');

  const AnalyticsPeriod(this.label);

  final String label;
}

/// Palette used by the expense donut and its legend dots.
const List<Color> _expenseChartColors = [
  Color(0xFF0B6E4A),
  Color(0xFF148F64),
  Color(0xFFF59E0B),
  Color(0xFFF43F5E),
  Color(0xFF0EA5E9),
  Color(0xFF8B5CF6),
  Color(0xFF14B8A6),
  Color(0xFF64748B),
  Color(0xFFF97316),
  Color(0xFF84CC16),
];

/// Analytics tab: pure expense donut (transfers & reimbursements excluded,
/// admin fees included), cash-flow trend, and Micro-Spending Radar.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  AnalyticsPeriod _period = AnalyticsPeriod.monthly;
  DateTime _anchor = DateTime.now();
  bool _trendMonthly = false;

  DateRange get _range => switch (_period) {
    AnalyticsPeriod.weekly => weekRange(_anchor),
    AnalyticsPeriod.monthly => monthRange(_anchor),
    AnalyticsPeriod.yearly => yearRange(_anchor),
  };

  void _selectPeriod(AnalyticsPeriod period) {
    if (_period == period) return;
    setState(() {
      _period = period;
      _anchor = DateTime.now();
    });
  }

  void _shift(int delta) {
    setState(() {
      switch (_period) {
        case AnalyticsPeriod.weekly:
          _anchor = _anchor.add(Duration(days: 7 * delta));
        case AnalyticsPeriod.monthly:
          _anchor = DateTime(_anchor.year, _anchor.month + delta, 1);
        case AnalyticsPeriod.yearly:
          _anchor = DateTime(_anchor.year + delta, _anchor.month, 1);
      }
    });
  }

  String _periodLabel() {
    final range = _range;
    switch (_period) {
      case AnalyticsPeriod.yearly:
        return '${range.start.year}';
      case AnalyticsPeriod.monthly:
        return formatMonthYear(range.start);
      case AnalyticsPeriod.weekly:
        final start = range.start;
        final end = range.endInclusive;
        if (start.year == end.year && start.month == end.month) {
          return '${start.day}–${end.day} ${formatShortMonth(start)} ${start.year}';
        }
        if (start.year == end.year) {
          return '${start.day} ${formatShortMonth(start)} – '
              '${end.day} ${formatShortMonth(end)} ${start.year}';
        }
        return '${start.day} ${formatShortMonth(start)} ${start.year} – '
            '${end.day} ${formatShortMonth(end)} ${end.year}';
    }
  }

  List<({String label, DateRange range})> _trendBuckets() {
    final anchor = _anchor.toLocal();
    if (_trendMonthly) {
      final months = <({String label, DateRange range})>[];
      for (var i = 5; i >= 0; i--) {
        final month = DateTime(anchor.year, anchor.month - i, 1);
        months.add((label: formatShortMonth(month), range: monthRange(month)));
      }
      return months;
    }
    final first = DateTime(anchor.year, anchor.month, 1);
    final nextMonth = DateTime(anchor.year, anchor.month + 1, 1);
    final daysInMonth = nextMonth.difference(first).inDays;
    final buckets = <({String label, DateRange range})>[];
    var week = 1;
    for (var day = 1; day <= daysInMonth; day += 7, week++) {
      final lastDay = math.min(day + 6, daysInMonth);
      buckets.add((
        label: 'Mgg $week',
        range: DateRange(
          DateTime(anchor.year, anchor.month, day),
          DateTime(anchor.year, anchor.month, lastDay + 1),
        ),
      ));
    }
    return buckets;
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final analyticsAsync = ref.watch(analyticsForRangeProvider(range));
    final transactionsAsync = ref.watch(transactionsProvider);
    final snapshot = analyticsAsync.value;

    final totalIncome = snapshot?.totalIncome ?? 0;
    final totalExpense = snapshot?.totalExpense ?? 0;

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
                          'Analitik',
                          style: AppTypography.headlineLargeMobile.copyWith(
                            color: AppColors.pureWhite,
                          ),
                        ),
                      ),
                      PeriodSelectorPill(
                        label: _periodLabel(),
                        previousTooltip: 'Periode sebelumnya',
                        nextTooltip: 'Periode berikutnya',
                        onPrevious: () => _shift(-1),
                        onNext: () => _shift(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _PeriodToggle(selected: _period, onChanged: _selectPeriod),
                  const SizedBox(height: AppSpacing.sm),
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
              child: _buildBody(
                analyticsAsync: analyticsAsync,
                snapshot: snapshot,
                transactions: transactionsAsync.value ?? const [],
                range: range,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required AsyncValue<AnalyticsSnapshot> analyticsAsync,
    required AnalyticsSnapshot? snapshot,
    required List<TransactionItem> transactions,
    required DateRange range,
  }) {
    if (snapshot == null) {
      if (analyticsAsync.hasError) {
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
                friendlyErrorMessage(analyticsAsync.error!),
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.expenseText,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton(
                onPressed: () =>
                    ref.invalidate(analyticsForRangeProvider(range)),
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

    final buckets = _trendBuckets();
    final trendData = <_TrendBucket>[];
    var trendIncome = 0;
    var trendExpense = 0;
    for (final bucket in buckets) {
      var income = 0;
      var expense = 0;
      for (final tx in transactions) {
        if (!bucket.range.contains(tx.createdAt)) continue;
        income += pureIncomeOf(tx);
        expense += pureExpenseOf(tx);
      }
      trendIncome += income;
      trendExpense += expense;
      trendData.add(
        _TrendBucket(label: bucket.label, income: income, expense: expense),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DonutCard(snapshot: snapshot),
        const SizedBox(height: AppSpacing.sectionGap),
        _CashFlowTrendCard(
          buckets: trendData,
          monthly: _trendMonthly,
          totalIncome: trendIncome,
          totalExpense: trendExpense,
          onMonthlyChanged: (value) => setState(() => _trendMonthly = value),
        ),
        const SizedBox(height: AppSpacing.sectionGap),
        _MicroSpendingCard(habits: snapshot.microSpending),
      ],
    );
  }
}

class _PeriodToggle extends StatelessWidget {
  const _PeriodToggle({required this.selected, required this.onChanged});

  final AnalyticsPeriod selected;
  final ValueChanged<AnalyticsPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.primaryGradientEnd.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          for (final period in AnalyticsPeriod.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: period == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(period),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: period == selected
                          ? AppColors.pureWhite
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      period.label,
                      textAlign: TextAlign.center,
                      style: AppTypography.labelLarge.copyWith(
                        color: period == selected
                            ? AppColors.deepHeading
                            : Colors.white.withValues(alpha: 0.85),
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

class _DonutCard extends StatelessWidget {
  const _DonutCard({required this.snapshot});

  final AnalyticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final total = snapshot.totalExpense;
    final categories = snapshot.expenseByCategory
        .where((item) => item.total > 0)
        .toList(growable: false);

    final sections = <PieChartSectionData>[
      for (var i = 0; i < categories.length; i++)
        PieChartSectionData(
          value: categories[i].total.toDouble(),
          color: _expenseChartColors[i % _expenseChartColors.length],
          radius: 30,
          showTitle: false,
        ),
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Distribusi Pengeluaran',
                  style: AppTypography.headlineSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Tanpa transfer',
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.mutedText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: SizedBox(
              width: 184,
              height: 184,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (total > 0)
                    PieChart(
                      PieChartData(
                        sections: sections,
                        centerSpaceRadius: 62,
                        sectionsSpace: 2,
                        startDegreeOffset: -90,
                        pieTouchData: PieTouchData(enabled: false),
                      ),
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutCubic,
                    )
                  else
                    Container(
                      width: 184,
                      height: 184,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.softMint,
                          width: 22,
                        ),
                      ),
                    ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Total Keluar',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.mutedText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 108),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: PrivateRupiahText(
                            total,
                            style: AppTypography.tabular(
                              AppTypography.headlineSmall,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1, color: AppColors.outlineVariant),
          const SizedBox(height: AppSpacing.md),
          if (categories.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Belum ada pengeluaran pada periode ini.',
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall,
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < categories.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.sm),
                  _LegendRow(
                    color: _expenseChartColors[i % _expenseChartColors.length],
                    label:
                        '${categories[i].name} '
                        '(${((categories[i].total * 100) / total).round()}%)',
                    amount: formatRupiah(categories[i].total),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.amount,
  });

  final Color color;
  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            label,
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.deepHeading,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        PrivateAmountText(
          amount,
          style: AppTypography.tabular(AppTypography.titleMedium),
        ),
      ],
    );
  }
}

class _TrendBucket {
  const _TrendBucket({
    required this.label,
    required this.income,
    required this.expense,
  });

  final String label;
  final int income;
  final int expense;
}

class _CashFlowTrendCard extends StatelessWidget {
  const _CashFlowTrendCard({
    required this.buckets,
    required this.monthly,
    required this.totalIncome,
    required this.totalExpense,
    required this.onMonthlyChanged,
  });

  final List<_TrendBucket> buckets;
  final bool monthly;
  final int totalIncome;
  final int totalExpense;
  final ValueChanged<bool> onMonthlyChanged;

  @override
  Widget build(BuildContext context) {
    var maxValue = 0;
    for (final bucket in buckets) {
      maxValue = math.max(maxValue, math.max(bucket.income, bucket.expense));
    }
    final net = totalIncome - totalExpense;
    final surplusPositive = net >= 0;
    final surplusLabel = surplusPositive
        ? 'Surplus +${formatCompactRupiah(net)}'
        : 'Defisit -${formatCompactRupiah(net.abs())}';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tren Arus Kas',
                  style: AppTypography.headlineSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _TrendToggle(monthly: monthly, onChanged: onMonthlyChanged),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              const _LegendDot(color: AppColors.primaryAccent, label: 'Masuk'),
              const SizedBox(width: AppSpacing.md),
              const _LegendDot(color: AppColors.expense, label: 'Keluar'),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: surplusPositive
                      ? AppColors.softMint
                      : AppColors.expenseTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: PrivateAmountText(
                  surplusLabel,
                  hiddenText: surplusPositive
                      ? 'Surplus $maskedRupiah'
                      : 'Defisit $maskedRupiah',
                  style: AppTypography.labelSmall.copyWith(
                    color: surplusPositive
                        ? AppColors.incomeText
                        : AppColors.expenseText,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 148,
            child: buckets.isEmpty
                ? const SizedBox.shrink()
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final bucket in buckets)
                        Expanded(
                          child: _TrendColumn(
                            bucket: bucket,
                            maxValue: maxValue,
                            narrowBars: monthly,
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

class _TrendToggle extends StatelessWidget {
  const _TrendToggle({required this.monthly, required this.onChanged});

  final bool monthly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.softMint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TrendTab(
            label: 'Mingguan',
            selected: !monthly,
            onTap: () => onChanged(false),
          ),
          _TrendTab(
            label: 'Bulanan',
            selected: monthly,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _TrendTab extends StatelessWidget {
  const _TrendTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? AppColors.pureWhite : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x14082E20),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: AppTypography.labelSmall.copyWith(
              color: selected ? AppColors.deepHeading : AppColors.mutedText,
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: AppTypography.bodySmall),
      ],
    );
  }
}

class _TrendColumn extends StatelessWidget {
  const _TrendColumn({
    required this.bucket,
    required this.maxValue,
    required this.narrowBars,
  });

  final _TrendBucket bucket;
  final int maxValue;
  final bool narrowBars;

  double _fraction(int value) {
    if (maxValue <= 0 || value <= 0) return 0;
    return value / maxValue;
  }

  @override
  Widget build(BuildContext context) {
    final height = math.max(bucket.income, bucket.expense);
    final barWidth = narrowBars ? 7.0 : 9.0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: PrivateAmountText(
            formatCompactRupiah(height),
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.mutedText,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 96,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _Bar(
                width: barWidth,
                fraction: _fraction(bucket.income),
                color: AppColors.primaryAccent,
              ),
              SizedBox(width: narrowBars ? 2 : 3),
              _Bar(
                width: barWidth,
                fraction: _fraction(bucket.expense),
                color: AppColors.expense,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            bucket.label,
            style: AppTypography.bodySmall.copyWith(
              fontSize: 11,
              color: AppColors.mutedText,
            ),
          ),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.width,
    required this.fraction,
    required this.color,
  });

  final double width;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final height = fraction <= 0 ? 2.0 : (fraction * 96).clamp(3.0, 96.0);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: fraction <= 0 ? AppColors.outlineVariant : color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      ),
    );
  }
}

class _MicroSpendingCard extends StatelessWidget {
  const _MicroSpendingCard({required this.habits});

  final List<MicroSpendingHabit> habits;

  @override
  Widget build(BuildContext context) {
    final visible = habits.take(4).toList(growable: false);
    var maxTotal = 0;
    for (final habit in visible) {
      maxTotal = math.max(maxTotal, habit.total);
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Micro-Spending Radar',
                  style: AppTypography.headlineSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Kebiasaan rutin',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Belum ada kebiasaan pengeluaran rutin pada periode ini. '
                'Catat pengeluaran berulang untuk melihat polanya di sini.',
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall,
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < visible.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.md),
                  _HabitRow(habit: visible[i], maxTotal: maxTotal),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.habit, required this.maxTotal});

  final MicroSpendingHabit habit;
  final int maxTotal;

  @override
  Widget build(BuildContext context) {
    final fraction = maxTotal <= 0
        ? 0.0
        : (habit.total / maxTotal).clamp(0.0, 1.0).toDouble();
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: AppColors.softMint,
            borderRadius: AppRadii.iconBoxRadius,
          ),
          child: Icon(
            appIcon(habit.iconKey, fallback: Icons.receipt_long_rounded),
            size: 20,
            color: AppColors.deepHeading,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      habit.label,
                      style: AppTypography.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  PrivateRupiahText(
                    habit.total,
                    style: AppTypography.moneySmall,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: fraction,
                  minHeight: 8,
                  backgroundColor: AppColors.softMint,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primaryAccent,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              PrivateAmountText(
                '${habit.count}x transaksi • rata-rata '
                '${formatRupiah(habit.average)}',
                hiddenText:
                    '${habit.count}x transaksi • rata-rata $maskedRupiah',
                style: AppTypography.tabular(AppTypography.bodySmall),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
