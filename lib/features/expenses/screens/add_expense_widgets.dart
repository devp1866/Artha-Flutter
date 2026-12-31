part of 'add_expense_screen.dart';

class _CategoryGrid extends ConsumerWidget {
  final String selected;
  final bool isAutoSuggested;
  final ValueChanged<String> onSelect;

  const _CategoryGrid({
    required this.selected,
    required this.onSelect,
    this.isAutoSuggested = false,
  });

  List<AppCategory> _sortCategoriesContextually(List<AppCategory> list) {
    final hour = DateTime.now().hour;
    final List<String> priorityOrder;
    if (hour >= 5 && hour < 12) {
      priorityOrder = [
        'food',
        'groceries',
        'transport',
        'bills',
        'health',
        'shopping',
        'entertainment',
        'other',
      ];
    } else if (hour >= 12 && hour < 17) {
      priorityOrder = [
        'food',
        'groceries',
        'shopping',
        'bills',
        'transport',
        'entertainment',
        'health',
        'other',
      ];
    } else {
      priorityOrder = [
        'food',
        'entertainment',
        'shopping',
        'transport',
        'groceries',
        'health',
        'bills',
        'other',
      ];
    }

    final sorted = List<AppCategory>.from(list);
    sorted.sort((a, b) {
      final indexA = priorityOrder.indexOf(a.id);
      final indexB = priorityOrder.indexOf(b.id);
      final rankA = indexA == -1 ? 99 : indexA;
      final rankB = indexB == -1 ? 99 : indexB;
      return rankA.compareTo(rankB);
    });
    return sorted;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rawCategories = ref.watch(categoryProvider);
    final categories = _sortCategoriesContextually(rawCategories);

    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'CATEGORY',
                style: AppTextStyles.labelCaps(
                  color: context.appColors.onSurfaceVariant,
                ),
              ),
              if (isAutoSuggested)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: context.appColors.primaryContainer
                        .withValues(alpha: 0.3),
                    borderRadius: AppRadius.smAll,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 14,
                        color: context.appColors.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Auto-suggested',
                        style: AppTextStyles.labelCaps(
                          color: context.appColors.primary,
                        ).copyWith(fontSize: 10),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: AppSpacing.sm,
              crossAxisSpacing: AppSpacing.sm,
              childAspectRatio: 0.85,
            ),
            itemCount: categories.length,
            itemBuilder: (context, i) {
              final cat = categories[i];
              final isSelected = cat.id == selected;
              return _CategoryButton(
                cat: cat,
                isSelected: isSelected,
                onTap: () {
                  AppHaptics.lightImpact();
                  onSelect(cat.id);
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CategoryButton extends StatelessWidget {
  final AppCategory cat;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryButton({
    required this.cat,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          curve: AppMotion.curveOf(context, AppMotion.standard),
          decoration: BoxDecoration(
          color: isSelected
              ? context.appColors.primaryContainer
              : Colors.transparent,
          borderRadius: AppRadius.mdAll,
          border: Border.all(
            color: isSelected
                ? context.appColors.primaryContainer
                : context.appColors.outlineVariant.withValues(alpha: 0.30),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: cat.color.withValues(alpha: 0.35),
                    blurRadius: 10,
                    spreadRadius: 1,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? context.appColors.onPrimaryContainer
                        .withValues(alpha: 0.15)
                    : context.appColors.surfaceContainerHigh,
              ),
              child: Icon(
                cat.icon,
                size: 22,
                color: isSelected
                    ? context.appColors.onPrimaryContainer
                    : cat.color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              cat.name,
              style: AppTextStyles.labelCaps(
                color: isSelected
                    ? context.appColors.onPrimaryContainer
                    : context.appColors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _ClipboardAlertPill extends StatelessWidget {
  final ParsedTransactionAlert alert;
  final String currencyCode;
  final VoidCallback onApply;
  final VoidCallback onDismiss;

  const _ClipboardAlertPill({
    required this.alert,
    required this.currencyCode,
    required this.onApply,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final amountText = formatCurrency(alert.amount, currencyCode);
    final subtitle = (alert.note != null && alert.note!.isNotEmpty)
        ? '$amountText • ${alert.note}'
        : amountText;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: c.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: c.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              alert.isBankAlert
                  ? Icons.account_balance_wallet_rounded
                  : Icons.content_paste_go_rounded,
              size: 16,
              color: c.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  alert.isBankAlert
                      ? 'Detected payment alert'
                      : 'Detected expense snippet',
                  style: AppTextStyles.labelCaps(color: c.primary),
                ),
                Text(
                  subtitle,
                  style: AppTextStyles.bodySm(color: c.onSurface),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          TextButton(
            onPressed: onApply,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Apply'),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(
              Icons.close_rounded,
              size: 16,
              color: c.onSurfaceVariant,
            ),
            tooltip: 'Dismiss',
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}
