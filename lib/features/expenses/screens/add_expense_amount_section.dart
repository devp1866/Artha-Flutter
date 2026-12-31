part of 'add_expense_screen.dart';

class _AmountSection extends ConsumerWidget {
  final TextEditingController controller;
  final DateTime selectedDate;
  final VoidCallback onDateTap;

  const _AmountSection({
    required this.controller,
    required this.selectedDate,
    required this.onDateTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(currencyProvider);
    final currencySymbol = getCurrencySymbol(currencyCode);
    final dateLabel = DateFormat('EEE, MMM d').format(selectedDate);
    final isToday = DateFormat('yyyy-MM-dd').format(selectedDate) ==
        DateFormat('yyyy-MM-dd').format(DateTime.now());

    return Column(
      children: [
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              currencySymbol,
              style: AppTextStyles.headlineLg(
                color: context.appColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 4),
            IntrinsicWidth(
              child: TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: false,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.,+\-*/×÷ ]')),
                ],
                style: AppTextStyles.dataMonoHero(
                  color: context.appColors.onSurface,
                ),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  hintText: '0.00',
                  hintStyle: AppTextStyles.dataMonoHero(
                    color: context.appColors.outlineVariant,
                  ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  constraints: const BoxConstraints(minWidth: 120),
                ),
              ),
            ),
          ],
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.fast),
          curve: AppMotion.curveOf(context, AppMotion.standard),
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final text = value.text.trim();
              final containsOp = text.contains(RegExp(r'[+\-*/×÷]'));
              if (!containsOp) return const SizedBox(height: AppSpacing.xs);
              final result = MathEvaluator.evaluateMoney(text);
              if (result == null) return const SizedBox(height: AppSpacing.xs);

              return Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: PressScale(
                  child: GestureDetector(
                    onTap: () {
                      AppHaptics.lightImpact();
                      controller.text = result.toInputString();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.appColors.primaryContainer
                            .withValues(alpha: 0.15),
                        borderRadius: AppRadius.pill,
                        border: Border.all(
                          color: context.appColors.primaryContainer
                              .withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.functions_rounded,
                            size: 14,
                            color: context.appColors.primaryContainer,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '= ${formatCurrency(result, currencyCode)}',
                            style: AppTextStyles.dataMono(
                              color: context.appColors.primaryContainer,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '(tap to apply)',
                            style: AppTextStyles.labelCaps(
                              color: context.appColors.onSurfaceVariant
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PressScale(
              child: InkWell(
                borderRadius: AppRadius.pill,
                onTap: () {
                  AppHaptics.lightImpact();
                  onDateTap();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceContainerHigh,
                    borderRadius: AppRadius.pill,
                    border: Border.all(color: context.appColors.cardBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 16,
                        color: context.appColors.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        isToday
                            ? 'Today, ${DateFormat('MMM d').format(selectedDate)}'
                            : dateLabel,
                        style: AppTextStyles.bodySm(
                          color: context.appColors.onSurface,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_drop_down_rounded,
                        size: 18,
                        color: context.appColors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            PressScale(
              child: InkWell(
                borderRadius: AppRadius.pill,
                onTap: () {
                  AppHaptics.lightImpact();
                  FintechCalculatorSheet.show(
                    context: context,
                    initialValue: controller.text,
                    currencyCode: currencyCode,
                    onApply: (val) {
                      controller.text = val.toInputString();
                    },
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceContainerHigh,
                    borderRadius: AppRadius.pill,
                    border: Border.all(color: context.appColors.cardBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calculate_rounded,
                        size: 16,
                        color: context.appColors.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'Calculator',
                        style: AppTextStyles.bodySm(
                          color: context.appColors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm + 2),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [10, 50, 100, 500].map((amt) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: PressScale(
                    child: InkWell(
                      onTap: () {
                        AppHaptics.selectionClick();
                        final current =
                            Money.tryParse(controller.text) ?? Money.zero;
                        final total = current + Money.fromMajor(amt);
                        controller.text = total.toInputString();
                      },
                      borderRadius: AppRadius.pill,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: context.appColors.surfaceContainerHigh,
                          borderRadius: AppRadius.pill,
                          border:
                              Border.all(color: context.appColors.cardBorder),
                        ),
                        child: Text(
                          '+$amt',
                          style: AppTextStyles.labelCaps(
                            color: context.appColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }
}
