import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../../../core/services/app_haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/providers/currency_provider.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/motion/press_scale.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/month_year_picker.dart';
import '../../../../core/widgets/shimmer_box.dart';
import '../../../categories/providers/category_provider.dart';
import '../../../expenses/models/expense.dart';
import '../../../analytics/models/budget.dart';
import '../../../analytics/providers/budget_provider.dart';
import '../../providers/insight_provider.dart';
import 'category_drilldown_sheet.dart';

// =============================================================================
// Month Selector
// =============================================================================

class MonthSelector extends StatelessWidget {
  final DateTime selected;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<DateTime> onMonthSelected;

  const MonthSelector({
    super.key,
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
          tooltip: 'Previous month',
          icon: const Icon(Icons.chevron_left_rounded),
          color: context.appColors.primary,
          onPressed: () {
            AppHaptics.lightImpact();
            onPrev();
          },
        ),
        GestureDetector(
          onTap: () async {
            AppHaptics.selectionClick();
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
          tooltip: 'Next month',
          icon: const Icon(Icons.chevron_right_rounded),
          color: isCurrentMonth
              ? context.appColors.onSurfaceVariant.withValues(alpha: 0.30)
              : context.appColors.primary,
          onPressed: isCurrentMonth
              ? null
              : () {
                  AppHaptics.lightImpact();
                  onNext();
                },
        ),
      ],
    );
  }
}

// =============================================================================
// Trend Selector
// =============================================================================

class TrendSelector extends StatelessWidget {
  final int current;
  final ValueChanged<int> onChanged;

  const TrendSelector({
    super.key,
    required this.current,
    required this.onChanged,
  });

