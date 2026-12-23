part of 'person_detail_screen.dart';

class _EntryRow extends StatelessWidget {
  final LedgerEntry entry;
  final String currencyCode;
  final Color positiveColor;
  final Color negativeColor;
  final VoidCallback onSettle;
  final VoidCallback onDelete;
  final VoidCallback? onTap;

  const _EntryRow({
    required this.entry,
    required this.currencyCode,
    required this.positiveColor,
    required this.negativeColor,
    required this.onSettle,
    required this.onDelete,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isPositive = entry.direction == LedgerDirection.owedToMe;
    final isSettled = entry.isSettled;
    final directionColor = isSettled
        ? colors.outline
        : (isPositive ? positiveColor : negativeColor);

    return InkWell(
      onTap: onTap,
      onLongPress: onSettle,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 4,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color:
                    directionColor.withValues(alpha: isSettled ? 0.08 : 0.16),
                borderRadius: AppRadius.mdAll,
                border: Border.all(
                  color:
                      directionColor.withValues(alpha: isSettled ? 0.2 : 0.4),
                  width: 1.2,
                ),
              ),
              child: Icon(
                isSettled
                    ? Icons.check_circle_outline_rounded
                    : isPositive
                        ? Icons.arrow_outward_rounded
                        : Icons.arrow_downward_rounded,
                color: directionColor,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.note != null && entry.note!.isNotEmpty
                        ? entry.note!
                        : (isPositive ? 'You gave' : 'You received'),
                    style: AppTextStyles.bodyLg(
                      color: isSettled
                          ? colors.onSurfaceVariant
                          : colors.onSurface,
                    ).copyWith(
                      fontWeight: FontWeight.w600,
                      decoration: isSettled
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: colors.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('dd MMM, yyyy').format(entry.date),
                    style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isPositive ? '+' : '-'}${formatCurrency(entry.amount, currencyCode)}',
                  style: AppTextStyles.dataMono(color: directionColor).copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                InkWell(
                  onTap: onSettle,
                  borderRadius: AppRadius.pill,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isSettled
                          ? colors.surfaceContainer
                          : colors.surfaceContainerHighest,
                      borderRadius: AppRadius.pill,
                      border: Border.all(
                        color: isSettled
                            ? colors.outlineVariant
                            : colors.cardBorder,
                      ),
                    ),
                    child: Text(
                      isSettled ? '✓ Settled' : 'Unsettled',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isSettled
                            ? colors.outline
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_outlined, size: 48, color: colors.outline),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No entries in this view',
              style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Text(
              'Tap "+ Add Entry" to record a new transaction.',
              style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const _QuickActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final itemColor = color ?? colors.onSurface;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadius.pill,
        onTap: () {
          AppHaptics.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: AppRadius.pill,
            border: Border.all(
              color: color != null
                  ? color!.withValues(alpha: 0.35)
                  : colors.cardBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: itemColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: AppTextStyles.bodySm(color: itemColor)
                    .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
