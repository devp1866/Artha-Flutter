import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../analytics/providers/budget_provider.dart';
import '../models/insight_data.dart';
import '../providers/insight_provider.dart';
import '../providers/gemini_service.dart';
import '../../../core/services/entitlement_service.dart';
import '../../../core/services/report_service.dart';



// Add trend duration provider
final trendDurationProvider = StateProvider<int>((ref) => 6);

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(analyticsMonthProvider);
    final allAsync = ref.watch(allExpensesProvider);
    
    // Watch insight data
    final insightAsync = ref.watch(insightTipFutureProvider(selectedMonth));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Insights'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_rounded),
            tooltip: 'Export PDF Report',
            onPressed: () async {
              final hasAccess = ref.read(entitlementServiceProvider).hasAccess(FeatureKey.pdfReport);
              if (hasAccess) {
                if (allAsync.value == null || insightAsync.value == null) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Generating PDF Report...')),
                );
                
                final reportService = ReportService();
                await reportService.generateReport(
                  month: selectedMonth,
                  expenses: allAsync.value!,
                  insightData: insightAsync.value!,
                  budgetInfo: 'Placeholder for budget summary',
                );
              }
            },
          ),
        ],
      ),
      body: allAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(e.toString(),
              style: AppTextStyles.bodySm(color: context.appColors.error)),
        ),
        data: (allExpenses) {
          final endDate = DateTime(selectedMonth.year, selectedMonth.month + 1, 0, 23, 59, 59);
          final startDate = DateTime(selectedMonth.year, selectedMonth.month, 1);
          
          final periodExpenses = allExpenses
              .where((e) =>
                  e.date.isAfter(startDate.subtract(const Duration(days: 1))) &&
                  e.date.isBefore(endDate.add(const Duration(days: 1))))
              .toList();

          final trendDuration = ref.watch(trendDurationProvider);
          final trendMonths = _buildMonthlyTotals(allExpenses, trendDuration);

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.md, AppSpacing.md, 100,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MonthSelector(
                  selected: selectedMonth,
                  onPrev: () {
                    ref.read(analyticsMonthProvider.notifier).state =
                        DateTime(selectedMonth.year, selectedMonth.month - 1);
                  },
                  onNext: () {
                    final next = DateTime(selectedMonth.year, selectedMonth.month + 1);
                    if (next.isBefore(DateTime.now())) {
                      ref.read(analyticsMonthProvider.notifier).state = next;
                    }
                  },
                  onMonthSelected: (newDate) {
                    ref.read(analyticsMonthProvider.notifier).state = newDate;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                
                insightAsync.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text("Failed to compute insights: $e")),
                  data: (insightData) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _HealthScoreCard(insight: insightData),
                        const SizedBox(height: AppSpacing.md),
                        
                        const _HealthScoreTrendChart(months: 6),
                        const SizedBox(height: AppSpacing.md),
                        
                        _AiInsightCard(month: selectedMonth),
                        const SizedBox(height: AppSpacing.md),
                        
                        _SpendingPatternsGrid(patterns: insightData.spendingPatterns),
                        const SizedBox(height: AppSpacing.md),
                        
                        _SectionCard(
                          title: 'Spending Trend',
                          subtitle: 'Last ${trendDuration == 12 ? 'Year' : '$trendDuration months'}',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerRight,
                                child: _TrendSelector(
                                  current: trendDuration,
                                  onChanged: (val) => ref.read(trendDurationProvider.notifier).state = val,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              SizedBox(
                                height: 200,
                                child: trendMonths.isEmpty
                                    ? const _ChartEmpty(label: 'No data yet')
                                    : _SpendingLineChart(months: trendMonths),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),

                        _SectionCard(
                          title: 'Spending by Category',
                          subtitle: DateFormat('MMMM yyyy').format(selectedMonth),
                          child: periodExpenses.isEmpty
                              ? const _ChartEmpty(label: 'No expenses this period')
                              : _CategoryPieSection(expenses: periodExpenses),
                        ),
                        const SizedBox(height: AppSpacing.md),

                        _MonthComparisonCard(comparison: insightData.monthComparison),
                        const SizedBox(height: AppSpacing.md),
                        
                        _ForecastCard(forecast: insightData.forecast, month: selectedMonth),
                      ],
                    );
                  }
                ),
              ],
            ),
          );
        },
      ),
    );
  }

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

