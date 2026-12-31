import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../../categories/providers/category_provider.dart';
import '../models/recurring_expense.dart';
import '../providers/recurring_expense_provider.dart';

class RecurringExpensesScreen extends ConsumerWidget {
  const RecurringExpensesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = ref.watch(recurringExpensesProvider);
    final currencyCode = ref.watch(currencyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recurring Expenses'),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          AppHaptics.mediumImpact();
          context.push(AppRoutes.addRecurringExpense);
        },
        shape: const CircleBorder(),
        tooltip: 'Add Recurring Expense',
        backgroundColor: context.appColors.primaryContainer,
        child: Icon(
          Icons.add_rounded,
          color: context.appColors.onPrimaryContainer,
        ),
      ),
      body: SmoothStateSwitcher(
        alignment: Alignment.topCenter,
        child: expensesAsync.when(
          loading: () => const ListShimmer(key: ValueKey('rec_loading')),
          error: (e, _) => AppErrorView(
            key: const ValueKey('rec_error'),
            message: 'Unable to load recurring expenses.',
            onRetry: () => ref.invalidate(recurringExpensesProvider),
          ),
          data: (expenses) {
            if (expenses.isEmpty) {
              return EmptyStateWidget(
                key: const ValueKey('rec_empty'),
                icon: Icons.repeat_rounded,
                title: 'No recurring expenses',
                subtitle: 'Add rent, bills or EMIs to auto-log them.',
                ctaLabel: 'Add Recurring',
                onCta: () => context.push(AppRoutes.addRecurringExpense),
              );
            }

            final active = expenses.where((e) => e.isActive).toList();
            final paused = expenses.where((e) => !e.isActive).toList();
            final ordered = [...active, ...paused];

            return ListView.separated(
              key: const ValueKey('rec_data'),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              96,
            ),
            itemCount: ordered.length,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) {
              final expense = ordered[index];
              return _RecurringExpenseCard(
                expense: expense,
                ref: ref,
                currencyCode: currencyCode,
              );
            },
          );
        },
      ),
      ),
    );
  }
}

class _RecurringExpenseCard extends StatelessWidget {
  final RecurringExpense expense;
  final WidgetRef ref;
  final String currencyCode;

  const _RecurringExpenseCard({
    required this.expense,
    required this.ref,
    required this.currencyCode,
  });

  Future<void> _toggleActive(BuildContext context) async {
    AppHaptics.selectionClick();
    try {
      await ref.read(recurringExpenseRepositoryProvider).toggleActive(expense);
      ref.invalidate(recurringExpensesProvider);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to update schedule: $e')),
      );
    }
  }

  Future<void> _delete(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: Text(
          'Delete?',
          style: AppTextStyles.titleMd(color: context.appColors.onSurface),
        ),
        content: Text(
          'Delete "${expense.name}"?',
          style: AppTextStyles.bodyLg(color: context.appColors.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: AppTextStyles.labelCaps(color: context.appColors.primary),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.appColors.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Delete',
              style: AppTextStyles.labelCaps(color: context.appColors.onError),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      AppHaptics.heavyImpact();
      if (!context.mounted) return;
      try {
        final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
        await ref
            .read(recurringExpenseRepositoryProvider)
            .delete(expense.id, userId: userId);
        ref.invalidate(recurringExpensesProvider);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final cat = expense.categoryId != null
        ? ref.watch(categoryProvider.notifier).byId(expense.categoryId!)
        : null;
    final isPaused = !expense.isActive;

    return InkWell(
      borderRadius: AppRadius.lgAll,
      onTap: () {
        AppHaptics.lightImpact();
        context.push(AppRoutes.addRecurringExpense, extra: expense);
      },
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color:
              isPaused ? colors.surfaceContainerLowest : colors.surfaceContainer,
          borderRadius: AppRadius.lgAll,
          border: Border.all(
            color: isPaused
                ? colors.outlineVariant.withValues(alpha: 0.4)
                : colors.cardBorder,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isPaused
                    ? colors.surfaceVariant.withValues(alpha: 0.3)
                    : (cat?.color.withValues(alpha: 0.2) ??
                        colors.primaryContainer.withValues(alpha: 0.2)),
                shape: BoxShape.circle,
              ),
              child: Icon(
                cat?.icon ?? Icons.repeat_rounded,
                color: isPaused
                    ? colors.outline
                    : (cat?.color ?? colors.primary),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          expense.name,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.titleMd(
                            color: isPaused
                                ? colors.onSurfaceVariant
                                : colors.onSurface,
                          ),
                        ),
                      ),
                      if (isPaused) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.outlineVariant.withValues(alpha: 0.25),
                            borderRadius: AppRadius.smAll,
                          ),
                          child: Text(
                            'Paused',
                            style: AppTextStyles.labelCaps(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${expense.frequency} • Next: ${DateFormat('MMM d, yyyy').format(expense.nextDate)}',
                    style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatCurrency(expense.amount, currencyCode),
                  style: AppTextStyles.titleMd(
                    color:
                        isPaused ? colors.onSurfaceVariant : colors.onSurface,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: expense.isActive,
                      onChanged: (_) => _toggleActive(context),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    IconButton(
                      tooltip: 'Delete recurring expense',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: colors.error,
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _delete(context),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
