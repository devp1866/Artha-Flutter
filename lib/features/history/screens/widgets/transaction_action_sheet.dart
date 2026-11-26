import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/providers/currency_provider.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/services/app_haptics.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../categories/providers/category_provider.dart';
import '../../../expenses/models/expense.dart';
import '../../../expenses/providers/expense_provider.dart';

/// Contextual bottom action sheet presented on long-press of any transaction card.
class TransactionActionSheet extends ConsumerWidget {
  final Expense expense;
  final VoidCallback? onSelectMultiple;

  const TransactionActionSheet({
    super.key,
    required this.expense,
    this.onSelectMultiple,
  });

  static Future<void> show(
    BuildContext context,
    Expense expense, {
    VoidCallback? onSelectMultiple,
  }) {
    AppHaptics.mediumImpact();
    return showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => TransactionActionSheet(
        expense: expense,
        onSelectMultiple: onSelectMultiple,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final currency = ref.watch(currencyProvider);
    final category = ref.watch(categoryProvider.notifier).byId(expense.categoryId);

    final dateFormatted = DateFormat('EEE, d MMM yyyy').format(expense.date);
    final formattedAmount = formatCurrency(expense.amount, currency);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.outlineVariant.withValues(alpha: 0.4),
                  borderRadius: AppRadius.pill,
                ),
              ),
            ),

            // Transaction Header Preview Card
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppRadius.mdValue),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: category.color.withValues(alpha: 0.18),
                    ),
                    child: Icon(category.icon, color: category.color, size: 22),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          expense.note?.isNotEmpty == true
                              ? expense.note!
                              : category.name,
                          style: AppTextStyles.titleSm(color: colors.onSurface),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${category.name} • $dateFormatted',
                          style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    formattedAmount,
                    style: AppTextStyles.dataMonoHeadline(color: colors.onSurface),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // Action Items
            _ActionTile(
              icon: Icons.edit_outlined,
              label: 'Edit Transaction',
              subtitle: 'Modify amount, note, date or category',
              onTap: () {
                Navigator.pop(context);
                context.push(AppRoutes.addExpense, extra: expense);
              },
            ),
            _ActionTile(
              icon: Icons.copy_rounded,
              label: 'Duplicate Expense',
              subtitle: 'Log a new expense with the same details for today',
              onTap: () async {
                Navigator.pop(context);
                AppHaptics.selectionClick();
                final newExpense = Expense(
                  id: '',
                  userId: expense.userId,
                  amount: expense.amount,
                  categoryId: expense.categoryId,
                  date: DateTime.now(),
                  note: expense.note,
                  createdAt: DateTime.now(),
                  tags: expense.tags,
                );
                await ref.read(expenseRepositoryProvider).insert(newExpense);
                ref.invalidate(monthlyExpensesProvider);
                ref.invalidate(allExpensesProvider);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Duplicated "${expense.note ?? category.name}" for today.'),
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
            ),
            _ActionTile(
              icon: Icons.group_outlined,
              label: 'Split in Personal Ledger',
              subtitle: 'Split or record share with a contact',
              onTap: () {
                Navigator.pop(context);
                context.push(AppRoutes.ledgerAddEntry);
              },
            ),
            if (onSelectMultiple != null)
              _ActionTile(
                icon: Icons.checklist_rounded,
                label: 'Select Multiple',
                subtitle: 'Bulk change category, tags, or delete',
                onTap: () {
                  Navigator.pop(context);
                  onSelectMultiple!();
                },
              ),
            _ActionTile(
              icon: Icons.delete_outline_rounded,
              label: 'Delete Transaction',
              subtitle: 'Permanently remove this entry',
              iconColor: colors.error,
              textColor: colors.error,
              onTap: () async {
                Navigator.pop(context);
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: colors.surfaceContainerHigh,
                    title: const Text('Delete Expense?'),
                    content: Text(
                      'Are you sure you want to delete this expense of $formattedAmount?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: colors.error),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );

                if (confirmed == true) {
                  AppHaptics.warning();
                  await ref
                      .read(expenseRepositoryProvider)
                      .delete(expense.id, userId: expense.userId);
                  ref.invalidate(monthlyExpensesProvider);
                  ref.invalidate(allExpensesProvider);
                }
              },
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? textColor;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.iconColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: (iconColor ?? colors.onSurfaceVariant).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.smValue),
        ),
        child: Icon(icon, color: iconColor ?? colors.onSurface, size: 20),
      ),
      title: Text(label,
          style: AppTextStyles.bodyMd(color: textColor ?? colors.onSurface)),
      subtitle: Text(subtitle,
          style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant)),
      onTap: () {
        AppHaptics.selectionClick();
        onTap();
      },
    );
  }
}