// Custom future provider to get the insight data and trigger gemini tip
final insightTipFutureProvider = FutureProvider.family.autoDispose<InsightData, DateTime>((ref, month) async {
  final user = ref.watch(supabaseClientProvider).auth.currentUser;
  if (user == null) throw Exception("User not logged in");
  
  final data = await ref.watch(insightComputationServiceProvider).computeInsights(
    userId: user.id,
    month: month,
  );
  return data;
});

// =============================================================================
// Health Score Card
// =============================================================================

class _HealthScoreCard extends StatelessWidget {
  final InsightData insight;
  
  const _HealthScoreCard({required this.insight});

  @override
  Widget build(BuildContext context) {
    final hb = insight.healthBreakdown;
    
    Color getGradeColor(String grade) {
      switch(grade) {
        case 'A': return const Color(0xFF4CAF50);
        case 'B': return const Color(0xFF8BC34A);
        case 'C': return const Color(0xFFFFC107);
        case 'D': return const Color(0xFFFF9800);
        case 'F': return const Color(0xFFF44336);
        default: return context.appColors.primary;
      }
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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Financial Health Score',
                        style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                    const SizedBox(height: 4),
                    Text(hb.summary,
                        style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: getGradeColor(hb.grade).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Text(hb.grade, 
                  style: TextStyle(
                    fontSize: 28, 
                    fontWeight: FontWeight.bold, 
                    color: getGradeColor(hb.grade)
                  )
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '${insight.healthScore} / 100',
            style: AppTextStyles.headlineLgMobile(color: context.appColors.onSurface),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SubScoreBar(label: 'Budget Adherence', score: hb.budgetAdherence),
          const SizedBox(height: AppSpacing.sm),
          _SubScoreBar(label: 'Logging Consistency', score: hb.loggingConsistency),
          const SizedBox(height: AppSpacing.sm),
          _SubScoreBar(label: 'Spend Consistency', score: hb.spendConsistency),
          const SizedBox(height: AppSpacing.sm),
          _SubScoreBar(label: 'Monthly Trend', score: hb.monthlyTrend),
        ],
      ),
    );
  }
}

class _SubScoreBar extends StatelessWidget {
  final String label;
  final double score;

  const _SubScoreBar({required this.label, required this.score});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
            Text('${score.toStringAsFixed(0)}%', style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: AppRadius.pill,
          child: LinearProgressIndicator(
            value: (score / 100).clamp(0.0, 1.0),
            minHeight: 6,
            color: context.appColors.primary,
            backgroundColor: context.appColors.surfaceVariant,
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// AI Insight Card
// =============================================================================

class _AiInsightCard extends ConsumerWidget {
  final DateTime month;
  const _AiInsightCard({required this.month});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tipAsync = ref.watch(geminiTipProvider(month));
    
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.primaryContainer.withValues(alpha: 0.1),
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.primary.withValues(alpha: 0.3)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, color: context.appColors.primary, size: 20),
                  const SizedBox(width: AppSpacing.sm),
                  Text('Actionable Insights', style: AppTextStyles.labelCaps(color: context.appColors.primary)),
                ],
              ),
              IconButton(
                icon: Icon(Icons.refresh, color: context.appColors.primary, size: 20),
                tooltip: 'Refresh AI Insights',
                onPressed: () async {
                  final hasAccess = ref.read(entitlementServiceProvider).hasAccess(FeatureKey.geminiInsights);
                  if (hasAccess) {
                    final user = ref.read(supabaseClientProvider).auth.currentUser;
                    if (user != null) {
                      await ref.read(geminiServiceProvider).clearCache(user.id, month);
                      ref.invalidate(geminiTipProvider(month));
                    }
                  }
                },
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          tipAsync.when(
            loading: () => const Text("Generating insights..."),
            error: (e, _) => Text("Failed to generate insights.", style: AppTextStyles.bodySm(color: context.appColors.error)),
            data: (tips) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: tips.map((tip) => Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("• ", style: AppTextStyles.bodyLg(color: context.appColors.primary)),
                    Expanded(child: Text(tip, style: AppTextStyles.bodyLg(color: context.appColors.onSurface))),
                  ],
                ),
              )).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Spending Patterns Grid