  static const _options = [
    (1, '1M'),
    (3, '3M'),
    (6, '6M'),
    (12, '1Y'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.pill,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: _options.map((opt) {
          final isSelected = opt.$1 == current;
          return PressScale(
            child: GestureDetector(
              onTap: () {
                if (!isSelected) {
                  AppHaptics.selectionClick();
                  onChanged(opt.$1);
                }
              },
              child: AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.fast),
                curve: AppMotion.curveOf(context, AppMotion.standard),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color:
                      isSelected ? colors.primaryContainer : Colors.transparent,
                  borderRadius: AppRadius.pill,
                ),
                child: Text(
                  opt.$2,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? colors.onPrimaryContainer
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// =============================================================================
// Section Card Container
// =============================================================================

class SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;

  const SectionCard({
    super.key,
    required this.title,
    this.subtitle,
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
          Text(
            title,
            style: AppTextStyles.titleMd(color: context.appColors.onSurface),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: AppTextStyles.bodySm(
                  color: context.appColors.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

// =============================================================================
// Empty Chart Placeholder
// =============================================================================

class ChartEmpty extends StatelessWidget {
  final String label;

  const ChartEmpty({super.key, required this.label});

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
// Month Total Data Model
// =============================================================================

class MonthTotal {
  final DateTime month;
  final Money total;

  const MonthTotal({required this.month, required this.total});
}

// =============================================================================
// Spending Line Chart
// =============================================================================

class SpendingLineChart extends ConsumerStatefulWidget {
  final List<MonthTotal> months;

  const SpendingLineChart({super.key, required this.months});

  @override
  ConsumerState<SpendingLineChart> createState() => _SpendingLineChartState();
}

class _SpendingLineChartState extends ConsumerState<SpendingLineChart> {
  int? _lastTouchedIndex;

  @override
  Widget build(BuildContext context) {
    final maxY = widget.months
        .map((m) => m.total.toChartDouble())
        .reduce(math.max);
    final spots = widget.months.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value.total.toChartDouble());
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
                if (idx < 0 || idx >= widget.months.length) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    DateFormat('MMM').format(widget.months[idx].month),
                    style: AppTextStyles.labelCaps(
                        color: context.appColors.onSurfaceVariant),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          touchCallback: (event, response) {
            if (response != null &&
                response.lineBarSpots != null &&
                response.lineBarSpots!.isNotEmpty) {
              final spot = response.lineBarSpots!.first;
              if (spot.spotIndex != _lastTouchedIndex) {
                _lastTouchedIndex = spot.spotIndex;
                AppHaptics.selectionClick();
              }
            } else if (event is FlPanEndEvent || event is FlTapUpEvent) {
              _lastTouchedIndex = null;
            }
          },
          getTouchedSpotIndicator: (barData, spotIndexes) {
            return spotIndexes.map((index) {
              return TouchedSpotIndicatorData(
                FlLine(
                  color: context.appColors.primary.withValues(alpha: 0.5),
                  strokeWidth: 1.5,
                  dashArray: [4, 4],
                ),
                FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, barData, index) {
                    return FlDotCirclePainter(
                      radius: 6,
                      color: context.appColors.secondary,
                      strokeWidth: 2.5,
                      strokeColor: context.appColors.surface,
                    );
                  },
                ),
              );
            }).toList();
          },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => context.appColors.surfaceContainerHigh,
            tooltipBorder: BorderSide(
              color: context.appColors.primary.withValues(alpha: 0.35),
              width: 1,
            ),
            tooltipRoundedRadius: 8,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((s) {
                final idx = s.spotIndex;
                final monthTotal = idx >= 0 && idx < widget.months.length ? widget.months[idx] : null;
                final monthLabel = monthTotal != null
                    ? DateFormat('MMMM yyyy').format(monthTotal.month)
                    : '';
                final currencyCode = ref.watch(currencyProvider);
                final amountFormatted = NumberFormat.simpleCurrency(name: currencyCode).format(s.y);
                return LineTooltipItem(
                  '$monthLabel\n$amountFormatted',
                  AppTextStyles.dataMono(color: context.appColors.onSurface).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList();
            },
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
// Category Pie Section
// =============================================================================

class CategoryPieSection extends ConsumerStatefulWidget {
  final List<Expense> expenses;

  const CategoryPieSection({super.key, required this.expenses});

  @override
  ConsumerState<CategoryPieSection> createState() => _CategoryPieSectionState();
}

class _CategoryPieSectionState extends ConsumerState<CategoryPieSection> {
  int? _touchedIndex;

  @override
  Widget build(BuildContext context) {
    final Map<String, Money> totals = {};
    for (final e in widget.expenses) {
      totals[e.categoryId] = (totals[e.categoryId] ?? Money.zero) + e.amount;
    }
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final grandTotal = Money.sum(entries.map((e) => e.value));
    final currencyCode = ref.watch(currencyProvider);

    final budgetsAsync = ref.watch(monthlyBudgetsProvider);
    final budgets = budgetsAsync.valueOrNull ?? const [];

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
                      if (event is FlTapUpEvent) {
                        AppHaptics.selectionClick();
                        if (response?.touchedSection != null) {
                          final idx = response!.touchedSection!.touchedSectionIndex;
                          if (idx >= 0 && idx < entries.length) {
                            final categoryId = entries[idx].key;
                            final selectedMonth = ref.read(analyticsMonthProvider);
                            CategoryDrilldownSheet.show(
                              context: context,
                              categoryId: categoryId,
                              allMonthExpenses: widget.expenses,
                              selectedMonth: selectedMonth,
                            );
                          }
                        }
                      } else if (event is FlPanDownEvent) {
                        AppHaptics.selectionClick();
                      }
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
                    final pieColors = context.appColors.chartPalettes;
                    return PieChartSectionData(
                      value: e.value.toChartDouble(),
                      color: pieColors[i % pieColors.length],
                      radius: isTouched ? 46 : 38,
                      showTitle: false,
                    );
                  }).toList(),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _touchedIndex != null && _touchedIndex! >= 0
                        ? ref
                            .watch(categoryProvider.notifier)
                            .byId(entries[_touchedIndex!].key)
                            .name
                        : 'Total',
                    style: AppTextStyles.bodySm(
                        color: context.appColors.onSurfaceVariant),
                  ),
                  Text(
                    formatCurrency(
                      _touchedIndex != null && _touchedIndex! >= 0
                          ? entries[_touchedIndex!].value
                          : grandTotal,
                      currencyCode,
                    ),
                    style: AppTextStyles.dataMono(
                        color: context.appColors.onSurface),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ...entries.asMap().entries.map((entry) {
          final i = entry.key;
          final e = entry.value;
          final cat = ref.watch(categoryProvider.notifier).byId(e.key);
          final pct = grandTotal.isPositive
              ? (e.value.ratioTo(grandTotal) * 100)
              : 0;
          final pieColors = context.appColors.chartPalettes;
          final color = pieColors[i % pieColors.length];

          final catBudget = budgets.cast<Budget?>().firstWhere(
            (b) => b?.categoryId == e.key,
            orElse: () => null,
          );
          final hasBudget = catBudget != null && catBudget.amount.isPositive;
          final budgetAmount = hasBudget ? catBudget.amount : Money.zero;
          final budgetRatio = hasBudget
              ? e.value.ratioTo(budgetAmount).clamp(0.0, 1.0)
              : 0.0;
          final isOver = hasBudget && e.value > budgetAmount;

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.smValue),
                onTap: () {
                  final selectedMonth = ref.read(analyticsMonthProvider);
                  CategoryDrilldownSheet.show(
                    context: context,
                    categoryId: e.key,
                    allMonthExpenses: widget.expenses,
                    selectedMonth: selectedMonth,
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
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
                            child: Text(
                              cat.name,
                              style: AppTextStyles.bodySm(
                                  color: context.appColors.onSurface),
                            ),
                          ),
                          if (hasBudget) ...[
                            Text(
                              '${formatCurrency(e.value, currencyCode)} / ${formatCurrency(budgetAmount, currencyCode)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: isOver
                                    ? context.appColors.error
                                    : context.appColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          Text(
                            '${pct.toStringAsFixed(0)}%',
                            style: AppTextStyles.dataMono(
                                color: context.appColors.onSurfaceVariant),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 14,
                            color: context.appColors.outline.withValues(alpha: 0.5),
                          ),
                        ],
                      ),
                      if (hasBudget) ...[
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: budgetRatio,
                            minHeight: 3,
                            color: isOver
                                ? context.appColors.error
                                : budgetRatio >= 0.85
                                    ? const Color(0xFFF59E0B)
                                    : color,
                            backgroundColor: context.appColors.surfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

// =============================================================================
// Health Score Trend Chart
// =============================================================================

class HealthScoreTrendChart extends ConsumerWidget {
  final int months;

  const HealthScoreTrendChart({super.key, required this.months});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recentAsync = ref.watch(recentInsightsFutureProvider(months));

    return SectionCard(
      title: 'Health Score Trend',
      subtitle: 'Last $months months',
      child: SizedBox(
        height: 180,
        child: recentAsync.when(
          loading: () => const ShimmerBox.card(height: 180),
          error: (e, _) => Center(
            child: Text('Failed to load trend',
                style: AppTextStyles.bodySm(color: context.appColors.error)),
          ),
          data: (data) {
            if (data.isEmpty) {
              return const ChartEmpty(label: 'No data yet');
            }
            if (data.length == 1) {
              return Center(
                child: Text('Need more data to show trend.',
                    style: AppTextStyles.bodySm(
                        color: context.appColors.onSurfaceVariant)),
              );
            }

            const maxY = 100.0;
            final spots = data.asMap().entries.map((e) {
              return FlSpot(e.key.toDouble(), e.value.healthScore.toDouble());
            }).toList();

            return RepaintBoundary(
              child: LineChart(
                LineChartData(
                  minY: 0,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color:
                        context.appColors.outlineVariant.withValues(alpha: 0.20),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles:
                      const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles:
                      const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles:
                      const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= data.length) {
                          return const SizedBox();
                        }
                        final m = data[idx].month;
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            DateFormat('MMM').format(m),
                            style: AppTextStyles.labelCaps(
                                color: context.appColors.onSurfaceVariant),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchCallback: (event, response) {
                    if (event is FlTapUpEvent || event is FlPanDownEvent) {
                      AppHaptics.selectionClick();
                    }
                  },
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) =>
                        context.appColors.surfaceContainerHigh,
                    getTooltipItems: (spots) => spots
                        .map((s) => LineTooltipItem(
                              s.y.toInt().toString(),
                              AppTextStyles.dataMono(
                                  color: context.appColors.onSurface),
                            ))
                        .toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    curveSmoothness: 0.35,
                    color: const Color(0xFF4CAF50), // Grade A green base
                    barWidth: 3,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, pct, bar, idx) => FlDotCirclePainter(
                        radius: 5,
                        color: const Color(0xFF4CAF50),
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
                          const Color(0xFF4CAF50).withValues(alpha: 0.28),
                          const Color(0xFF4CAF50).withValues(alpha: 0.00),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              ),
            );
          },
        ),
      ),
    );
  }
}
