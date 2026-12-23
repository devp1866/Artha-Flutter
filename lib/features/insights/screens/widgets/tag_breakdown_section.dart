import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/providers/currency_provider.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/services/app_haptics.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/money.dart';
import '../../../expenses/models/expense.dart';
import '../../../history/providers/history_paginated_provider.dart';

/// Bar chart of the top 5 tags by total spend for the selected month.
/// Tapping a bar opens History filtered by that tag.
class TagBreakdownSection extends ConsumerWidget {
  final List<Expense> expenses;

  const TagBreakdownSection({super.key, required this.expenses});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);

    final totals = <String, Money>{};
    final names = <String, String>{};
    for (final e in expenses) {
      for (final t in e.tags) {
        totals[t.id] = (totals[t.id] ?? Money.zero) + e.amount;
        names[t.id] = t.name;
      }
    }
    final top = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top5 = top.take(5).toList();
    final maxVal = top5.isEmpty ? Money.one : top5.first.value;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Top Tags', style: AppTextStyles.titleMd(color: colors.onSurface)),
          const SizedBox(height: 2),
          Text('Tap a tag to see its transactions',
              style: AppTextStyles.bodySm(color: colors.onSurfaceVariant)),
          const SizedBox(height: AppSpacing.md),
          if (top5.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Center(
                child: Text('No tagged expenses this month',
                    style: AppTextStyles.bodySm(color: colors.onSurfaceVariant)),
              ),
            )
          else
            ...top5.map((entry) {
              final fraction = entry.value.ratioTo(maxVal).clamp(0.0, 1.0);
              return InkWell(
                borderRadius: AppRadius.smAll,
                onTap: () {
                  AppHaptics.lightImpact();
                  ref
                      .read(historyFiltersProvider.notifier)
                      .update((f) => f.copyWith(tagIds: [entry.key]));
                  context.go(AppRoutes.history);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text('#${names[entry.key]}',
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodyLg(color: colors.onSurface)),
                          ),
                          Text(formatCurrency(entry.value, currencyCode),
                              style: AppTextStyles.bodyLg(color: colors.onSurface)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: fraction,
                          minHeight: 8,
                          backgroundColor: colors.outlineVariant.withValues(alpha: 0.3),
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
