import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/categories/app_categories.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../models/budget.dart';
import '../providers/budget_provider.dart';

// Pie-chart colour palette (cycles for >8 categories)
const _pieColors = [
  Color(0xFF4F46E5),
  Color(0xFF6BD8CB),
  Color(0xFFD0BCFF),
  Color(0xFFFFB4AB),
  Color(0xFF29A195),
  Color(0xFFC3C0FF),
  Color(0xFFE2DFFF),
  Color(0xFF918FA1),
];

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(analyticsMonthProvider);
    final allAsync = ref.watch(allExpensesProvider);
    final budgetsAsync = ref.watch(monthlyBudgetsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Insights'),
        centerTitle: true,
      ),
      body: allAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(e.toString(),
              style: AppTextStyles.bodySm(color: context.appColors.error)),
        ),
        data: (allExpenses) {
          final period = ref.watch(analyticsPeriodProvider);
          final endDate = DateTime(selectedMonth.year, selectedMonth.month + 1, 0, 23, 59, 59);
          final DateTime startDate;
          switch (period) {
            case AnalyticsPeriod.month1:
              startDate = DateTime(selectedMonth.year, selectedMonth.month, 1);
              break;
            case AnalyticsPeriod.month3:
              startDate = DateTime(selectedMonth.year, selectedMonth.month - 2, 1);
              break;
            case AnalyticsPeriod.month6:
              startDate = DateTime(selectedMonth.year, selectedMonth.month - 5, 1);
              break;
            case AnalyticsPeriod.year1:
              startDate = DateTime(selectedMonth.year, selectedMonth.month - 11, 1);
              break;
          }

          final periodExpenses = allExpenses
              .where((e) =>
                  e.date.isAfter(startDate.subtract(const Duration(days: 1))) &&
                  e.date.isBefore(endDate.add(const Duration(days: 1))))
              .toList();

          // Last 6 months data for line chart
          final sixMonths = _buildMonthlyTotals(allExpenses, 6);

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.md, AppSpacing.md, 100,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Month Selector ────────────────────────────────────────
                _MonthSelector(
                  selected: selectedMonth,
                  onPrev: () {
                    ref.read(analyticsMonthProvider.notifier).state =
                        DateTime(selectedMonth.year, selectedMonth.month - 1);
                  },
                  onNext: () {
                    final next =
                        DateTime(selectedMonth.year, selectedMonth.month + 1);
                    if (next.isBefore(DateTime.now())) {
                      ref.read(analyticsMonthProvider.notifier).state = next;
                    }
                  },
                  onMonthSelected: (newDate) {
                    ref.read(analyticsMonthProvider.notifier).state = newDate;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                Center(
                  child: SegmentedButton<AnalyticsPeriod>(
                    segments: const [
                      ButtonSegment(value: AnalyticsPeriod.month1, label: Text('1M')),
                      ButtonSegment(value: AnalyticsPeriod.month3, label: Text('3M')),
                      ButtonSegment(value: AnalyticsPeriod.month6, label: Text('6M')),
                      ButtonSegment(value: AnalyticsPeriod.year1, label: Text('1Y')),
                    ],
                    selected: {period},
                    onSelectionChanged: (set) {
                      ref.read(analyticsPeriodProvider.notifier).state = set.first;
                    },
                    style: SegmentedButton.styleFrom(
                      backgroundColor: context.appColors.surfaceContainerHigh,
                      selectedBackgroundColor: context.appColors.primaryContainer,
                      selectedForegroundColor: context.appColors.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.stackGap),

                // ── Line chart — 6-month trend ────────────────────────────
                _SectionCard(
                  title: 'Spending Trend',
                  subtitle: 'Last 6 months',
                  trailing: sixMonths.length >= 2
                      ? _TrendBadge(months: sixMonths)
                      : null,
                  child: SizedBox(
                    height: 200,
                    child: sixMonths.isEmpty
                        ? const _ChartEmpty(label: 'No data yet')
                        : _SpendingLineChart(months: sixMonths),
                  ),
                ),
                const SizedBox(height: AppSpacing.stackGap),

                // ── Pie chart — category breakdown ────────────────────────
                _SectionCard(
                  title: 'Spending by Category',
                  subtitle: _getPeriodSubtitle(selectedMonth, period),
                  child: periodExpenses.isEmpty
                      ? const _ChartEmpty(label: 'No expenses this period')
                      : _CategoryPieSection(expenses: periodExpenses),
                ),
                const SizedBox(height: AppSpacing.stackGap),

                // ── Budget progress bars ──────────────────────────────────
                if (period == AnalyticsPeriod.month1)
                  budgetsAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (budgets) => budgets.isEmpty
                        ? _NoBudgetCard()
                        : _BudgetSection(
                            budgets: budgets,
                            expenses: periodExpenses,
                          ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _getPeriodSubtitle(DateTime selectedMonth, AnalyticsPeriod period) {
    if (period == AnalyticsPeriod.month1) {
      return DateFormat('MMMM yyyy').format(selectedMonth);
    }
    
    DateTime startDate;
    switch (period) {
      case AnalyticsPeriod.month3:
        startDate = DateTime(selectedMonth.year, selectedMonth.month - 2, 1);
        break;
      case AnalyticsPeriod.month6:
        startDate = DateTime(selectedMonth.year, selectedMonth.month - 5, 1);
        break;
      case AnalyticsPeriod.year1:
        startDate = DateTime(selectedMonth.year, selectedMonth.month - 11, 1);
        break;
      default:
        startDate = selectedMonth;
    }
    
    final endFormat = DateFormat('MMM yyyy');
    final startFormat = startDate.year == selectedMonth.year ? DateFormat('MMM') : endFormat;
    
    return '${startFormat.format(startDate)} - ${endFormat.format(selectedMonth)}';
  }

  /// Builds a list of (month label, total) for the last [count] months.
  List<_MonthTotal> _buildMonthlyTotals(List<Expense> all, int count) {
    final now = DateTime.now();
    final result = <_MonthTotal>[];
    for (int i = count - 1; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i);
      final total = all
          .where((e) => e.date.year == m.year && e.date.month == m.month)
          .fold(0.0, (s, e) => s + e.amount);
      result.add(_MonthTotal(month: m, total: total));
    }
    return result;
  }
}

// =============================================================================
// Month selector row
// =============================================================================

class _MonthSelector extends StatelessWidget {
  final DateTime selected;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<DateTime> onMonthSelected;

  const _MonthSelector({
    required this.selected,
    required this.onPrev,
    required this.onNext,
    required this.onMonthSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isCurrentMonth = selected.year == DateTime.now().year &&
        selected.month == DateTime.now().month;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded),
          color: context.appColors.primary,
          onPressed: onPrev,
        ),
        GestureDetector(
          onTap: () async {
            final newDate = await showMonthYearPicker(context, selected);
            if (newDate != null) {
              onMonthSelected(newDate);
            }
          }, 
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs + 2,
            ),
            decoration: BoxDecoration(
              color: context.appColors.primaryContainer.withValues(alpha: 0.12),
              borderRadius: AppRadius.pill,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  DateFormat('MMMM yyyy').format(selected),
                  style: AppTextStyles.headlineLgMobile(
                      color: context.appColors.primaryContainer),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded,
                    color: context.appColors.primaryContainer, size: 20),
              ],
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded),
          color: isCurrentMonth
              ? context.appColors.onSurfaceVariant.withValues(alpha: 0.30)
              : context.appColors.primary,
          onPressed: isCurrentMonth ? null : onNext,
        ),
      ],
    );
  }
}

