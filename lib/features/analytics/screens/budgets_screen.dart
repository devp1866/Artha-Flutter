import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/app_haptics.dart';
import 'package:intl/intl.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../providers/budget_provider.dart';
import '../../subscriptions/providers/subscription_provider.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';

class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  final Set<String> _autoAttemptedMonths = {};
  bool _isCopying = false;

  Future<void> _copyFromLastMonth(
    DateTime month, {
    bool silentIfEmpty = false,
  }) async {
    if (_isCopying) return;
    final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
    if (userId == null) return;

    setState(() => _isCopying = true);
    try {
      final prev = DateTime(month.year, month.month - 1);
      final copied = await ref.read(budgetRepositoryProvider).copyBudgetsFromMonth(
            userId: userId,
            fromYear: prev.year,
            fromMonth: prev.month,
            toYear: month.year,
            toMonth: month.month,
          );
      if (copied > 0) {
        ref.invalidate(monthlyBudgetsProvider);
        ref.invalidate(homeBudgetsProvider);
      }
      if (mounted && (copied > 0 || !silentIfEmpty)) {
        final prevLabel = DateFormat('MMMM').format(prev);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              copied > 0
                  ? 'Copied $copied budget${copied == 1 ? '' : 's'} from $prevLabel'
                  : 'No new budgets to copy from $prevLabel',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted && !silentIfEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Copy failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCopying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final month = ref.watch(analyticsMonthProvider);
    final monthLabel = DateFormat('MMMM yyyy').format(month);
    final budgetsAsync = ref.watch(monthlyBudgetsProvider);
    final expensesAsync = ref.watch(analyticsMonthlyExpensesProvider);
    final expenses = expensesAsync.valueOrNull ?? <Expense>[];
    final currencyCode = ref.watch(currencyProvider);
    final autoRenew = ref.watch(autoRenewBudgetsProvider);
    final subsTotal = Money.sum(
      (ref.watch(subscriptionsProvider).valueOrNull ?? [])
          .where((s) => s.isActive)
          .map((s) => s.monthlyCost),
    );

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: 'Previous month',
              onPressed: () {
                AppHaptics.lightImpact();
                ref.read(analyticsMonthProvider.notifier).state =
                    DateTime(month.year, month.month - 1);
              },
            ),
            Flexible(
              child: GestureDetector(
                onTap: () async {
                  AppHaptics.lightImpact();
                  final newDate = await showMonthYearPicker(context, month);
                  if (newDate != null) {
                    ref.read(analyticsMonthProvider.notifier).state = newDate;
                  }
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        monthLabel,
                        style: const TextStyle(fontSize: 16),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.expand_more_rounded, size: 20),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: 'Next month',
              onPressed: () {
                AppHaptics.lightImpact();
                ref.read(analyticsMonthProvider.notifier).state =
                    DateTime(month.year, month.month + 1);
              },
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_all_rounded),
            tooltip: 'Copy Last Month',
            onPressed: _isCopying
                ? null
                : () {
                    AppHaptics.lightImpact();
                    _copyFromLastMonth(month);
                  },
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add Budget',
            onPressed: () {
              AppHaptics.mediumImpact();
              context.push(AppRoutes.addBudget);
            },
          ),
        ],
      ),
      body: budgetsAsync.when(
        data: (budgets) {
          if (budgets.isEmpty) {
            final monthKey = '${month.year}-${month.month}';
            if (autoRenew && !_autoAttemptedMonths.contains(monthKey)) {
              _autoAttemptedMonths.add(monthKey);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _copyFromLastMonth(month, silentIfEmpty: true);
                }
              });
            }
            final prevMonthName = DateFormat('MMMM').format(
              DateTime(month.year, month.month - 1),
            );
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EmptyStateWidget(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'No budgets set',
                      subtitle: 'Create one or copy budgets from $prevMonthName.',
                      ctaLabel: 'Create Budget',
                      onCta: () => context.push(AppRoutes.addBudget),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    OutlinedButton.icon(
                      onPressed: _isCopying
                          ? null
                          : () {
                              AppHaptics.lightImpact();
                              _copyFromLastMonth(month);
                            },
                      icon: _isCopying
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.copy_all_rounded, size: 18),
                      label: Text('Copy from $prevMonthName'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: AppRadius.mdAll,
                        border: Border.all(color: colors.cardBorder),
                      ),
                      child: SwitchListTile.adaptive(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Auto-renew monthly budgets',
                          style: AppTextStyles.bodySm(color: colors.onSurface),
                        ),
                        subtitle: Text(
                          'Carry forward last month’s limits automatically',
                          style: AppTextStyles.bodyXs(
                              color: colors.onSurfaceVariant),
                        ),
                        value: autoRenew,
                        onChanged: (v) {
                          AppHaptics.selectionClick();
                          ref
                              .read(autoRenewBudgetsProvider.notifier)
                              .setEnabled(v);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          // Compute overall safe-to-spend metric
          final overall =
              budgets.where((b) => b.categoryId == null).firstOrNull;
          final now = DateTime.now();
          final isCurrentMonth =
              now.year == month.year && now.month == month.month;
          final lastDayOfMonth = DateTime(month.year, month.month + 1, 0).day;
          final daysRemaining =
              isCurrentMonth ? (lastDayOfMonth - now.day).clamp(1, 31) : lastDayOfMonth;

          Widget? safeToSpendHeader;
          if (overall != null && overall.amount.isPositive) {
            final totalSpent = Money.sum(expenses.map((e) => e.amount));
            final rawRemaining = overall.amount - totalSpent;
            final remainingBudget =
                rawRemaining.isNegative ? Money.zero : rawRemaining;
            final safePerDay = remainingBudget.divideByInt(daysRemaining);

            safeToSpendHeader = Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: AppRadius.lgAll,
                border: Border.all(
                  color: safePerDay.isPositive
                      ? colors.secondaryContainer.withValues(alpha: 0.3)
                      : colors.error.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: (safePerDay.isPositive
                              ? colors.secondaryContainer
                              : colors.error)
                          .withValues(alpha: 0.12),
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Icon(
                      Icons.shield_outlined,
                      color: safePerDay.isPositive
                          ? colors.secondaryContainer
                          : colors.error,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DAILY SAFE-TO-SPEND',
                          style: AppTextStyles.labelCaps(
                              color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatCurrency(safePerDay, currencyCode)} / day',
                          style: AppTextStyles.titleMd(
                            color: safePerDay.isPositive
                                ? colors.secondaryContainer
                                : colors.error,
                          ).copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$daysRemaining days remaining in month',
                          style: AppTextStyles.bodySm(
                              color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          final autoRenewCard = Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: AppRadius.lgAll,
              border: Border.all(color: colors.cardBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.autorenew_rounded,
                    size: 18, color: colors.secondaryContainer),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Auto-renew budgets monthly',
                        style: AppTextStyles.bodySm(color: colors.onSurface)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Automatically carry limits into empty new months',
                        style:
                            AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: autoRenew,
                  onChanged: (v) {
                    AppHaptics.selectionClick();
                    ref.read(autoRenewBudgetsProvider.notifier).setEnabled(v);
                  },
                ),
              ],
            ),
          );

          final headerOffset = 1 + (safeToSpendHeader != null ? 1 : 0);
          final itemCount =
              budgets.length + (subsTotal.isPositive ? 1 : 0) + headerOffset;

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: itemCount,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, i) {
              if (i == 0) {
                return autoRenewCard;
              }
              if (safeToSpendHeader != null && i == 1) {
                return safeToSpendHeader;
              }

              final budgetIndex = i - headerOffset;

              // Subscriptions card at the end
              if (budgetIndex == budgets.length) {
                final pct = overall != null && overall.amount.isPositive
                    ? subsTotal.ratioTo(overall.amount)
                    : null;
                return Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: AppRadius.lgAll,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: AppRadius.mdAll,
                        ),
                        child: Icon(Icons.subscriptions_rounded,
                            color: colors.primary),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Subscriptions',
                                style: AppTextStyles.titleMd(
                                    color: colors.onSurface)),
                            const SizedBox(height: 2),
                            Text(
                              pct != null
                                  ? '${(pct * 100).toStringAsFixed(0)}% of your overall budget'
                                  : 'Monthly recurring cost',
                              style: AppTextStyles.bodySm(
                                  color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Text(formatCurrency(subsTotal, currencyCode),
                          style: AppTextStyles.titleMd(
                              color: colors.primary)),
                    ],
                  ),
                );
              }

              final budget = budgets[budgetIndex];
              final cat = budget.categoryId != null
                  ? ref
                      .watch(categoryProvider.notifier)
                      .byId(budget.categoryId!)
                  : null;
              final catName = cat?.name ?? 'Overall (All Categories)';
              final catIcon = cat?.icon ?? Icons.all_inclusive;
              final catColor = cat?.color ?? colors.primary;

              // Compute actual spending for this budget
              final spent = Money.sum(
                expenses
                    .where((e) =>
                        budget.categoryId == null ||
                        e.categoryId == budget.categoryId)
                    .map((e) => e.amount),
              );
              final progress = budget.amount.isPositive
                  ? spent.ratioTo(budget.amount).clamp(0.0, 1.0)
                  : 0.0;
              final percent = budget.amount.isPositive
                  ? (spent.ratioTo(budget.amount) * 100).round()
                  : 0;
              final remaining = budget.amount - spent;

              // Color stages: Teal (<70%), Amber (70-90%), Coral (>90%)
              final progressColor = percent > 90
                  ? colors.error
                  : percent >= 70
                      ? Colors.amber
                      : colors.secondaryContainer;

              return Dismissible(
                key: ValueKey(budget.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: colors.error,
                    borderRadius: AppRadius.lgAll,
                  ),
                  child: Icon(Icons.delete_outline, color: colors.onError),
                ),
                confirmDismiss: (_) async {
                  return await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Budget'),
                      content: const Text(
                          'Are you sure you want to delete this budget?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text('Delete',
                              style: TextStyle(color: colors.error)),
                        ),
                      ],
                    ),
                  );
                },
                onDismissed: (_) async {
                  try {
                    await ref
                        .read(budgetRepositoryProvider)
                        .deleteBudget(budget.id);
                    ref.invalidate(monthlyBudgetsProvider);
                    ref.invalidate(homeBudgetsProvider);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Budget deleted')),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  }
                },
                child: InkWell(
                  onTap: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.editBudget, extra: budget);
                  },
                  borderRadius: AppRadius.lgAll,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: AppRadius.lgAll,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: catColor.withValues(alpha: 0.12),
                                borderRadius: AppRadius.mdAll,
                              ),
                              child: Icon(catIcon, color: catColor, size: 20),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(catName,
                                            style: AppTextStyles.titleMd(
                                                color: colors.onSurface)),
                                      ),
                                      if (budget.categoryId == null &&
                                          subsTotal.isPositive) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.primaryContainer
                                                .withValues(alpha: 0.14),
                                            borderRadius: AppRadius.pill,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.subscriptions_rounded,
                                                size: 13,
                                                color: colors.primary,
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                'Auto',
                                                style: AppTextStyles.labelCaps(
                                                  color: colors.primary,
                                                ).copyWith(fontSize: 10),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Spent ${formatCurrency(spent, currencyCode)} of ${formatCurrency(budget.amount, currencyCode)} ($percent%)',
                                    style: AppTextStyles.bodySm(
                                        color: colors.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  formatCurrency(budget.amount, currencyCode),
                                  style: AppTextStyles.titleMd(
                                          color: colors.onSurface)
                                      .copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  !remaining.isNegative
                                      ? '${formatCurrency(remaining, currencyCode)} left'
                                      : '${formatCurrency(remaining.abs(), currencyCode)} over',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: progressColor,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),

                        // Multi-stage progress bar
                        ClipRRect(
                          borderRadius: AppRadius.pill,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: progress),
                            duration: AppMotion.of(context, AppMotion.counter),
                            curve: AppMotion.curveOf(
                              context,
                              AppMotion.standard,
                            ),
                            builder: (context, animatedProgress, _) =>
                                LinearProgressIndicator(
                              value: animatedProgress,
                              minHeight: 6,
                              backgroundColor: colors.surfaceContainerHighest,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(progressColor),
                            ),
                          ),
                        ),
                        Builder(
                          builder: (_) {
                            final pace = computeBudgetPaceProjection(
                              spent: spent,
                              budget: budget.amount,
                              month: month,
                            );
                            if (pace == null || !pace.dailyRate.isPositive) {
                              return const SizedBox.shrink();
                            }
                            final Color paceColor;
                            final String paceLabel;
                            if (pace.isOverBudget) {
                              paceColor = colors.error;
                              paceLabel =
                                  'Pace ${formatCurrency(pace.dailyRate, currencyCode)}/day • Limit exceeded';
                            } else if (pace.willExceed &&
                                pace.estimatedDaysUntilExhausted != null) {
                              paceColor = Colors.amber;
                              final daysLeft =
                                  pace.estimatedDaysUntilExhausted!.ceil();
                              paceLabel =
                                  'At ${formatCurrency(pace.dailyRate, currencyCode)}/day pace, runs out in ~$daysLeft day${daysLeft == 1 ? '' : 's'}';
                            } else {
                              paceColor = colors.secondaryContainer;
                              paceLabel =
                                  'On track • Safe ${formatCurrency(pace.safeDailyAllowance, currencyCode)}/day (${pace.daysRemaining}d left)';
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  Icon(Icons.speed_rounded,
                                      size: 13, color: paceColor),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      paceLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: paceColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
        loading: () => const ListShimmer(),
        error: (e, _) => AppErrorView(
          message: 'Unable to load budgets.',
          onRetry: () {
            ref.invalidate(monthlyBudgetsProvider);
            ref.invalidate(analyticsMonthlyExpensesProvider);
          },
        ),
      ),
    );
  }
}
