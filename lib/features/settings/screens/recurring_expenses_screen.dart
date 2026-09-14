import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../categories/providers/category_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/providers/currency_provider.dart';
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
        onPressed: () => context.push(AppRoutes.addRecurringExpense),
        backgroundColor: context.appColors.primaryContainer,
        child: Icon(Icons.add_rounded, color: context.appColors.onPrimaryContainer),
      ),
      body: expensesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e', style: AppTextStyles.bodySm(color: context.appColors.error))),
        data: (expenses) {
          if (expenses.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.repeat_rounded, size: 64, color: context.appColors.onSurfaceVariant.withValues(alpha: 0.5)),
                  const SizedBox(height: AppSpacing.md),
                  Text('No recurring expenses', style: AppTextStyles.titleMd(color: context.appColors.onSurfaceVariant)),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: expenses.length,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) {
              final expense = expenses[index];
              return _RecurringExpenseCard(expense: expense, ref: ref, currencyCode: currencyCode);
            },
          );
        },
      ),
    );
  }
}

class _RecurringExpenseCard extends StatelessWidget {
  final RecurringExpense expense;
  final WidgetRef ref;
  final String currencyCode;

  const _RecurringExpenseCard({required this.expense, required this.ref, required this.currencyCode});

  Future<void> _delete(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: Text('Delete?', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
        content: Text('Delete "${expense.name}"?', style: AppTextStyles.bodyLg(color: context.appColors.onSurfaceVariant)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: AppTextStyles.labelCaps(color: context.appColors.primary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.appColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: AppTextStyles.labelCaps(color: context.appColors.onError)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!context.mounted) return;
      try {
        await ref.read(recurringExpenseRepositoryProvider).delete(expense.id);
        ref.invalidate(recurringExpensesProvider);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = expense.categoryId != null ? ref.watch(categoryProvider.notifier).byId(expense.categoryId!) : null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cat?.color.withValues(alpha: 0.2) ?? context.appColors.primaryContainer.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(cat?.icon ?? Icons.category_rounded, color: cat?.color ?? context.appColors.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(expense.name, style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                Text(
                  '${expense.frequency} • Next: ${DateFormat('MMM d, yyyy').format(expense.nextDate)}',
                  style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Text(formatCurrency(expense.amount, currencyCode), style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
          IconButton(
            tooltip: 'Delete recurring expense',
            icon: Icon(Icons.delete_outline_rounded, color: context.appColors.error),
            onPressed: () => _delete(context),
          ),
        ],
      ),
    );
  }
}