// =============================================================================

class _SpendingPatternsGrid extends ConsumerWidget {
  final SpendingPatterns patterns;
  const _SpendingPatternsGrid({required this.patterns});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dowNames = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final dowName = patterns.highestSpendingDayOfWeek >= 1 && patterns.highestSpendingDayOfWeek <= 7 
        ? dowNames[patterns.highestSpendingDayOfWeek] : 'N/A';
        
    final catName = patterns.mostFrequentCategoryId != null 
        ? ref.watch(categoryProvider.notifier).byId(patterns.mostFrequentCategoryId!).name
        : 'N/A';
        
    final fmt = NumberFormat.currency(symbol: '\$');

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
          Text('Spending Patterns', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(child: _PatternStat(label: 'Highest Spend Day', value: dowName)),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: _PatternStat(label: 'Most Frequent', value: catName)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(child: _PatternStat(label: 'Total Txs', value: patterns.totalTransactionCount.toString())),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: _PatternStat(label: 'Avg per Tx', value: fmt.format(patterns.averageExpenseAmount))),
            ],
          ),
        ],
      ),
    );
  }
}

class _PatternStat extends StatelessWidget {
  final String label;
  final String value;
  const _PatternStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text(value, style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
      ],
    );
  }
}

// =============================================================================
// Month Comparison Card
// =============================================================================