// =============================================================================
// Reusable card wrapper
// =============================================================================

class _SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: AppTextStyles.titleMd(
                            color: context.appColors.onSurface)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!,
                          style: AppTextStyles.bodySm(
                              color: context.appColors.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

// =============================================================================
// Trend badge (% change month-over-month)
// =============================================================================

class _TrendBadge extends StatelessWidget {
  final List<_MonthTotal> months;
  const _TrendBadge({required this.months});

  @override
  Widget build(BuildContext context) {
    if (months.length < 2) return const SizedBox.shrink();
    final prev = months[months.length - 2].total;
    final curr = months.last.total;
    final pct = prev == 0 ? 0.0 : ((curr - prev) / prev * 100);
    final isUp = pct >= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          '${isUp ? '↑' : '↓'} ${pct.abs().toStringAsFixed(0)}%',
          style: AppTextStyles.dataMono(
              color: isUp ? context.appColors.error : context.appColors.secondary),
        ),
        Text('vs last month',
            style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
      ],
    );
  }
}

// =============================================================================
// 6-month line chart
// =============================================================================

class _SpendingLineChart extends StatelessWidget {
  final List<_MonthTotal> months;
  const _SpendingLineChart({required this.months});

  @override
  Widget build(BuildContext context) {
    final maxY = months.map((m) => m.total).reduce(math.max);
    final spots = months.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value.total);
    }).toList();

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY <= 0 ? 100 : maxY * 1.2,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: context.appColors.outlineVariant.withValues(alpha: 0.20),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= months.length) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    DateFormat('MMM').format(months[idx].month),
                    style: AppTextStyles.labelCaps(
                        color: context.appColors.onSurfaceVariant),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => context.appColors.surfaceContainerHigh,
            getTooltipItems: (spots) => spots
                .map((s) => LineTooltipItem(
                      NumberFormat.currency(symbol: '\$', decimalDigits: 0)
                          .format(s.y),
                      AppTextStyles.dataMono(color: context.appColors.onSurface),
                    ))
                .toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.35,
            color: context.appColors.primaryContainer,
            barWidth: 3,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, pct, bar, idx) => FlDotCirclePainter(
                radius: 5,
                color: context.appColors.primaryContainer,
                strokeWidth: 2,
                strokeColor: context.appColors.surface,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  context.appColors.primaryContainer.withValues(alpha: 0.28),
                  context.appColors.primaryContainer.withValues(alpha: 0.00),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Category pie chart + legend
// =============================================================================

class _CategoryPieSection extends StatefulWidget {
  final List<Expense> expenses;
  const _CategoryPieSection({required this.expenses});

  @override
  State<_CategoryPieSection> createState() => _CategoryPieSectionState();
}

class _CategoryPieSectionState extends State<_CategoryPieSection> {
  int? _touchedIndex;

  @override
  Widget build(BuildContext context) {
    final Map<String, double> totals = {};
    for (final e in widget.expenses) {
      totals[e.categoryId] = (totals[e.categoryId] ?? 0) + e.amount;
    }
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final grandTotal = entries.fold(0.0, (s, e) => s + e.value);
    final fmt = NumberFormat.currency(symbol: '\$');

    return Column(
      children: [
        SizedBox(
          height: 200,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 60,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      setState(() {
                        if (!event.isInterestedForInteractions ||
                            response == null ||
                            response.touchedSection == null) {
                          _touchedIndex = null;
                          return;
                        }
                        _touchedIndex =
                            response.touchedSection!.touchedSectionIndex;
                      });
                    },
                  ),
                  sections: entries.asMap().entries.map((entry) {
                    final i = entry.key;
                    final e = entry.value;
                    final isTouched = i == _touchedIndex;
                    return PieChartSectionData(
                      value: e.value,
                      color: _pieColors[i % _pieColors.length],
                      radius: isTouched ? 46 : 38,
                      showTitle: false,
                    );
                  }).toList(),
                ),
              ),
              // Centre total
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Total',
                      style: AppTextStyles.bodySm(
                          color: context.appColors.onSurfaceVariant)),
                  Text(
                    fmt.format(grandTotal),
                    style: AppTextStyles.dataMono(color: context.appColors.onSurface),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // Legend
        ...entries.asMap().entries.map((entry) {
          final i = entry.key;
          final e = entry.value;
          final cat = AppCategories.byId(e.key);
          final pct = grandTotal > 0 ? (e.value / grandTotal * 100) : 0;
          final color = _pieColors[i % _pieColors.length];
          return Padding(
            padding:
                const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(cat.name,
                      style:
                          AppTextStyles.bodySm(color: context.appColors.onSurface)),
                ),
                Text(
                  '${pct.toStringAsFixed(0)}%',
                  style: AppTextStyles.dataMono(
                      color: context.appColors.onSurfaceVariant),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

// =============================================================================
// Budget progress section
// =============================================================================

class _BudgetSection extends StatelessWidget {
  final List<Budget> budgets;
  final List<Expense> expenses;

  const _BudgetSection({required this.budgets, required this.expenses});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(symbol: '\$');
    final totalSpent =
        expenses.fold(0.0, (s, e) => s + e.amount);

    // Category spending map
    final Map<String, double> catSpent = {};
    for (final e in expenses) {
      catSpent[e.categoryId] = (catSpent[e.categoryId] ?? 0) + e.amount;
    }

    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Budget Progress',
                  style:
                      AppTextStyles.titleMd(color: context.appColors.onSurface)),
              Text('BUDGETS',
                  style: AppTextStyles.labelCaps(
                      color: context.appColors.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ...budgets.map((b) {
            final spent = b.categoryId == null
                ? totalSpent
                : (catSpent[b.categoryId] ?? 0);
            final ratio = (spent / b.amount).clamp(0.0, 1.0);
            final isOver = spent > b.amount;
            final barColor =
                isOver ? context.appColors.error : context.appColors.primaryContainer;
            final label = b.categoryId == null
                ? 'Overall'
                : AppCategories.byId(b.categoryId!).name;

            return Padding(
              padding:
                  const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(label,
                          style: AppTextStyles.bodyLg(
                              color: context.appColors.onSurface)),
                      Text(
                        '${fmt.format(spent)} of ${fmt.format(b.amount)}',
                        style: AppTextStyles.dataMono(
                            color: context.appColors.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  ClipRRect(
                    borderRadius: AppRadius.pill,
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 8,
                      color: barColor,
                      backgroundColor: context.appColors.surfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${(ratio * 100).toStringAsFixed(0)}% USED',
                        style: AppTextStyles.labelCaps(
                            color: context.appColors.outline),
                      ),
                      Text(
                        isOver
                            ? 'OVER BUDGET'
                            : ratio >= 0.85
                                ? 'NEAR LIMIT'
                                : 'SAFE ZONE',
                        style: AppTextStyles.labelCaps(
                          color: isOver
                              ? context.appColors.error
                              : ratio >= 0.85
                                  ? context.appColors.errorContainer
                                  : context.appColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

// =============================================================================
// "No budget" nudge card
// =============================================================================

class _NoBudgetCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.savings_outlined,
              color: context.appColors.outline, size: 28),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No budget set',
                    style:
                        AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                Text(
                  'Add a row to the budgets table to track your limits.',
                  style: AppTextStyles.bodySm(
                      color: context.appColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Empty chart placeholder
// =============================================================================

class _ChartEmpty extends StatelessWidget {
  final String label;
  const _ChartEmpty({required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bar_chart_rounded,
              size: 40, color: context.appColors.outline),
          const SizedBox(height: AppSpacing.xs),
          Text(label,
              style: AppTextStyles.bodySm(
                  color: context.appColors.onSurfaceVariant)),
        ],
      ),
    );
  }
}

// =============================================================================
// Data struct
// =============================================================================

class _MonthTotal {
  final DateTime month;
  final double total;
  const _MonthTotal({required this.month, required this.total});
}
