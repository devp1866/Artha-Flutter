import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/app_haptics.dart';
import 'package:intl/intl.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../categories/providers/category_provider.dart';
import '../providers/budget_provider.dart';
import '../../subscriptions/providers/subscription_provider.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final month = ref.watch(analyticsMonthProvider);
    final monthLabel = DateFormat('MMMM yyyy').format(month);
    final budgetsAsync = ref.watch(monthlyBudgetsProvider);
    final currencyCode = ref.watch(currencyProvider);
    final subsTotal = (ref.watch(subscriptionsProvider).valueOrNull ?? [])
        .where((s) => s.isActive)
        .fold<double>(0, (sum, s) => sum + s.monthlyCost);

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
            return EmptyStateWidget(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No budgets set',
              subtitle: 'Create one to track your spending.',
              ctaLabel: 'Create Budget',
              onCta: () => context.push(AppRoutes.addBudget),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: budgets.length + (subsTotal > 0 ? 1 : 0),
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, i) {
              if (i == budgets.length) {
                final overall = budgets.where((b) => b.categoryId == null).firstOrNull;
                final pct = overall != null && overall.amount > 0 ? subsTotal / overall.amount : null;
                return Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: AppRadius.smAll,
                        ),
                        child: Icon(Icons.subscriptions_rounded, color: colors.primary),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Subscriptions', style: AppTextStyles.titleMd(color: colors.onSurface)),
                            const SizedBox(height: 2),
                            Text(
                              pct != null
                                  ? '${(pct * 100).toStringAsFixed(0)}% of your overall budget'
                                  : 'Monthly recurring cost',
                              style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Text(formatCurrency(subsTotal, currencyCode), style: AppTextStyles.titleMd(color: colors.primary)),
                    ],
                  ),
                );
              }
              final budget = budgets[i];
              final cat = budget.categoryId != null 
                  ? ref.watch(categoryProvider.notifier).byId(budget.categoryId!)
                  : null;
              final catName = cat?.name ?? 'Overall (All Categories)';
              final catIcon = cat?.icon ?? Icons.all_inclusive;
              final catColor = cat?.color ?? colors.primary;

              return Dismissible(
                key: ValueKey(budget.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: colors.error,
                    borderRadius: AppRadius.mdAll,
                  ),
                  child: Icon(Icons.delete_outline, color: colors.onError),
                ),
                confirmDismiss: (_) async {
                  return await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Budget'),
                      content: const Text('Are you sure you want to delete this budget?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text('Delete', style: TextStyle(color: colors.error)),
                        ),
                      ],
                    ),
                  );
                },
                onDismissed: (_) async {
                  try {
                    await ref.read(budgetRepositoryProvider).deleteBudget(budget.id);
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
                  borderRadius: AppRadius.mdAll,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: AppRadius.mdAll,
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.12),
                            borderRadius: AppRadius.smAll,
                          ),
                          child: Icon(catIcon, color: catColor),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(child: Text(catName, style: AppTextStyles.titleMd(color: colors.onSurface))),
                                  if (budget.categoryId == null && subsTotal > 0) ...[
                                    const SizedBox(width: 6),
                                    Text('📱 Auto', style: AppTextStyles.bodySm(color: colors.onSurfaceVariant)),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(DateFormat('MMMM yyyy').format(DateTime(budget.year, budget.month)), style: AppTextStyles.bodySm(color: colors.onSurfaceVariant)),
                            ],
                          ),
                        ),
                        Text(
                          formatCurrency(budget.amount, currencyCode),
                          style: AppTextStyles.titleMd(color: colors.primary),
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
          onRetry: () => ref.invalidate(monthlyBudgetsProvider),
        ),
      ),
    );
  }
}
