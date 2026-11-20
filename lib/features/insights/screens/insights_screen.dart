import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/services/app_haptics.dart';
import '../../../core/services/entitlement_service.dart';
import '../../../core/services/report_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../analytics/providers/budget_provider.dart';
import '../providers/insight_provider.dart';
import 'widgets/ai_insight_card.dart';
import 'widgets/forecast_card.dart';
import 'widgets/health_score_card.dart';
import 'widgets/insights_charts.dart';
import 'widgets/month_comparison_card.dart';
import 'widgets/spending_patterns_grid.dart';
import 'widgets/tag_breakdown_section.dart';
import 'widgets/weekly_heatmap.dart';

class _InsightsShimmer extends StatelessWidget {
  const _InsightsShimmer();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.md),
      children: const [
        ShimmerBox.card(height: 180),
        SizedBox(height: AppSpacing.md),
        ShimmerBox.card(height: 140),
        SizedBox(height: AppSpacing.md),
        ShimmerBox.card(height: 120),
      ],
    );
  }
}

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
              AppHaptics.mediumImpact();
              final hasAccess = ref
                  .read(entitlementServiceProvider)
                  .hasAccess(FeatureKey.pdfReport);
              if (hasAccess) {
                if (allAsync.value == null || insightAsync.value == null) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Generating PDF Report...')),
                );

                await ReportService.generateAndPrintReport(
                  allAsync.value!,
                  'Insights Report',
                  ref,
                );
              }
            },
          ),
        ],
      ),
      body: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: MonthSelector(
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
            ),
            const SizedBox(height: 8),
            TabBar(
              onTap: (index) => AppHaptics.selectionClick(),
              tabs: const [
                Tab(text: 'Overview'),
                Tab(text: 'Trends'),
                Tab(text: 'Categories'),
              ],
              labelColor: context.appColors.primary,
              unselectedLabelColor: context.appColors.onSurfaceVariant,
              indicatorColor: context.appColors.primary,
              indicatorWeight: 3,
              labelStyle:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              unselectedLabelStyle: const TextStyle(fontSize: 15),
              dividerColor: context.appColors.outlineVariant,
            ),
            Expanded(
              child: allAsync.when(
                loading: () => const _InsightsShimmer(),
                error: (e, _) => AppErrorView(
                  message: 'Unable to load insights.',
                  onRetry: () => ref.invalidate(allExpensesProvider),
                ),
                data: (allExpenses) {
                  final endDate = DateTime(
                      selectedMonth.year, selectedMonth.month + 1, 0, 23, 59, 59);
                  final startDate =
                      DateTime(selectedMonth.year, selectedMonth.month, 1);

                  final periodExpenses = allExpenses
                      .where((e) =>
                          e.date.isAfter(
                              startDate.subtract(const Duration(days: 1))) &&
                          e.date.isBefore(
                              endDate.add(const Duration(days: 1))))
                      .toList();

                  final trendDuration = ref.watch(trendDurationProvider);
                  final trendMonths =
                      _buildMonthlyTotals(allExpenses, trendDuration);

                  return insightAsync.when(
                    loading: () => const _InsightsShimmer(),
                    error: (e, _) => AppErrorView(
                      message: 'Failed to compute insights.',
                      onRetry: () =>
                          ref.invalidate(insightTipFutureProvider(selectedMonth)),
                    ),
                    data: (insightData) {
                      return TabBarView(
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          // Tab 1: Overview
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(
                                left: AppSpacing.md,
                                right: AppSpacing.md,
                                top: AppSpacing.md,
                                bottom: 100),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                HealthScoreCard(insight: insightData),
                                const SizedBox(height: AppSpacing.md),
                                ForecastCard(
                                    forecast: insightData.forecast,
                                    month: selectedMonth),
                                const SizedBox(height: AppSpacing.md),
                                AiInsightCard(month: selectedMonth),
                                const SizedBox(height: AppSpacing.md),
                                MonthComparisonCard(
                                    comparison: insightData.monthComparison),
                              ],
                            ),
                          ),

                          // Tab 2: Trends
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(
                                left: AppSpacing.md,
                                right: AppSpacing.md,
                                top: AppSpacing.md,
                                bottom: 100),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const HealthScoreTrendChart(months: 6),
                                const SizedBox(height: AppSpacing.md),
                                SectionCard(
                                  title: 'Spending Trend',
                                  subtitle:
                                      'Last ${trendDuration == 12 ? 'Year' : '$trendDuration months'}',
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TrendSelector(
                                          current: trendDuration,
                                          onChanged: (val) => ref
                                              .read(trendDurationProvider
                                                  .notifier)
                                              .state = val,
                                        ),
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      SizedBox(
                                        height: 200,
                                        child: trendMonths.isEmpty
                                            ? const ChartEmpty(
                                                label: 'No data yet')
                                            : SpendingLineChart(
                                                months: trendMonths),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                WeeklyHeatmap(expenses: allExpenses),
                              ],
                            ),
                          ),

                          // Tab 3: Categories
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(
                                left: AppSpacing.md,
                                right: AppSpacing.md,
                                top: AppSpacing.md,
                                bottom: 100),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SectionCard(
                                  title: 'Spending by Category',
                                  subtitle: DateFormat('MMMM yyyy')
                                      .format(selectedMonth),
                                  child: periodExpenses.isEmpty
                                      ? const ChartEmpty(
                                          label: 'No expenses this period')
                                      : CategoryPieSection(
                                          expenses: periodExpenses),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                SpendingPatternsGrid(
                                    patterns: insightData.spendingPatterns),
                                const SizedBox(height: AppSpacing.md),
                                TagBreakdownSection(expenses: periodExpenses),
                                const SizedBox(height: 100),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<MonthTotal> _buildMonthlyTotals(List<Expense> all, int count) {
    final now = DateTime.now();
    final result = <MonthTotal>[];
    for (int i = count - 1; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i);
      final total = all
          .where((e) => e.date.year == m.year && e.date.month == m.month)
          .fold(0.0, (s, e) => s + e.amount);
      result.add(MonthTotal(month: m, total: total));
    }
    return result;
  }
}
