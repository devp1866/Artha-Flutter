import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/entitlement_service.dart';
import '../../../core/services/report_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../../analytics/models/budget.dart';
import '../../analytics/providers/budget_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../ledger/providers/ledger_provider.dart';
import '../../ledger/providers/split_reimbursement_provider.dart';
import '../models/insight_data.dart';
import '../models/monthly_recap.dart';
import '../providers/insight_provider.dart';
import 'widgets/ai_insight_card.dart';
import '../widgets/ask_artha_sheet.dart';
import 'widgets/forecast_card.dart';
import 'widgets/health_score_card.dart';
import 'widgets/insights_charts.dart';
import 'widgets/month_comparison_card.dart';
import 'widgets/monthly_recap_sheet.dart';
import 'widgets/spending_patterns_grid.dart';
import 'widgets/tag_breakdown_section.dart';
import 'widgets/weekly_heatmap.dart';

final _recapDismissedProvider = StateProvider<String?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return prefs.getString('dismissed_monthly_recap_key');
});

final _recapBudgetsProvider =
    FutureProvider.autoDispose.family<List<Budget>, DateTime>((ref, month) async {
  final userId = ref.watch(supabaseClientProvider).auth.currentUser?.id;
  if (userId == null) return const [];
  try {
    return await ref.read(budgetRepositoryProvider).fetchForMonth(
          userId: userId,
          year: month.year,
          month: month.month,
        );
  } catch (_) {
    return const [];
  }
});

class _InsightsShimmer extends StatelessWidget {
  const _InsightsShimmer({super.key});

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
    final insightAsync = ref.watch(insightTipFutureProvider(selectedMonth));
    final budgetsAsync = ref.watch(monthlyBudgetsProvider);
    final recentInsights =
        ref.watch(recentInsightsFutureProvider(6)).valueOrNull ?? const <InsightData>[];
    final dismissedKey = ref.watch(_recapDismissedProvider);

    final now = DateTime.now();
    final isViewingCurrentMonth =
        selectedMonth.year == now.year && selectedMonth.month == now.month;
    final recapTargetMonth = isViewingCurrentMonth
        ? DateTime(now.year, now.month - 1, 1)
        : DateTime(selectedMonth.year, selectedMonth.month, 1);

    final recapBudgets = isViewingCurrentMonth
        ? (ref.watch(_recapBudgetsProvider(recapTargetMonth)).valueOrNull ??
            const <Budget>[])
        : (budgetsAsync.valueOrNull ?? const <Budget>[]);

    final allExpenses = allAsync.valueOrNull;
    final recap = allExpenses != null
        ? computeMonthlyRecap(
            targetMonth: recapTargetMonth,
            allExpenses: allExpenses,
            targetBudgets: recapBudgets,
          )
        : null;