class _MonthComparisonCard extends ConsumerWidget {
  final MonthComparison comparison;
  const _MonthComparisonCard({required this.comparison});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUp = comparison.percentageChange >= 0;
    final pctColor = isUp ? context.appColors.error : context.appColors.secondary;
    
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
              Text('Month Comparison', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
              Text(
                '${isUp ? '↑' : '↓'} ${comparison.percentageChange.abs().toStringAsFixed(1)}%',
                style: AppTextStyles.dataMono(color: pctColor),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text('Compares this month vs last month', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
          const SizedBox(height: AppSpacing.md),
          if (comparison.categoryBreakdown.isEmpty)
             Text('No data to compare.', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant))
          else
            ...comparison.categoryBreakdown.take(5).map((cb) {
              final cat = ref.watch(categoryProvider.notifier).byId(cb.categoryId);
              final change = cb.previousSpend > 0 ? ((cb.currentSpend - cb.previousSpend) / cb.previousSpend) * 100 : 0.0;
              final isCatUp = change >= 0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(cat.name, style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    Text(
                      '${isCatUp ? '+' : ''}${change.toStringAsFixed(1)}%',
                      style: AppTextStyles.dataMono(color: isCatUp ? context.appColors.error : context.appColors.secondary),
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
// Forecast Card
// =============================================================================

class _ForecastCard extends StatelessWidget {
  final Forecast forecast;
  final DateTime month;
  
  const _ForecastCard({required this.forecast, required this.month});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(symbol: '\$');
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
              Text('Forecast', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
              if (forecast.onTrack)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.appColors.secondary.withValues(alpha: 0.1),
                    borderRadius: AppRadius.pill,
                  ),
                  child: Text('ON TRACK', style: AppTextStyles.labelCaps(color: context.appColors.secondary)),
                )
              else
                 Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.appColors.error.withValues(alpha: 0.1),
                    borderRadius: AppRadius.pill,
                  ),
                  child: Text('OFF TRACK', style: AppTextStyles.labelCaps(color: context.appColors.error)),
                )
            ],
          ),
          const SizedBox(height: 2),
          Text('Projected total for this month based on daily average', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(child: _PatternStat(label: 'Projected Total', value: fmt.format(forecast.projectedMonthTotal))),
              Expanded(child: _PatternStat(label: 'Trailing 3M Avg Daily', value: fmt.format(forecast.trailing3MonthAverageDailyRate))),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// The rest are copied from old AnalyticsScreen
// ─────────────────────────────────────────────────────────────────────────────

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

class _TrendSelector extends StatelessWidget {
  final int current;
  final ValueChanged<int> onChanged;

  const _TrendSelector({required this.current, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<int>(
      segments: const [
        ButtonSegment(value: 1, label: Text('1M')),
        ButtonSegment(value: 3, label: Text('3M')),
        ButtonSegment(value: 6, label: Text('6M')),
        ButtonSegment(value: 12, label: Text('1Y')),
      ],
      selected: {current},
      onSelectionChanged: (set) {
        if (set.isNotEmpty) onChanged(set.first);
      },
      style: SegmentedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        backgroundColor: context.appColors.surfaceContainerHigh,
        selectedBackgroundColor: context.appColors.primaryContainer,
        selectedForegroundColor: context.appColors.onPrimaryContainer,
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;

  const _SectionCard({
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
          Text(title,
              style: AppTextStyles.titleMd(
                  color: context.appColors.onSurface)),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle!,
                style: AppTextStyles.bodySm(
                    color: context.appColors.onSurfaceVariant)),
          ],
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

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

class _MonthTotal {
  final DateTime month;
  final double total;
  const _MonthTotal({required this.month, required this.total});
}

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

class _CategoryPieSection extends ConsumerStatefulWidget {
  final List<Expense> expenses;
  const _CategoryPieSection({required this.expenses});

  @override
  ConsumerState<_CategoryPieSection> createState() => _CategoryPieSectionState();
}

class _CategoryPieSectionState extends ConsumerState<_CategoryPieSection> {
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
                    final pieColors = context.appColors.chartPalettes;
                    return PieChartSectionData(
                      value: e.value,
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
                  Text(_touchedIndex != null && _touchedIndex! >= 0 ? ref.watch(categoryProvider.notifier).byId(entries[_touchedIndex!].key).name : 'Total',
                      style: AppTextStyles.bodySm(
                          color: context.appColors.onSurfaceVariant)),
                  Text(
                    fmt.format(_touchedIndex != null && _touchedIndex! >= 0 ? entries[_touchedIndex!].value : grandTotal),
                    style: AppTextStyles.dataMono(color: context.appColors.onSurface),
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
          final pct = grandTotal > 0 ? (e.value / grandTotal * 100) : 0;
          final pieColors = context.appColors.chartPalettes;
          final color = pieColors[i % pieColors.length];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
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
                      style: AppTextStyles.bodySm(color: context.appColors.onSurface)),
                ),
                Text(
                  '${pct.toStringAsFixed(0)}%',
                  style: AppTextStyles.dataMono(color: context.appColors.onSurfaceVariant),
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
// Health Score Trend Chart
// =============================================================================

class _HealthScoreTrendChart extends ConsumerWidget {
  final int months;
  const _HealthScoreTrendChart({required this.months});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recentAsync = ref.watch(recentInsightsFutureProvider(months));

    return _SectionCard(
      title: 'Health Score Trend',
      subtitle: 'Last $months months',
      child: SizedBox(
        height: 180,
        child: recentAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Text('Failed to load trend',
                style: AppTextStyles.bodySm(color: context.appColors.error)),
          ),
          data: (data) {
            if (data.isEmpty) {
              return const _ChartEmpty(label: 'No data yet');
            }
            if (data.length == 1) {
              return Center(
                child: Text('Need more data to show trend.',
                    style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
              );
            }

            final maxY = 100.0;
            final spots = data.asMap().entries.map((e) {
              return FlSpot(e.key.toDouble(), e.value.healthScore.toDouble());
            }).toList();

            return LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY,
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
                        if (idx < 0 || idx >= data.length) return const SizedBox();
                        final m = DateTime.parse(data[idx].month); // Assumes YYYY-MM-01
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
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => context.appColors.surfaceContainerHigh,
                    getTooltipItems: (spots) => spots
                        .map((s) => LineTooltipItem(
                              s.y.toInt().toString(),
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
            );
          },
        ),
      ),
    );
  }
}
