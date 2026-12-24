part of 'history_screen.dart';

extension _HistoryScreenFilters on _HistoryScreenState {
  int _activeFilterCount(HistoryFilters filters) {
    var count = 0;
    if (filters.dateFilter != DateRangeFilterType.all) count++;
    if (filters.sortType != 0) count++;
    count += filters.categoryIds.length;
    count += filters.tagIds.length;
    count += filters.accountIds.length;
    return count;
  }

  String _dateLabel(HistoryFilters filters) {
    return switch (filters.dateFilter) {
      DateRangeFilterType.all => 'All Time',
      DateRangeFilterType.thisMonth => 'This Month',
      DateRangeFilterType.lastMonth => 'Last Month',
      DateRangeFilterType.last3Months => 'Last 3M',
      DateRangeFilterType.custom => (filters.customDateFrom != null &&
              filters.customDateTo != null)
          ? '${DateFormat('d MMM').format(filters.customDateFrom!)} - ${DateFormat('d MMM').format(filters.customDateTo!)}'
          : 'Custom',
    };
  }

  String _sortLabel(int sortType) {
    return switch (sortType) {
      1 => 'Oldest',
      2 => 'High → Low',
      3 => 'Low → High',
      _ => 'Newest',
    };
  }

  Widget _buildFiltersPanel(
    HistoryFilters filters,
    AsyncValue<List<dynamic>> allTagsAsync,
  ) {
    final colors = context.appColors;
    final activeCount = _activeFilterCount(filters);
    final categories = ref.watch(categoryProvider);
    final tags = allTagsAsync.valueOrNull ?? const [];
    final accounts = ref.watch(activeAccountsProvider);

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      color: colors.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            style: AppTextStyles.bodyLg(color: colors.onSurface),
            decoration: InputDecoration(
              hintText: 'Search notes, #tags, or >500',
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: filters.searchText.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        _onSearchChanged('');
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterTriggerButton(
                  activeCount: activeCount,
                  onTap: () => _showFiltersSheet(allTagsAsync),
                ),
                const SizedBox(width: AppSpacing.xs + 2),
                _ActivePill(
                  icon: Icons.calendar_today_rounded,
                  label: _dateLabel(filters),
                  highlighted: filters.dateFilter != DateRangeFilterType.all,
                  onTap: () => _showFiltersSheet(allTagsAsync),
                  onRemove: filters.dateFilter != DateRangeFilterType.all
                      ? () => _setDateFilter(DateRangeFilterType.all)
                      : null,
                ),
                if (filters.sortType != 0) ...[
                  const SizedBox(width: AppSpacing.xs + 2),
                  _ActivePill(
                    icon: Icons.sort_rounded,
                    label: _sortLabel(filters.sortType),
                    highlighted: true,
                    onTap: () => _showFiltersSheet(allTagsAsync),
                    onRemove: () {
                      AppHaptics.selectionClick();
                      ref
                          .read(historyFiltersProvider.notifier)
                          .update((f) => f.copyWith(sortType: 0));
                    },
                  ),
                ],
                for (final catId in filters.categoryIds) ...[
                  const SizedBox(width: AppSpacing.xs + 2),
                  _ActivePill(
                    label: categories
                            .where((c) => c.id == catId)
                            .firstOrNull
                            ?.name ??
                        catId,
                    highlighted: true,
                    onTap: () => _showFiltersSheet(allTagsAsync),
                    onRemove: () => _toggleCategory(catId),
                  ),
                ],
                for (final tagId in filters.tagIds) ...[
                  const SizedBox(width: AppSpacing.xs + 2),
                  _ActivePill(
                    label:
                        '#${tags.where((t) => t.id == tagId).firstOrNull?.name ?? 'tag'}',
                    highlighted: true,
                    onTap: () => _showFiltersSheet(allTagsAsync),
                    onRemove: () => _toggleTag(tagId),
                  ),
                ],
                for (final accId in filters.accountIds) ...[
                  const SizedBox(width: AppSpacing.xs + 2),
                  _ActivePill(
                    icon: Icons.account_balance_wallet_outlined,
                    label: accounts
                            .where((a) => a.id == accId)
                            .firstOrNull
                            ?.name ??
                        'Account',
                    highlighted: true,
                    onTap: () => _showFiltersSheet(allTagsAsync),
                    onRemove: () => _toggleAccount(accId),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showFiltersSheet(AsyncValue<List<dynamic>> allTagsAsync) async {
    AppHaptics.selectionClick();
    final colors = context.appColors;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final filters = sheetRef.watch(historyFiltersProvider);
            final categories = sheetRef.watch(categoryProvider);
            final accountsAsync = sheetRef.watch(accountsProvider);
            final accounts = sheetRef.watch(activeAccountsProvider);
            final tags = allTagsAsync.valueOrNull ?? const [];
            final sheetColors = ctx.appColors;
            final activeCount = _activeFilterCount(filters);

            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.82,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(top: AppSpacing.sm),
                        decoration: BoxDecoration(
                          color:
                              sheetColors.outlineVariant.withValues(alpha: 0.5),
                          borderRadius: AppRadius.pill,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.sm,
                        AppSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          Text(
                            'Filters & Sort',
                            style: AppTextStyles.titleMd(
                              color: sheetColors.onSurface,
                            ),
                          ),
                          const Spacer(),
                          if (activeCount > 0)
                            TextButton(
                              onPressed: () {
                                AppHaptics.selectionClick();
                                _expandedMonths.clear();
                                sheetRef
                                    .read(historyFiltersProvider.notifier)
                                    .update(
                                      (f) => HistoryFilters(
                                        searchText: f.searchText,
                                      ),
                                    );
                              },
                              child: const Text('Reset'),
                            ),
                          IconButton(
                            tooltip: 'Close',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DATE RANGE',
                              style: AppTextStyles.labelCaps(
                                color: sheetColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.xs + 2,
                              runSpacing: AppSpacing.xs,
                              children: [
                                _FilterChip(
                                  label: 'All Time',
                                  selected: filters.dateFilter ==
                                      DateRangeFilterType.all,
                                  onSelected: (v) {
                                    if (v) {
                                      _setDateFilter(DateRangeFilterType.all);
                                    }
                                  },
                                ),
                                _FilterChip(
                                  label: 'This Month',
                                  selected: filters.dateFilter ==
                                      DateRangeFilterType.thisMonth,
                                  onSelected: (v) {
                                    if (v) {
                                      _setDateFilter(
                                        DateRangeFilterType.thisMonth,
                                      );
                                    }
                                  },
                                ),
                                _FilterChip(
                                  label: 'Last Month',
                                  selected: filters.dateFilter ==
                                      DateRangeFilterType.lastMonth,
                                  onSelected: (v) {
                                    if (v) {
                                      _setDateFilter(
                                        DateRangeFilterType.lastMonth,
                                      );
                                    }
                                  },
                                ),
                                _FilterChip(
                                  label: 'Last 3 Months',
                                  selected: filters.dateFilter ==
                                      DateRangeFilterType.last3Months,
                                  onSelected: (v) {
                                    if (v) {
                                      _setDateFilter(
                                        DateRangeFilterType.last3Months,
                                      );
                                    }
                                  },
                                ),
                                _FilterChip(
                                  label: 'Custom Range',
                                  selected: filters.dateFilter ==
                                      DateRangeFilterType.custom,
                                  onSelected: (v) {
                                    if (v) _pickCustomDate();
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              'SORT BY',
                              style: AppTextStyles.labelCaps(
                                color: sheetColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.xs + 2,
                              runSpacing: AppSpacing.xs,
                              children: [
                                _FilterChip(
                                  label: 'Newest',
                                  selected: filters.sortType == 0,
                                  onSelected: (v) {
                                    if (v) {
                                      AppHaptics.selectionClick();
                                      sheetRef
                                          .read(historyFiltersProvider.notifier)
                                          .update((f) => f.copyWith(sortType: 0));
                                    }
                                  },
                                ),
                                _FilterChip(
                                  label: 'Oldest',
                                  selected: filters.sortType == 1,
                                  onSelected: (v) {
                                    if (v) {
                                      AppHaptics.selectionClick();
                                      sheetRef
                                          .read(historyFiltersProvider.notifier)
                                          .update((f) => f.copyWith(sortType: 1));
                                    }
                                  },
                                ),
                                _FilterChip(
                                  label: 'Price: High to Low',
                                  selected: filters.sortType == 2,
                                  onSelected: (v) {
                                    if (v) {
                                      AppHaptics.selectionClick();
                                      sheetRef
                                          .read(historyFiltersProvider.notifier)
                                          .update((f) => f.copyWith(sortType: 2));
                                    }
                                  },
                                ),
                                _FilterChip(
                                  label: 'Price: Low to High',
                                  selected: filters.sortType == 3,
                                  onSelected: (v) {
                                    if (v) {
                                      AppHaptics.selectionClick();
                                      sheetRef
                                          .read(historyFiltersProvider.notifier)
                                          .update((f) => f.copyWith(sortType: 3));
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              'CATEGORIES',
                              style: AppTextStyles.labelCaps(
                                color: sheetColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.xs + 2,
                              runSpacing: AppSpacing.xs,
                              children: categories.map((c) {
                                final isSelected =
                                    filters.categoryIds.contains(c.id);
                                return FilterChip(
                                  label: Text(c.name),
                                  selected: isSelected,
                                  onSelected: (_) => _toggleCategory(c.id),
                                  backgroundColor:
                                      sheetColors.surfaceContainerLowest,
                                  selectedColor: sheetColors.primaryContainer
                                      .withValues(alpha: 0.3),
                                  checkmarkColor: sheetColors.primary,
                                  labelStyle: AppTextStyles.labelCaps(
                                    color: isSelected
                                        ? sheetColors.primary
                                        : sheetColors.onSurfaceVariant,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.pill,
                                  ),
                                  side: BorderSide(
                                    color: isSelected
                                        ? sheetColors.primary
                                        : sheetColors.outlineVariant,
                                  ),
                                );
                              }).toList(),
                            ),
                            if (tags.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                'TAGS',
                                style: AppTextStyles.labelCaps(
                                  color: sheetColors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Wrap(
                                spacing: AppSpacing.xs + 2,
                                runSpacing: AppSpacing.xs,
                                children: tags.map((t) {
                                  final isSelected =
                                      filters.tagIds.contains(t.id);
                                  return FilterChip(
                                    label: Text('#${t.name}'),
                                    selected: isSelected,
                                    onSelected: (_) => _toggleTag(t.id),
                                    backgroundColor:
                                        sheetColors.surfaceContainerLowest,
                                    selectedColor: sheetColors.primaryContainer
                                        .withValues(alpha: 0.3),
                                    checkmarkColor: sheetColors.primary,
                                    labelStyle: AppTextStyles.labelCaps(
                                      color: isSelected
                                          ? sheetColors.primary
                                          : sheetColors.onSurfaceVariant,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: AppRadius.pill,
                                    ),
                                    side: BorderSide(
                                      color: isSelected
                                          ? sheetColors.primary
                                          : sheetColors.outlineVariant,
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Text(
                                  'PAYMENT METHODS',
                                  style: AppTextStyles.labelCaps(
                                    color: sheetColors.onSurfaceVariant,
                                  ),
                                ),
                                const Spacer(),
                                TextButton(
                                  onPressed: () async {
                                    AppHaptics.selectionClick();
                                    Navigator.pop(ctx);
                                    await context.push(AppRoutes.accounts);
                                    if (mounted) {
                                      ref.invalidate(accountsProvider);
                                    }
                                  },
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                  ),
                                  child: const Text('Manage'),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            if (accountsAsync.isLoading && accounts.isEmpty)
                              Text(
                                'Loading payment methods…',
                                style: AppTextStyles.bodySm(
                                  color: sheetColors.onSurfaceVariant,
                                ),
                              )
                            else if (accounts.isEmpty)
                              Text(
                                'No payment methods yet. Tap Manage to add Cash, UPI, Bank, or Card.',
                                style: AppTextStyles.bodySm(
                                  color: sheetColors.onSurfaceVariant,
                                ),
                              )
                            else
                              Wrap(
                                spacing: AppSpacing.xs + 2,
                                runSpacing: AppSpacing.xs,
                                children: accounts.map((a) {
                                  final isSelected =
                                      filters.accountIds.contains(a.id);
                                  return FilterChip(
                                    avatar: Icon(a.type.icon, size: 15),
                                    label: Text(a.name),
                                    selected: isSelected,
                                    onSelected: (_) => _toggleAccount(a.id),
                                    backgroundColor:
                                        sheetColors.surfaceContainerLowest,
                                    selectedColor: sheetColors
                                        .secondaryContainer
                                        .withValues(alpha: 0.3),
                                    checkmarkColor: sheetColors.secondary,
                                    labelStyle: AppTextStyles.labelCaps(
                                      color: isSelected
                                          ? sheetColors.secondary
                                          : sheetColors.onSurfaceVariant,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: AppRadius.pill,
                                    ),
                                    side: BorderSide(
                                      color: isSelected
                                          ? sheetColors.secondary
                                          : sheetColors.outlineVariant,
                                    ),
                                  );
                                }).toList(),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.xs,
                        AppSpacing.md,
                        AppSpacing.md,
                      ),
                      child: FilledButton(
                        onPressed: () {
                          AppHaptics.lightImpact();
                          Navigator.pop(ctx);
                        },
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.pill,
                          ),
                        ),
                        child: Text(
                          activeCount > 0
                              ? 'Show Results ($activeCount active)'
                              : 'Show Results',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _FilterTriggerButton extends StatelessWidget {
  final int activeCount;
  final VoidCallback onTap;

  const _FilterTriggerButton({
    required this.activeCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hasActive = activeCount > 0;
    return Material(
      color: hasActive
          ? colors.primaryContainer.withValues(alpha: 0.22)
          : colors.surfaceContainerLowest,
      borderRadius: AppRadius.pill,
      child: InkWell(
        borderRadius: AppRadius.pill,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: AppRadius.pill,
            border: Border.all(
              color: hasActive ? colors.primary : colors.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 16,
                color: hasActive ? colors.primary : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'Filters',
                style: AppTextStyles.labelCaps(
                  color: hasActive ? colors.primary : colors.onSurface,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
              if (hasActive) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: AppRadius.pill,
                  ),
                  child: Text(
                    '$activeCount',
                    style: AppTextStyles.labelCaps(
                      color: colors.onPrimaryContainer,
                    ).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivePill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  const _ActivePill({
    this.icon,
    required this.label,
    required this.highlighted,
    required this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: highlighted
          ? colors.primaryContainer.withValues(alpha: 0.14)
          : colors.surfaceContainerLowest,
      borderRadius: AppRadius.pill,
      child: InkWell(
        borderRadius: AppRadius.pill,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.fromLTRB(
            10,
            0,
            onRemove != null ? 6 : 10,
            0,
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.pill,
            border: Border.all(
              color: highlighted
                  ? colors.primary.withValues(alpha: 0.6)
                  : colors.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13,
                  color: highlighted ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: AppTextStyles.labelCaps(
                  color: highlighted ? colors.primary : colors.onSurfaceVariant,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
              if (onRemove != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: onRemove,
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: colors.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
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
