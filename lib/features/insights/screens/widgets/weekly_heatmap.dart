import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/currency_provider.dart';
import '../../../../core/providers/privacy_provider.dart';
import '../../../../core/services/app_haptics.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/info_tooltip_button.dart';
import '../../../expenses/models/expense.dart';

/// Computes the true average spend per calendar occurrence for each weekday
/// (1 = Monday .. 7 = Sunday) across [expenses] inside the active window.
Map<int, Money> computeAverageSpendByWeekday(
  List<Expense> expenses, {
  int? trailingMonths,
}) {
  final result = {for (var i = 1; i <= 7; i++) i: Money.zero};
  if (expenses.isEmpty) return result;

  final now = DateTime.now();
  final DateTime windowStart;
  if (trailingMonths != null) {
    windowStart = DateTime(now.year, now.month - trailingMonths + 1, 1);
  } else {
    final earliest = expenses.fold<DateTime>(
      expenses.first.date,
      (minD, e) => e.date.isBefore(minD) ? e.date : minD,
    );
    windowStart = DateTime(earliest.year, earliest.month, earliest.day);
  }
  final windowEnd = DateTime(now.year, now.month, now.day);

  final Map<int, Money> totalByDay = {for (var i = 1; i <= 7; i++) i: Money.zero};
  for (final exp in expenses) {
    final d = DateTime(exp.date.year, exp.date.month, exp.date.day);
    if (!d.isBefore(windowStart) && !d.isAfter(windowEnd)) {
      totalByDay[exp.date.weekday] =
          (totalByDay[exp.date.weekday] ?? Money.zero) + exp.amount;
    }
  }

  // Count actual calendar occurrences of each weekday in [windowStart..windowEnd]
  final Map<int, int> occurrencesByDay = {for (var i = 1; i <= 7; i++) i: 0};
  for (var d = windowStart;
      !d.isAfter(windowEnd);
      d = DateTime(d.year, d.month, d.day + 1)) {
    occurrencesByDay[d.weekday] = (occurrencesByDay[d.weekday] ?? 0) + 1;
  }

  for (int w = 1; w <= 7; w++) {
    final occ = occurrencesByDay[w] ?? 0;
    result[w] = occ > 0 ? totalByDay[w]!.divideByInt(occ) : Money.zero;
  }
  return result;
}

class WeeklyHeatmap extends ConsumerStatefulWidget {
  final List<Expense> expenses;

  const WeeklyHeatmap({super.key, required this.expenses});

  @override
  ConsumerState<WeeklyHeatmap> createState() => _WeeklyHeatmapState();
}

class _WeeklyHeatmapState extends ConsumerState<WeeklyHeatmap> {
  int? _trailingMonths = 3; // 3 = 3M, 6 = 6M, null = All

  @override
  Widget build(BuildContext context) {
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);
    final avgByDay = computeAverageSpendByWeekday(
      widget.expenses,
      trailingMonths: _trailingMonths,
    );

    final maxSpend = avgByDay.values.isEmpty
        ? Money.one
        : avgByDay.values.reduce((a, b) => a > b ? a : b);
    final safeMax = maxSpend.isZero ? Money.one : maxSpend;

    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const options = [(3, '3M'), (6, '6M'), (null, 'All')];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Weekly Avg Heatmap',
                        style: AppTextStyles.titleMd(
                            color: context.appColors.onSurface),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const InfoTooltipButton(
                      text:
                          'True daily average per day of the week across the selected window. Darker = higher average daily spend.',
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerHigh,
                  borderRadius: AppRadius.pill,
                  border: Border.all(color: context.appColors.cardBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: options.map((opt) {
                    final selected = _trailingMonths == opt.$1;
                    return GestureDetector(
                      onTap: () {
                        if (!selected) {
                          AppHaptics.selectionClick();
                          setState(() => _trailingMonths = opt.$1);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: selected
                              ? context.appColors.primaryContainer
                              : Colors.transparent,
                          borderRadius: AppRadius.pill,
                        ),
                        child: Text(
                          opt.$2,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected
                                ? context.appColors.onPrimaryContainer
                                : context.appColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(7, (index) {
              final weekday = index + 1;
              final avgSpend = avgByDay[weekday] ?? Money.zero;
              final intensity = avgSpend.ratioTo(safeMax).clamp(0.0, 1.0);

              final baseColor = context.appColors.primary;
              final cellColor = avgSpend.isZero
                  ? context.appColors.outlineVariant.withValues(alpha: 0.2)
                  : baseColor.withValues(alpha: 0.2 + (0.8 * intensity));

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4.0),
                  child: Tooltip(
                    message:
                        'Avg on ${days[index]}: ${formatCurrency(avgSpend, currencyCode, isMasked: isMasked)}',
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          height: 40,
                          decoration: BoxDecoration(
                            color: cellColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          days[index],
                          style: AppTextStyles.labelCaps(
                              color: context.appColors.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
