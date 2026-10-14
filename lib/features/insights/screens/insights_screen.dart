import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../categories/providers/category_provider.dart';
import '../../../core/providers/currency_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../analytics/providers/budget_provider.dart';
import '../models/insight_data.dart';
import '../providers/insight_provider.dart';
import '../providers/gemini_service.dart';
import '../../../core/services/report_service.dart';
import '../../../core/services/entitlement_service.dart';
import '../../../core/widgets/info_tooltip_button.dart';
import 'widgets/weekly_heatmap.dart';
import 'widgets/tag_breakdown_section.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';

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
              final hasAccess = ref.read(entitlementServiceProvider).hasAccess(FeatureKey.pdfReport);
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
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: _MonthSelector(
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
            ),
            const SizedBox(height: 8),
            TabBar(
              tabs: const [
                Tab(text: 'Overview'),
                Tab(text: 'Trends'),
                Tab(text: 'Categories'),
              ],
              labelColor: context.appColors.primary,
              unselectedLabelColor: context.appColors.onSurfaceVariant,
              indicatorColor: context.appColors.primary,
              indicatorWeight: 3,
              labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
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
                  final endDate = DateTime(selectedMonth.year, selectedMonth.month + 1, 0, 23, 59, 59);
                  final startDate = DateTime(selectedMonth.year, selectedMonth.month, 1);
                  
                  final periodExpenses = allExpenses
                      .where((e) =>
                          e.date.isAfter(startDate.subtract(const Duration(days: 1))) &&
                          e.date.isBefore(endDate.add(const Duration(days: 1))))
                      .toList();

                  final trendDuration = ref.watch(trendDurationProvider);
                  final trendMonths = _buildMonthlyTotals(allExpenses, trendDuration);

                  return insightAsync.when(
                    loading: () => const _InsightsShimmer(),
                    error: (e, _) => AppErrorView(
                      message: 'Failed to compute insights.',
                      onRetry: () => ref.invalidate(insightTipFutureProvider(selectedMonth)),
                    ),
                    data: (insightData) {
                      return TabBarView(
                        children: [
                          // Tab 1: Overview
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(left: AppSpacing.md, right: AppSpacing.md, top: AppSpacing.md, bottom: 100),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _HealthScoreCard(insight: insightData),
                                const SizedBox(height: AppSpacing.md),
                                _ForecastCard(forecast: insightData.forecast, month: selectedMonth),
                                const SizedBox(height: AppSpacing.md),
                                _AiInsightCard(month: selectedMonth),
                                const SizedBox(height: AppSpacing.md),
                                _MonthComparisonCard(comparison: insightData.monthComparison),
                              ],
                            ),
                          ),
                          
                          // Tab 2: Trends
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(left: AppSpacing.md, right: AppSpacing.md, top: AppSpacing.md, bottom: 100),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const _HealthScoreTrendChart(months: 6),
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
                                WeeklyHeatmap(expenses: allExpenses),
                              ],
                            ),
                          ),

                          // Tab 3: Categories
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(left: AppSpacing.md, right: AppSpacing.md, top: AppSpacing.md, bottom: 100),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _SectionCard(
                                  title: 'Spending by Category',
                                  subtitle: DateFormat('MMMM yyyy').format(selectedMonth),
                                  child: periodExpenses.isEmpty
                                      ? const _ChartEmpty(label: 'No expenses this period')
                                      : _CategoryPieSection(expenses: periodExpenses),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                _SpendingPatternsGrid(patterns: insightData.spendingPatterns),
                                const SizedBox(height: AppSpacing.md),
                                TagBreakdownSection(expenses: periodExpenses),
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

// ─────────────────────────────────────────────────────────────────────────────
// Card and pattern widgets → see insights_screen_cards.dart (part of this file)
// Chart and helper widgets  → see insights_screen_charts.dart (part of this file)
// ─────────────────────────────────────────────────────────────────────────────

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
                    Row(
                      children: [
                        Text('Financial Health Score',
                            style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                        const InfoTooltipButton(
                          text: 'A holistic measure of your financial behavior based on your budget, spending consistency, and logging habits.',
                        ),
                      ],
                    ),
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
          const SizedBox(height: AppSpacing.xl),
          Center(
            child: SizedBox(
              width: 140,
              height: 140,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: insight.healthScore / 100,
                    strokeWidth: 14,
                    backgroundColor: context.appColors.outlineVariant.withValues(alpha: 0.3),
                    color: getGradeColor(hb.grade),
                    strokeCap: StrokeCap.round,
                  ),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${insight.healthScore}',
                          style: AppTextStyles.headlineLgMobile(color: context.appColors.onSurface).copyWith(fontWeight: FontWeight.bold, fontSize: 36),
                        ),
                        Text(
                          '/ 100',
                          style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(child: _SubScoreBar(label: 'Budget Adherence', score: hb.budgetAdherence)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(child: _SubScoreBar(label: 'Logging Consistency', score: hb.loggingConsistency)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(child: _SubScoreBar(label: 'Spend Consistency', score: hb.spendConsistency)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(child: _SubScoreBar(label: 'Monthly Trend', score: hb.monthlyTrend)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(child: _SubScoreBar(label: 'Budget Coverage', score: hb.budgetCoverage)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: hb.streak >= 2
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF9800).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('🔥 ${hb.streak}-day streak',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodySm(color: context.appColors.onSurface)),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SubScoreBar extends StatelessWidget {
  final String label;
  final double score;

  const _SubScoreBar({required this.label, required this.score});

  String _getTooltip(String lbl) {
    switch(lbl) {
      case 'Budget Adherence': return 'How well you stuck to your planned budgets.';
      case 'Logging Consistency': return 'How frequently and reliably you track your expenses.';
      case 'Spend Consistency': return 'How regular your spending is without extreme spikes.';
      case 'Monthly Trend': return 'How this month compares to your recent average.';
      default: return 'More details about $lbl.';
    }
  }


  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant), overflow: TextOverflow.ellipsis),
            ),
            InfoTooltipButton(text: _getTooltip(label)),
          ],
        ),
        Text('${score.toStringAsFixed(0)}%', style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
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
                      final prefs = await SharedPreferences.getInstance();
                      final lastFetchStr = prefs.getString('gemini_last_fetch_${user.id}');
                      bool rateLimited = false;
                      if (lastFetchStr != null) {
                        final lastFetch = DateTime.tryParse(lastFetchStr);
                        final now = DateTime.now();
                        if (lastFetch != null && lastFetch.year == now.year && lastFetch.month == now.month && lastFetch.day == now.day) {
                          if ((lastFetch.hour < 12) == (now.hour < 12)) {
                            rateLimited = true;
                          }
                        }
                      }
                      
                      if (rateLimited) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('AI Insights update automatically twice a day (morning & evening).')),
                          );
                        }
                      } else {
                        // Allow refresh by clearing the cache
                        await ref.read(geminiServiceProvider).clearCache(user.id, month);
                        ref.invalidate(geminiTipProvider(month));
                      }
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
            loading: () => Column(
              children: List.generate(3, (index) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Container(
                  height: 60,
                  decoration: BoxDecoration(
                    color: context.appColors.outlineVariant.withValues(alpha: 0.1),
                    borderRadius: AppRadius.mdAll,
                  ),
                ),
              )),
            ),
            error: (e, _) => Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainerHigh,
                borderRadius: AppRadius.mdAll,
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: context.appColors.onSurfaceVariant),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text("Insights currently unavailable.", style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  ),
                ],
              ),
            ),
            data: (tips) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ...tips.map((tip) {
                  final lower = tip.toLowerCase();
                  IconData icon = Icons.lightbulb_outline_rounded;
                  if (lower.contains('budget')) {
                    icon = Icons.account_balance_wallet_outlined;
                  } else if (lower.contains('trend') || lower.contains('increase') || lower.contains('decrease')) {
                    icon = Icons.trending_up_rounded;
                  } else if (lower.contains('category')) {
                    icon = Icons.category_outlined;
                  }
                  
                  // Try to split into headline and detail (assume Gemini uses a colon or hyphen)
                  String headline = 'Insight';
                  String detail = tip;
                  if (tip.contains(':')) {
                    final parts = tip.split(':');
                    headline = parts[0].trim();
                    detail = parts.sublist(1).join(':').trim();
                  } else if (tip.contains('-')) {
                    final parts = tip.split('-');
                    headline = parts[0].trim();
                    detail = parts.sublist(1).join('-').trim();
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: context.appColors.surface,
                      borderRadius: AppRadius.mdAll,
                      border: Border.all(color: context.appColors.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: context.appColors.primaryContainer.withValues(alpha: 0.3),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, color: context.appColors.primary, size: 20),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(headline, style: AppTextStyles.labelCaps(color: context.appColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                              const SizedBox(height: 2),
                              Text(detail, style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    'Insights update automatically twice a day.',
                    style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant.withValues(alpha: 0.7)),
                    textAlign: TextAlign.center,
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
        
    final cat = patterns.mostFrequentCategoryId != null 
        ? ref.watch(categoryProvider.notifier).byId(patterns.mostFrequentCategoryId!)
        : null;
        
    final currencyCode = ref.watch(currencyProvider);
    final fmt = NumberFormat.simpleCurrency(name: currencyCode);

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
            children: [
              Text('Spending Patterns', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
              const InfoTooltipButton(
                text: 'Key insights about your spending habits based on this month\'s transactions.',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _VisualPatternStat(
                  label: 'Highest Spend Day',
                  value: dowName,
                  icon: Icons.calendar_month_rounded,
                  iconColor: context.appColors.secondary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: cat != null 
                  ? _VisualPatternStat(
                      label: 'Most Frequent',
                      value: cat.name,
                      customIcon: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: cat.color.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(cat.icon, color: cat.color, size: 16),
                      ),
                    )
                  : const _VisualPatternStat(
                      label: 'Most Frequent',
                      value: 'N/A',
                      icon: Icons.category_rounded,
                    ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _VisualPatternStat(
                  label: 'Total Txs',
                  value: patterns.totalTransactionCount.toString(),
                  icon: Icons.receipt_long_rounded,
                  iconColor: context.appColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Avg per Tx', style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Text(
                      fmt.format(patterns.averageExpenseAmount),
                      style: AppTextStyles.headlineLgMobile(color: context.appColors.primary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VisualPatternStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final Color? iconColor;
  final Widget? customIcon;

  const _VisualPatternStat({
    required this.label,
    required this.value,
    this.icon,
    this.iconColor,
    this.customIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
        const SizedBox(height: 4),
        Row(
          children: [
            if (customIcon != null)
              Padding(padding: const EdgeInsets.only(right: 6.0), child: customIcon!)
            else if (icon != null)
              Padding(
                padding: const EdgeInsets.only(right: 6.0),
                child: Icon(icon, size: 18, color: iconColor ?? context.appColors.onSurfaceVariant),
              ),
            Expanded(
              child: Text(value, style: AppTextStyles.bodyLg(color: context.appColors.onSurface), overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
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
              Row(
                children: [
                  Text('Month Comparison', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                  const InfoTooltipButton(
                    text: 'Compares how much you spent this month vs the same time last month. Red = spending more, Green = spending less.',
                  ),
                ],
              ),
              Row(
                children: [
                  Icon(
                    isUp ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                    color: pctColor,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${comparison.percentageChange.abs().toStringAsFixed(1)}%',
                    style: AppTextStyles.dataMono(color: pctColor),
                  ),
                ],
              ),
            ],
          ),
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

class _ForecastCard extends ConsumerWidget {
  final Forecast forecast;
  final DateTime month;
  
  const _ForecastCard({required this.forecast, required this.month});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(currencyProvider);
    final fmt = NumberFormat.simpleCurrency(name: currencyCode);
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
              Row(
                children: [
                  Text('Forecast', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                  const InfoTooltipButton(
                    text: "Based on your spending pace so far this month, this is our estimate of what you'll spend by month-end. It updates daily.",
                  ),
                ],
              ),
              if (forecast.onTrack)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.appColors.secondary.withValues(alpha: 0.1),
                    borderRadius: AppRadius.pill,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline, color: context.appColors.secondary, size: 14),
                      const SizedBox(width: 4),
                      Text('ON TRACK', style: AppTextStyles.labelCaps(color: context.appColors.secondary)),
                    ],
                  ),
                )
              else
                 Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.appColors.error.withValues(alpha: 0.1),
                    borderRadius: AppRadius.pill,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: context.appColors.error, size: 14),
                      const SizedBox(width: 4),
                      Text('OFF TRACK', style: AppTextStyles.labelCaps(color: context.appColors.error)),
                    ],
                  ),
                )
            ],
          ),
          const SizedBox(height: 2),
          Text('Projected total for this month based on daily average', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Projected Total', style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    Text(fmt.format(forecast.projectedMonthTotal), style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    if (forecast.subscriptionCost > 0)
                      Text('incl. ${fmt.format(forecast.subscriptionCost)} subscriptions',
                          style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Trailing 3M Avg Daily', style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    Text(fmt.format(forecast.trailing3MonthAverageDailyRate), style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  ],
                ),
              ),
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
          tooltip: 'Previous month',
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
          tooltip: 'Next month',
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

class _SpendingLineChart extends ConsumerWidget {
  final List<_MonthTotal> months;
  const _SpendingLineChart({required this.months});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                      NumberFormat.simpleCurrency(name: ref.watch(currencyProvider), decimalDigits: 0)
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
    final currencyCode = ref.watch(currencyProvider);
    final fmt = NumberFormat.simpleCurrency(name: currencyCode);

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
          loading: () => const ShimmerBox.card(height: 180),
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

            const maxY = 100.0;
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
