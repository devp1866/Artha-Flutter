import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../settings/providers/upcoming_bills_provider.dart';

class DueBillsBanner extends ConsumerWidget {
  const DueBillsBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billsAsync = ref.watch(upcomingBillsProvider);
    final currencyCode = ref.watch(currencyProvider);

    final animDuration = AppMotion.of(context, AppMotion.medium);
    final animCurve = AppMotion.curveOf(context, AppMotion.standard);

    return AnimatedSize(
      duration: animDuration,
      curve: animCurve,
      child: AnimatedSwitcher(
        duration: animDuration,
        child: billsAsync.when(
          data: (bills) {
            if (bills.isEmpty) {
              return const SizedBox.shrink(key: ValueKey('bills_empty'));
            }
            final bill = bills.first; // Show the most urgent bill

            final isOverdue = bill.isOverdue;
            final isToday = bill.isDueToday;
            final dueText = isOverdue
                ? 'OVERDUE'
                : (isToday ? 'DUE TODAY' : 'DUE IN ${bill.daysUntilDue} DAYS');

            final formattedAmount = formatCurrency(bill.amount, currencyCode);

            return Padding(
              key: ValueKey('bill_${bill.id}'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      context.appColors.surfaceContainerHigh,
                      context.appColors.surfaceContainerHighest,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: AppRadius.lgAll,
                  border: Border.all(
                    color: isOverdue
                        ? context.appColors.error.withValues(alpha: 0.6)
                        : (isToday
                            ? context.appColors.primary.withValues(alpha: 0.5)
                            : context.appColors.cardBorder),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isOverdue
                                ? context.appColors.error.withValues(alpha: 0.15)
                                : context.appColors.primary
                                    .withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isOverdue
                                ? Icons.warning_amber_rounded
                                : Icons.event_repeat_rounded,
                            size: 20,
                            color: isOverdue
                                ? context.appColors.error
                                : context.appColors.primary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    dueText,
                                    style: AppTextStyles.labelCaps(
                                      color: isOverdue
                                          ? context.appColors.error
                                          : context.appColors.primary,
                                    ).copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  if (bills.length > 1) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: context
                                            .appColors.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '+${bills.length - 1} more',
                                        style: AppTextStyles.labelCaps(
                                          color: context
                                              .appColors.onSurfaceVariant,
                                        ).copyWith(fontSize: 9),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                bill.name,
                                style: AppTextStyles.titleMd(
                                  color: context.appColors.onSurface,
                                ).copyWith(fontWeight: FontWeight.w600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          formattedAmount,
                          style: AppTextStyles.titleMd(
                            color: context.appColors.onSurface,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () {
                            AppHaptics.lightImpact();
                            ref
                                .read(upcomingBillsProvider.notifier)
                                .snoozeBill(bill.id);
                          },
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: context.appColors.onSurfaceVariant,
                          ),
                          child: const Text('Snooze'),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        FilledButton.icon(
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: const Text('Log Expense'),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: context.appColors.primaryContainer,
                            foregroundColor:
                                context.appColors.onPrimaryContainer,
                          ),
                          onPressed: () async {
                            AppHaptics.mediumImpact();
                            await ref
                                .read(upcomingBillsProvider.notifier)
                                .logBill(bill);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      'Logged ${bill.name} ($formattedAmount)'),
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 3),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
          loading: () => const SizedBox.shrink(key: ValueKey('bills_loading')),
          error: (_, __) => const SizedBox.shrink(key: ValueKey('bills_error')),
        ),
      ),
    );
  }
}
