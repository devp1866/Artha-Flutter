part of 'history_screen.dart';

extension _HistoryScreenFilters on _HistoryScreenState {
  Widget _buildFiltersPanel(
    HistoryFilters filters,
    AsyncValue<List<dynamic>> allTagsAsync,
  ) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      color: context.appColors.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
            decoration: InputDecoration(
              hintText: 'Search notes, categories, #tags, or >500',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: filters.searchText.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchCtrl.clear();
                        _onSearchChanged('');
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChip(
                  label: 'All Time',
                  selected: filters.dateFilter == DateRangeFilterType.all,
                  onSelected: (val) {
                    if (val) _setDateFilter(DateRangeFilterType.all);
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                _FilterChip(
                  label: 'This Month',
                  selected: filters.dateFilter == DateRangeFilterType.thisMonth,
                  onSelected: (val) {
                    if (val) _setDateFilter(DateRangeFilterType.thisMonth);
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                _FilterChip(
                  label: 'Last Month',
                  selected: filters.dateFilter == DateRangeFilterType.lastMonth,
                  onSelected: (val) {
                    if (val) _setDateFilter(DateRangeFilterType.lastMonth);
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                _FilterChip(
                  label: 'Last 3 Months',
                  selected:
                      filters.dateFilter == DateRangeFilterType.last3Months,
                  onSelected: (val) {
                    if (val) _setDateFilter(DateRangeFilterType.last3Months);
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                _FilterChip(
                  label: 'Custom Range',
                  selected: filters.dateFilter == DateRangeFilterType.custom,
                  onSelected: (val) {
                    if (val) _pickCustomDate();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Icon(
                  Icons.sort_rounded,
                  size: 20,
                  color: context.appColors.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                _FilterChip(
                  label: 'Newest',
                  selected: filters.sortType == 0,
                  onSelected: (val) {
                    if (val) {
                      AppHaptics.selectionClick();
                      ref
                          .read(historyFiltersProvider.notifier)
                          .update((f) => f.copyWith(sortType: 0));
                    }
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                _FilterChip(
                  label: 'Oldest',
                  selected: filters.sortType == 1,
                  onSelected: (val) {
                    if (val) {
                      AppHaptics.selectionClick();
                      ref
                          .read(historyFiltersProvider.notifier)
                          .update((f) => f.copyWith(sortType: 1));
                    }
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                _FilterChip(
                  label: 'Price (High to Low)',
                  selected: filters.sortType == 2,
                  onSelected: (val) {
                    if (val) {
                      AppHaptics.selectionClick();
                      ref
                          .read(historyFiltersProvider.notifier)
                          .update((f) => f.copyWith(sortType: 2));
                    }
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                _FilterChip(
                  label: 'Price (Low to High)',
                  selected: filters.sortType == 3,
                  onSelected: (val) {
                    if (val) {
                      AppHaptics.selectionClick();
                      ref
                          .read(historyFiltersProvider.notifier)
                          .update((f) => f.copyWith(sortType: 3));
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ref.watch(categoryProvider).map((c) {
                final isSelected = filters.categoryIds.contains(c.id);
                return Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: FilterChip(
                    label: Text(c.name),
                    selected: isSelected,
                    onSelected: (_) => _toggleCategory(c.id),
                    backgroundColor: context.appColors.surfaceContainerLowest,
                    selectedColor: context.appColors.primaryContainer
                        .withValues(alpha: 0.3),
                    checkmarkColor: context.appColors.primary,
                    labelStyle: AppTextStyles.labelCaps(
                      color: isSelected
                          ? context.appColors.primary
                          : context.appColors.onSurfaceVariant,
                    ),
                    shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                    side: BorderSide(
                      color: isSelected
                          ? context.appColors.primary
                          : context.appColors.outlineVariant,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          allTagsAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (tags) {
              if (tags.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: tags.map((t) {
                        final isSelected = filters.tagIds.contains(t.id);
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: FilterChip(
                            label: Text('#${t.name}'),
                            selected: isSelected,
                            onSelected: (_) => _toggleTag(t.id),
                            backgroundColor:
                                context.appColors.surfaceContainerLowest,
                            selectedColor: context.appColors.primaryContainer
                                .withValues(alpha: 0.3),
                            checkmarkColor: context.appColors.primary,
                            labelStyle: AppTextStyles.labelCaps(
                              color: isSelected
                                  ? context.appColors.primary
                                  : context.appColors.onSurfaceVariant,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.pill,
                            ),
                            side: BorderSide(
                              color: isSelected
                                  ? context.appColors.primary
                                  : context.appColors.outlineVariant,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              );
            },
          ),
          Consumer(
            builder: (context, ref, _) {
              final accounts = ref.watch(activeAccountsProvider);
              if (accounts.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: accounts.map((a) {
                        final isSelected = filters.accountIds.contains(a.id);
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: FilterChip(
                            avatar: Icon(a.type.icon, size: 15),
                            label: Text(a.name),
                            selected: isSelected,
                            onSelected: (_) => _toggleAccount(a.id),
                            backgroundColor:
                                context.appColors.surfaceContainerLowest,
                            selectedColor: context.appColors.secondaryContainer
                                .withValues(alpha: 0.3),
                            checkmarkColor: context.appColors.secondary,
                            labelStyle: AppTextStyles.labelCaps(
                              color: isSelected
                                  ? context.appColors.secondary
                                  : context.appColors.onSurfaceVariant,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.pill,
                            ),
                            side: BorderSide(
                              color: isSelected
                                  ? context.appColors.secondary
                                  : context.appColors.outlineVariant,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Function(bool) onSelected;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      backgroundColor: context.appColors.surfaceContainerLowest,
      selectedColor: context.appColors.primaryContainer,
      labelStyle: AppTextStyles.labelCaps(
        color: selected
            ? context.appColors.onPrimaryContainer
            : context.appColors.onSurfaceVariant,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
      side: BorderSide(
        color: selected ? Colors.transparent : context.appColors.outlineVariant,
      ),
    );
  }
}

class _FilteredSummaryBar extends ConsumerWidget {
  final VoidCallback onClearAll;

  const _FilteredSummaryBar({required this.onClearAll});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);
    final summaryAsync = ref.watch(historyFilteredSummaryProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: colors.primaryContainer.withValues(alpha: 0.14),
          borderRadius: AppRadius.mdAll,
          border: Border.all(
            color: colors.primaryContainer.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.filter_alt_rounded, size: 16, color: colors.primary),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: summaryAsync.when(
                loading: () => Text(
                  'Calculating filtered totals…',
                  style: AppTextStyles.labelCaps(color: colors.primary),
                ),
                error: (_, __) => Text(
                  'Filtered results',
                  style: AppTextStyles.labelCaps(color: colors.primary),
                ),
                data: (summary) {
                  if (summary == null) return const SizedBox.shrink();
                  final totalStr = formatCurrency(
                    summary.totalAmount,
                    currencyCode,
                    isMasked: isMasked,
                  );
                  final avgStr = formatCurrency(
                    summary.averageAmount,
                    currencyCode,
                    isMasked: isMasked,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${summary.count} ${summary.count == 1 ? 'match' : 'matches'} • $totalStr',
                        style: AppTextStyles.bodySm(color: colors.onSurface)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (summary.count > 0)
                        Text(
                          'Avg $avgStr per transaction',
                          style: AppTextStyles.labelCaps(
                            color: colors.onSurfaceVariant,
                          ).copyWith(fontSize: 10),
                        ),
                    ],
                  );
                },
              ),
            ),
            TextButton(
              onPressed: onClearAll,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              child: Text(
                'Clear',
                style: AppTextStyles.labelCaps(color: colors.primary)
                    .copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
