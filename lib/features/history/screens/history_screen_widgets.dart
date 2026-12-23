part of 'history_screen.dart';

class _MonthGroup {
  final String label;
  final List<Expense> expenses;
  final Money total;
  const _MonthGroup({
    required this.label,
    required this.expenses,
    required this.total,
  });
}

class _HistoryListItem {
  final bool isHeader;
  final bool isExpanded;
  final _MonthGroup? group;
  final Expense? expense;
  final bool isFirstInList;
  final bool isLastInGroup;

  _HistoryListItem({
    required this.isHeader,
    this.isExpanded = false,
    this.group,
    this.expense,
    this.isFirstInList = false,
    this.isLastInGroup = false,
  });
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.history_rounded,
            size: 56,
            color: context.appColors.outline,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'No history yet',
            style: AppTextStyles.titleMd(color: context.appColors.onSurface),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Your past expenses will appear here.',
            style: AppTextStyles.bodySm(
              color: context.appColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyFilterResults extends StatelessWidget {
  final HistoryFilters filters;
  final VoidCallback onReset;

  const _EmptyFilterResults({
    required this.filters,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    String title = 'No matches found';
    String subtitle = 'Try adjusting your search or filters.';
    String ctaLabel = 'Reset All Filters';
    IconData ctaIcon = Icons.refresh_rounded;

    if (filters.searchText.isNotEmpty) {
      title = 'No matches for "${filters.searchText}"';
      subtitle = 'Check the spelling or clear the search query.';
      ctaLabel = 'Clear Search';
      ctaIcon = Icons.clear_rounded;
    } else if (filters.categoryIds.isNotEmpty) {
      title = 'No category matches';
      subtitle = 'No transactions recorded under the selected category.';
      ctaLabel = 'Clear Category Filter';
      ctaIcon = Icons.filter_alt_off_rounded;
    } else if (filters.dateFilter != DateRangeFilterType.all) {
      title = 'No transactions in date range';
      subtitle = 'Try widening the selected date window.';
      ctaLabel = 'Reset Date Range';
      ctaIcon = Icons.date_range_outlined;
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.surfaceContainerHighest,
              ),
              child: Icon(
                Icons.search_off_rounded,
                size: 36,
                color: colors.outline,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              style: AppTextStyles.titleMd(color: colors.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle,
              style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.tonalIcon(
              onPressed: () {
                AppHaptics.selectionClick();
                onReset();
              },
              icon: Icon(ctaIcon, size: 18),
              label: Text(ctaLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _BulkActionBar extends StatelessWidget {
  final int count;
  final bool isBusy;
  final VoidCallback onChangeCategory;
  final VoidCallback onApplyTag;
  final VoidCallback onDelete;

  const _BulkActionBar({
    required this.count,
    required this.isBusy,
    required this.onChangeCategory,
    required this.onApplyTag,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      elevation: 10,
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: colors.primary.withValues(alpha: 0.28),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.14),
                borderRadius: AppRadius.pill,
              ),
              child: Text(
                '$count',
                style: AppTextStyles.labelCaps(color: colors.primary)
                    .copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _BulkBarButton(
                    icon: Icons.category_rounded,
                    label: 'Category',
                    onTap: isBusy ? null : onChangeCategory,
                  ),
                  _BulkBarButton(
                    icon: Icons.tag_rounded,
                    label: 'Tag',
                    onTap: isBusy ? null : onApplyTag,
                  ),
                  _BulkBarButton(
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete',
                    color: colors.error,
                    onTap: isBusy ? null : onDelete,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BulkBarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback? onTap;

  const _BulkBarButton({
    required this.icon,
    required this.label,
    this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.appColors.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.smAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: c),
            const SizedBox(width: 5),
            Text(
              label,
              style: AppTextStyles.bodySm(color: c).copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