    final recapKey =
        '${recapTargetMonth.year}-${recapTargetMonth.month.toString().padLeft(2, '0')}';
    final isNewMonthWindow = isViewingCurrentMonth && now.day <= 5;
    final showRecapBanner = recap != null &&
        (!isViewingCurrentMonth || (isNewMonthWindow && dismissedKey != recapKey));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Insights'),
        centerTitle: true,
        actions: [
          if (insightAsync.valueOrNull != null)
            IconButton(
              icon: const Icon(Icons.forum_outlined),
              tooltip: 'Ask Artha',
              onPressed: () {
                AppHaptics.lightImpact();
                showAskArthaSheet(
                  context,
                  selectedMonth: selectedMonth,
                  insight: insightAsync.valueOrNull!,
                );
              },
            ),
          if (recap != null)
            IconButton(
              icon: const Icon(Icons.summarize_outlined),
              tooltip: '${recap.shortMonthLabel} Wrap-Up Digest',
              onPressed: () => MonthlyRecapSheet.show(context, recap),
            ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_rounded),
            tooltip: 'Export PDF Report',
            onPressed: () {
              AppHaptics.mediumImpact();
              final hasAccess = ref
                  .read(entitlementServiceProvider)
                  .hasAccess(FeatureKey.pdfReport);
              if (!hasAccess || allAsync.value == null) return;

              final endDate = DateTime(
                  selectedMonth.year, selectedMonth.month + 1, 0, 23, 59, 59);
              final startDate =
                  DateTime(selectedMonth.year, selectedMonth.month, 1);
              final periodExpenses = allAsync.value!
                  .where((e) =>
                      !e.date.isBefore(startDate) && !e.date.isAfter(endDate))
                  .toList();

              _showPdfScopeSheet(
                context: context,
                ref: ref,
                selectedMonth: selectedMonth,
                periodExpenses: periodExpenses,
                allExpenses: allAsync.value!,
              );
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
              labelStyle: AppTextStyles.labelLg(),
              unselectedLabelStyle: AppTextStyles.labelLg()
                  .copyWith(fontWeight: FontWeight.w500),
              dividerColor: context.appColors.outlineVariant,
            ),
            Expanded(
              child: SmoothStateSwitcher(
                alignment: Alignment.topCenter,
                child: allAsync.when(
                  loading: () =>
                      const _InsightsShimmer(key: ValueKey('ins_all_loading')),
                  error: (e, _) => AppErrorView(
                    key: const ValueKey('ins_all_error'),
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
                          !e.date.isBefore(startDate) &&
                          !e.date.isAfter(endDate))
                      .toList();

                  final trendDuration = ref.watch(trendDurationProvider);
                  final trendMonths =
                      _buildMonthlyTotals(allExpenses, trendDuration);

                  final prevMonth = DateTime(
                      selectedMonth.year, selectedMonth.month - 1, 1);
                  final prevInsight = recentInsights
                      .cast<InsightData?>()
                      .firstWhere(
                        (i) =>
                            i != null &&
                            i.month.year == prevMonth.year &&
                            i.month.month == prevMonth.month,
                        orElse: () => null,
                      );

                  return SmoothStateSwitcher(
                    key: ValueKey(
                      'ins_month_${selectedMonth.year}_${selectedMonth.month}',
                    ),
                    alignment: Alignment.topCenter,
                    child: insightAsync.when(
                      loading: () => const _InsightsShimmer(
                        key: ValueKey('ins_tip_loading'),
                      ),
                      error: (e, _) => AppErrorView(
                        key: const ValueKey('ins_tip_error'),
                        message: 'Failed to compute insights.',
                        onRetry: () => ref.invalidate(
                          insightTipFutureProvider(selectedMonth),
                        ),
                      ),
                      data: (insightData) {
                        return TabBarView(
                          key: ValueKey(
                            'ins_data_${selectedMonth.year}_${selectedMonth.month}',
                          ),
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
                                if (showRecapBanner)
                                  MonthlyRecapBanner(
                                    recap: recap,
                                    isNewWindow: isNewMonthWindow,
                                    onOpen: () => MonthlyRecapSheet.show(
                                        context, recap),
                                    onDismiss: isViewingCurrentMonth
                                        ? () async {
                                            AppHaptics.lightImpact();
                                            final prefs = ref.read(
                                                sharedPreferencesProvider);
                                            await prefs.setString(
                                                'dismissed_monthly_recap_key',
                                                recapKey);
                                            ref
                                                .read(_recapDismissedProvider
                                                    .notifier)
                                                .state = recapKey;
                                          }
                                        : null,
                                  ),
                                HealthScoreCard(
                                  insight: insightData,
                                  previousMonthScore: prevInsight?.healthScore,
                                ),
                                Builder(
                                  builder: (context) {
                                    final reimbursed = ref.watch(
                                      monthlyReimbursementsTotalProvider(
                                          selectedMonth),
                                    );
                                    if (!reimbursed.isPositive) {
                                      return const SizedBox.shrink();
                                    }
                                    final grossSpent = Money.sum(
                                      periodExpenses.map((e) => e.amount),
                                    );
                                    final rawNet = grossSpent - reimbursed;
                                    final netSpent =
                                        rawNet.isNegative ? Money.zero : rawNet;
                                    final currencyCode =
                                        ref.watch(currencyProvider);
                                    final colors = context.appColors;
                                    return Container(
                                      margin: const EdgeInsets.only(
                                          top: AppSpacing.md),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.md,
                                        vertical: AppSpacing.sm + 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceContainerLow,
                                        borderRadius: AppRadius.lgAll,
                                        border: Border.all(
                                          color: colors.secondaryContainer
                                              .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.call_split_rounded,
                                            size: 18,
                                            color: colors.secondaryContainer,
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Net Out-of-Pocket',
                                                  style:
                                                      AppTextStyles.labelCaps(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                                ),
                                                Text(
                                                  'Gross ${formatCurrency(grossSpent, currencyCode)} • Recovered -${formatCurrency(reimbursed, currencyCode)}',
                                                  style: AppTextStyles.bodyXs(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            formatCurrency(
                                                netSpent, currencyCode),
                                            style: AppTextStyles.titleMd(
                                              color: colors.secondaryContainer,
                                            ).copyWith(
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: AppSpacing.md),
                                ForecastCard(
                                    forecast: insightData.forecast,
                                    month: selectedMonth),
                                const SizedBox(height: AppSpacing.md),
                                AiInsightCard(month: selectedMonth),
                                const SizedBox(height: AppSpacing.md),
                                AskArthaLauncherCard(
                                  onOpen: () {
                                    AppHaptics.lightImpact();
                                    showAskArthaSheet(
                                      context,
                                      selectedMonth: selectedMonth,
                                      insight: insightData,
                                    );
                                  },
                                  onQuickPrompt: (prompt) {
                                    AppHaptics.lightImpact();
                                    showAskArthaSheet(
                                      context,
                                      selectedMonth: selectedMonth,
                                      insight: insightData,
                                      initialPrompt: prompt,
                                    );
                                  },
                                ),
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
                                        child: SmoothStateSwitcher(
                                          duration: AppMotion.fast,
                                          child: trendMonths.isEmpty
                                              ? const ChartEmpty(
                                                  key: ValueKey('trend_empty'),
                                                  label: 'No data yet',
                                                )
                                              : RepaintBoundary(
                                                  key: ValueKey(
                                                    'trend_$trendDuration',
                                                  ),
                                                  child: SpendingLineChart(
                                                    months: trendMonths,
                                                  ),
                                                ),
                                        ),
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
                                      : RepaintBoundary(
                                          child: CategoryPieSection(
                                            expenses: periodExpenses,
                                          ),
                                        ),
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
                    ),
                  );
                },
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPdfScopeSheet({
    required BuildContext context,
    required WidgetRef ref,
    required DateTime selectedMonth,
    required List<Expense> periodExpenses,
    required List<Expense> allExpenses,
  }) async {
    final monthLabel = DateFormat('MMMM yyyy').format(selectedMonth);
    final colors = context.appColors;

    final scope = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Export PDF Report',
                  style: AppTextStyles.titleMd(color: colors.onSurface)),
              const SizedBox(height: 4),
              Text(
                'Choose the date scope to include in your statement.',
                style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.md),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
                tileColor: colors.surfaceContainer,
                leading: Icon(Icons.calendar_month_rounded,
                    color: colors.primary),
                title: Text('$monthLabel Report',
                    style: AppTextStyles.bodyLg(color: colors.onSurface)),
                subtitle: Text(
                  '${periodExpenses.length} transactions + monthly budget summary',
                  style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                ),
                onTap: () => Navigator.pop(ctx, 'month'),
              ),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
                tileColor: colors.surfaceContainer,
                leading: Icon(Icons.all_inclusive_rounded,
                    color: colors.secondary),
                title: Text('All-Time Statement',
                    style: AppTextStyles.bodyLg(color: colors.onSurface)),
                subtitle: Text(
                  '${allExpenses.length} total recorded transactions',
                  style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                ),
                onTap: () => Navigator.pop(ctx, 'all'),
              ),
            ],
          ),
        ),
      ),
    );

    if (scope == null || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Generating PDF Report...')),
    );

    final currencyCode = ref.read(currencyProvider);
    final budgets = ref.read(monthlyBudgetsProvider).valueOrNull ?? const [];
    final overallBudget = Money.sum(
      budgets.where((b) => b.categoryId == null).map((b) => b.amount),
    );

    final ledgerPeople =
        ref.read(ledgerPeopleProvider).valueOrNull ?? const [];
    final activeLedger = ledgerPeople
        .where((pb) => !pb.netBalance.isZero)
        .map((pb) => (name: pb.person.name, netBalance: pb.netBalance))
        .toList();

    final isMonth = scope == 'month';
    await ReportService.generateAndPrintReport(
      isMonth ? periodExpenses : allExpenses,
      isMonth ? '$monthLabel Report' : 'All-Time Statement',
      ref,
      currencyCode: currencyCode,
      budgetTotal: isMonth && overallBudget.isPositive ? overallBudget : null,
      ledgerSummary: activeLedger,
    );
  }

  List<MonthTotal> _buildMonthlyTotals(List<Expense> all, int count) {
    final now = DateTime.now();
    final result = <MonthTotal>[];
    for (int i = count - 1; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i);
      final total = Money.sum(
        all
            .where((e) => e.date.year == m.year && e.date.month == m.month)
            .map((e) => e.amount),
      );
      result.add(MonthTotal(month: m, total: total));
    }
    return result;
  }
}
