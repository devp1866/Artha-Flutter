part of 'history_screen.dart';

extension _HistoryScreenActions on _HistoryScreenState {
  Future<void> _showBulkCategorySheet(List<Expense> items) async {
    if (items.isEmpty || _isBulkBusy) return;
    final categories = ref.read(categoryProvider);
    final selectedCatId = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        final colors = ctx.appColors;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.65,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.sm,
                  ),
                  child: Text(
                    'Move ${items.length} transaction${items.length == 1 ? '' : 's'} to category',
                    style: AppTextStyles.titleMd(color: colors.onSurface),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: categories.length,
                    itemBuilder: (_, idx) {
                      final cat = categories[idx];
                      return ListTile(
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: cat.color.withValues(alpha: 0.14),
                            borderRadius: AppRadius.smAll,
                          ),
                          child: Icon(cat.icon, color: cat.color, size: 18),
                        ),
                        title: Text(cat.name),
                        onTap: () {
                          AppHaptics.selectionClick();
                          Navigator.pop(ctx, cat.id);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedCatId == null || !mounted) return;
    _rebuild(() => _isBulkBusy = true);
    try {
      await ref
          .read(historyPaginatedProvider.notifier)
          .bulkChangeCategory(items, selectedCatId);
      if (mounted) {
        _exitSelectionMode();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Updated category for ${items.length} transaction${items.length == 1 ? '' : 's'}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bulk update failed: $e')),
        );
      }
    } finally {
      if (mounted) _rebuild(() => _isBulkBusy = false);
    }
  }

  Future<void> _showBulkTagSheet(List<Expense> items) async {
    if (items.isEmpty || _isBulkBusy) return;
    final tags = ref.read(tagsProvider).valueOrNull ?? const [];
    if (tags.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No tags found. Create a tag first.')),
      );
      return;
    }

    final selectedTag = await showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        final colors = ctx.appColors;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.55,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.sm,
                  ),
                  child: Text(
                    'Apply tag to ${items.length} transaction${items.length == 1 ? '' : 's'}',
                    style: AppTextStyles.titleMd(color: colors.onSurface),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: tags.length,
                    itemBuilder: (_, idx) {
                      final tag = tags[idx];
                      return ListTile(
                        leading: Icon(Icons.tag_rounded, color: colors.primary),
                        title: Text('#${tag.name}'),
                        onTap: () {
                          AppHaptics.selectionClick();
                          Navigator.pop(ctx, tag);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedTag == null || !mounted) return;
    _rebuild(() => _isBulkBusy = true);
    try {
      await ref
          .read(historyPaginatedProvider.notifier)
          .bulkApplyTag(items, selectedTag);
      if (mounted) {
        _exitSelectionMode();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Applied #${selectedTag.name} to ${items.length} transaction${items.length == 1 ? '' : 's'}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bulk tag failed: $e')),
        );
      }
    } finally {
      if (mounted) _rebuild(() => _isBulkBusy = false);
    }
  }

  Future<void> _confirmBulkDelete(List<Expense> items) async {
    if (items.isEmpty || _isBulkBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Delete ${items.length} transaction${items.length == 1 ? '' : 's'}?',
        ),
        content: const Text(
          'These selected expenses will be permanently removed from your history and analytics.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: ctx.appColors.error,
              foregroundColor: ctx.appColors.onError,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    _rebuild(() => _isBulkBusy = true);
    try {
      await ref.read(historyPaginatedProvider.notifier).bulkDelete(items);
      if (mounted) {
        _exitSelectionMode();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Deleted ${items.length} transaction${items.length == 1 ? '' : 's'}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bulk delete failed: $e')),
        );
      }
    } finally {
      if (mounted) _rebuild(() => _isBulkBusy = false);
    }
  }

  List<Widget> _buildSliverResults(HistoryPaginatedState state) {
    if (state.isLoadingMore && state.expenses.isEmpty) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: ListShimmer(count: 6, itemHeight: 64),
        ),
      ];
    }

    if (state.error != null && state.expenses.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: AppErrorView(
            message: 'Unable to load history.',
            onRetry: () =>
                ref.read(historyPaginatedProvider.notifier).resetAndFetch(),
          ),
        ),
      ];
    }

    if (state.expenses.isEmpty) {
      final filters = ref.read(historyFiltersProvider);
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: filters.hasAnyFilter
              ? _EmptyFilterResults(
                  filters: filters,
                  onReset: () {
                    _searchCtrl.clear();
                    ref.read(historyFiltersProvider.notifier).state =
                        const HistoryFilters();
                  },
                )
              : const _EmptyHistory(),
        ),
      ];
    }

    final filters = ref.read(historyFiltersProvider);
    final isAmountSort = filters.sortType == 2 || filters.sortType == 3;
    final List<_HistoryListItem> flatList = [];

    if (isAmountSort) {
      for (int j = 0; j < state.expenses.length; j++) {
        flatList.add(
          _HistoryListItem(
            isHeader: false,
            expense: state.expenses[j],
            isLastInGroup: false,
            isFirstInList: j == 0,
          ),
        );
      }
    } else {
      final grouped = _groupByMonth(state.expenses);

      if (_expandedMonths.isEmpty && grouped.isNotEmpty) {
        _expandedMonths.add(grouped.first.label);
      }

      for (int i = 0; i < grouped.length; i++) {
        final group = grouped[i];
        final isExpanded = _expandedMonths.contains(group.label);

        flatList.add(
          _HistoryListItem(
            isHeader: true,
            group: group,
            isExpanded: isExpanded,
            isFirstInList: i == 0,
          ),
        );

        if (isExpanded) {
          for (int j = 0; j < group.expenses.length; j++) {
            flatList.add(
              _HistoryListItem(
                isHeader: false,
                expense: group.expenses[j],
                isLastInGroup: j == group.expenses.length - 1,
                isFirstInList: false,
              ),
            );
          }
        }
      }
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              if (i == flatList.length) {
                if (!state.isLoadingMore && !state.allFetched) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      ref.read(historyPaginatedProvider.notifier).loadMore();
                    }
                  });
                }
                if (state.isLoadingMore || !state.allFetched) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (state.allFetched && state.expenses.isNotEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(0, AppSpacing.lg, 0, 100),
                    child: Center(
                      child: Text(
                        '${state.expenses.length} transactions loaded',
                        style: AppTextStyles.labelCaps(
                          color: context.appColors.outline,
                        ),
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              }

              final item = flatList[i];
              if (item.isHeader) {
                return Padding(
                  padding: EdgeInsets.only(
                    top: item.isFirstInList ? 0 : AppSpacing.sm,
                  ),
                  child: _MonthHeader(
                    group: item.group!,
                    isExpanded: item.isExpanded,
                    onTap: () {
                      _rebuild(() {
                        if (_expandedMonths.contains(item.group!.label)) {
                          _expandedMonths.remove(item.group!.label);
                        } else {
                          _expandedMonths.add(item.group!.label);
                        }
                      });
                    },
                  ),
                );
              } else {
                final exp = item.expense!;
                return _SwipeableTransactionRow(
                  expense: exp,
                  isLast: item.isLastInGroup,
                  isSelectionMode: _isSelectionMode,
                  isSelected: _selectedIds.contains(exp.id),
                  onToggleSelect: () => _toggleSelected(exp.id),
                  onEnterSelectionMode: () => _enterSelectionMode(exp.id),
                );
              }
            },
            childCount: flatList.length + 1,
          ),
        ),
      ),
    ];
  }
}
