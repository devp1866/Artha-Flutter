import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/app_haptics.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../tags/providers/tag_provider.dart';
import '../providers/history_paginated_provider.dart';
import '../../../core/services/csv_export_service.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';
import 'widgets/transaction_action_sheet.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final Set<String> _expandedMonths = {};

  // Debounce timer for search
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  // ── Scroll detection ──────────────────────────────────────────────────────
  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 250) {
      ref.read(historyPaginatedProvider.notifier).loadMore();
    }
  }

  // ── Search ────────────────────────────────────────────────────────────────
  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    // Debounce 400ms — avoids spamming Supabase on every keystroke
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      ref.read(historyFiltersProvider.notifier).update(
            (f) => f.copyWith(searchText: val.trim()),
          );
    });
  }

  // ── Date filter ───────────────────────────────────────────────────────────
  void _setDateFilter(DateRangeFilterType type) {
    AppHaptics.selectionClick();
    ref.read(historyFiltersProvider.notifier).update(
          (f) => f.copyWith(
            dateFilter: type,
            customDateFrom: null,
            customDateTo: null,
          ),
        );
  }

  Future<void> _pickCustomDate() async {
    AppHaptics.lightImpact();
    final colors = context.appColors;
    final res = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.dark(
            primary: colors.primaryContainer,
            surface: colors.surfaceContainer,
          ),
        ),
        child: child!,
      ),
    );
    if (res != null) {
      AppHaptics.selectionClick();
      ref.read(historyFiltersProvider.notifier).update(
            (f) => f.copyWith(
              dateFilter: DateRangeFilterType.custom,
              customDateFrom: res.start,
              customDateTo: res.end,
            ),
          );
    }
  }

  // ── Category filter ───────────────────────────────────────────────────────
  void _toggleCategory(String id) {
    AppHaptics.selectionClick();
    final current = ref.read(historyFiltersProvider).categoryIds;
    final updated = current.contains(id)
        ? current.where((c) => c != id).toList()
        : [...current, id];
    ref.read(historyFiltersProvider.notifier).update(
          (f) => f.copyWith(categoryIds: updated),
        );
  }

  // ── Tag filter ────────────────────────────────────────────────────────────
  void _toggleTag(String id) {
    AppHaptics.selectionClick();
    final current = ref.read(historyFiltersProvider).tagIds;
    final updated = current.contains(id)
        ? current.where((t) => t != id).toList()
        : [...current, id];
    ref.read(historyFiltersProvider.notifier).update(
          (f) => f.copyWith(tagIds: updated),
        );
  }

  // ── CSV Export ────────────────────────────────────────────────────────────
  Future<void> _exportCsv() async {
    AppHaptics.mediumImpact();
    final filters = ref.read(historyFiltersProvider);
    final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
    if (userId == null) return;
    
    // Fetch fresh from repo instead of cached provider to ensure tags are populated
    final repo = ref.read(expenseRepositoryProvider);
    final all = await repo.fetchAll(userId: userId);
    
    var filtered = all;
    final (start, end) = filters.resolvedDateRange;
    if (start != null) {
      filtered = filtered.where((e) => e.date.isAfter(start.subtract(const Duration(days: 1)))).toList();
    }
    if (end != null) {
      filtered = filtered.where((e) => e.date.isBefore(end.add(const Duration(days: 1)))).toList();
    }
    if (filters.categoryIds.isNotEmpty) {
      filtered = filtered.where((e) => filters.categoryIds.contains(e.categoryId)).toList();
    }
    if (filters.tagIds.isNotEmpty) {
      filtered = filtered.where((e) => e.tags.any((t) => filters.tagIds.contains(t.id))).toList();
    }
    if (filters.searchText.isNotEmpty) {
      final s = filters.searchText.toLowerCase();
      filtered = filtered.where((e) => (e.note ?? '').toLowerCase().contains(s)).toList();
    }
    
    // Sort
    if (filters.sortType == 1) {
      filtered.sort((a, b) => a.date.compareTo(b.date));
    } else if (filters.sortType == 2) {
      filtered.sort((a, b) => b.amount.compareTo(a.amount));
    } else if (filters.sortType == 3) {
      filtered.sort((a, b) => a.amount.compareTo(b.amount));
    } else {
      filtered.sort((a, b) => b.date.compareTo(a.date));
    }

    try {
      await ref.read(csvExportServiceProvider).exportExpenses(filtered);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(historyFiltersProvider);
    final paginatedState = ref.watch(historyPaginatedProvider);
    final allTagsAsync = ref.watch(tagsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_mode_rounded),
            tooltip: 'Catch-Up Mode',
            onPressed: () {
              AppHaptics.lightImpact();
              context.push(AppRoutes.catchUp);
            },
          ),
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: 'Export CSV',
            onPressed: _exportCsv,
          ),
        ],
      ),
      body: CustomScrollView(
        controller: _scrollCtrl,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Filters Area ─────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            color: context.appColors.surfaceContainerLow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Search Bar
                TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Search notes across all history',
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

                // Date Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: 'All Time',
                        selected: filters.dateFilter == DateRangeFilterType.all,
                        onSelected: (val) { if (val) _setDateFilter(DateRangeFilterType.all); },
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'This Month',
                        selected: filters.dateFilter == DateRangeFilterType.thisMonth,
                        onSelected: (val) { if (val) _setDateFilter(DateRangeFilterType.thisMonth); },
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Last Month',
                        selected: filters.dateFilter == DateRangeFilterType.lastMonth,
                        onSelected: (val) { if (val) _setDateFilter(DateRangeFilterType.lastMonth); },
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Last 3 Months',
                        selected: filters.dateFilter == DateRangeFilterType.last3Months,
                        onSelected: (val) { if (val) _setDateFilter(DateRangeFilterType.last3Months); },
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Custom Range',
                        selected: filters.dateFilter == DateRangeFilterType.custom,
                        onSelected: (val) { if (val) _pickCustomDate(); },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // Sort Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Icon(Icons.sort_rounded, size: 20, color: context.appColors.onSurfaceVariant),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Newest',
                        selected: filters.sortType == 0,
                        onSelected: (val) {
                          if (val) {
                            AppHaptics.selectionClick();
                            ref.read(historyFiltersProvider.notifier).update((f) => f.copyWith(sortType: 0));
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
                            ref.read(historyFiltersProvider.notifier).update((f) => f.copyWith(sortType: 1));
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
                            ref.read(historyFiltersProvider.notifier).update((f) => f.copyWith(sortType: 2));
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
                            ref.read(historyFiltersProvider.notifier).update((f) => f.copyWith(sortType: 3));
                          }
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Category Chips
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
                          selectedColor: context.appColors.primaryContainer.withValues(alpha: 0.3),
                          checkmarkColor: context.appColors.primary,
                          labelStyle: AppTextStyles.labelCaps(
                            color: isSelected ? context.appColors.primary : context.appColors.onSurfaceVariant,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                          side: BorderSide(
                            color: isSelected ? context.appColors.primary : context.appColors.outlineVariant,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),

                // Tag Chips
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
                                  backgroundColor: context.appColors.surfaceContainerLowest,
                                  selectedColor: context.appColors.primaryContainer.withValues(alpha: 0.3),
                                  checkmarkColor: context.appColors.primary,
                                  labelStyle: AppTextStyles.labelCaps(
                                    color: isSelected ? context.appColors.primary : context.appColors.onSurfaceVariant,
                                  ),
                                  shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                                  side: BorderSide(
                                    color: isSelected ? context.appColors.primary : context.appColors.outlineVariant,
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
          ),

          // Active Filters indicator banner
          if (filters.hasAnyFilter)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, 0, AppSpacing.md, AppSpacing.xs),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2, vertical: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: context.appColors.primaryContainer
                      .withValues(alpha: 0.12),
                  borderRadius: AppRadius.pill,
                  border: Border.all(
                    color: context.appColors.primaryContainer
                        .withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.filter_alt_rounded,
                        size: 14, color: context.appColors.primary),
                    const SizedBox(width: 4),
                    Text(
                      'Filtered results',
                      style: AppTextStyles.labelCaps(
                          color: context.appColors.primary),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () {
                        AppHaptics.selectionClick();
                        _searchCtrl.clear();
                        ref.read(historyFiltersProvider.notifier).state =
                            const HistoryFilters();
                      },
                      child: Text(
                        'Clear all',
                        style: AppTextStyles.labelCaps(
                                color: context.appColors.onSurfaceVariant)
                            .copyWith(decoration: TextDecoration.underline),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),

          // ── Results Slivers ─────────────────────────────────────────────
          ..._buildSliverResults(paginatedState),
        ],
      ),
    );
  }

  List<Widget> _buildSliverResults(HistoryPaginatedState state) {
    // Initial load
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
      // Just a flat list, no month headers
      for (int j = 0; j < state.expenses.length; j++) {
        flatList.add(_HistoryListItem(
          isHeader: false,
          expense: state.expenses[j],
          isLastInGroup: false,
          isFirstInList: j == 0,
        ));
      }
    } else {
      final grouped = _groupByMonth(state.expenses);

      if (_expandedMonths.isEmpty && grouped.isNotEmpty) {
        _expandedMonths.add(grouped.first.label); // Auto-expand first month
      }

      for (int i = 0; i < grouped.length; i++) {
        final group = grouped[i];
        final isExpanded = _expandedMonths.contains(group.label);

        flatList.add(_HistoryListItem(
          isHeader: true,
          group: group,
          isExpanded: isExpanded,
          isFirstInList: i == 0,
        ));

        if (isExpanded) {
          for (int j = 0; j < group.expenses.length; j++) {
            flatList.add(_HistoryListItem(
              isHeader: false,
              expense: group.expenses[j],
              isLastInGroup: j == group.expenses.length - 1,
              isFirstInList: false,
            ));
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
                // Footer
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
                            color: context.appColors.outline),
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
                      top: item.isFirstInList ? 0 : AppSpacing.sm),
                  child: _MonthHeader(
                    group: item.group!,
                    isExpanded: item.isExpanded,
                    onTap: () {
                      setState(() {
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
                return _SwipeableTransactionRow(
                  expense: item.expense!,
                  isLast: item.isLastInGroup,
                );
              }
            },
            childCount: flatList.length + 1,
          ),
        ),
      ),
    ];
  }

  /// Groups expenses by `yyyy-MM` key, sorted newest first.
  List<_MonthGroup> _groupByMonth(List<Expense> expenses) {
    final Map<String, List<Expense>> map = {};
    for (final e in expenses) {
      final key = DateFormat('yyyy-MM').format(e.date);
      map.putIfAbsent(key, () => []).add(e);
    }
    final sorted = map.keys.toList()..sort((a, b) => b.compareTo(a));
    return sorted.map((key) {
      final monthExpenses = map[key]!;
      final total = monthExpenses.fold(0.0, (s, e) => s + e.amount);
      final dt = DateFormat('yyyy-MM').parse(key);
      final label = DateFormat('MMMM yyyy').format(dt);
      return _MonthGroup(label: label, expenses: monthExpenses, total: total);
    }).toList();
  }
}

class _MonthGroup {
  final String label;
  final List<Expense> expenses;
  final double total;
  const _MonthGroup({required this.label, required this.expenses, required this.total});
}

// =============================================================================
// Filter Chip
// =============================================================================

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Function(bool) onSelected;

  const _FilterChip({required this.label, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      backgroundColor: context.appColors.surfaceContainerLowest,
      selectedColor: context.appColors.primaryContainer,
      labelStyle: AppTextStyles.labelCaps(
        color: selected ? context.appColors.onPrimaryContainer : context.appColors.onSurfaceVariant,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
      side: BorderSide(
        color: selected ? Colors.transparent : context.appColors.outlineVariant,
      ),
    );
  }
}

// =============================================================================
// Month header
// =============================================================================

class _MonthHeader extends ConsumerWidget {
  final _MonthGroup group;
  final bool isExpanded;
  final VoidCallback onTap;

  const _MonthHeader({
    required this.group,
    required this.isExpanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(currencyProvider);
    final fmt = NumberFormat.simpleCurrency(name: currencyCode);
    final colors = context.appColors;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.only(
          topLeft: AppRadius.lg,
          topRight: AppRadius.lg,
          bottomLeft: isExpanded ? Radius.zero : AppRadius.lg,
          bottomRight: isExpanded ? Radius.zero : AppRadius.lg,
        ),
        border: Border(
          top: BorderSide(color: colors.surfaceContainerHighest),
          left: BorderSide(color: colors.surfaceContainerHighest),
          right: BorderSide(color: colors.surfaceContainerHighest),
          bottom: BorderSide(color: isExpanded ? colors.surfaceContainerLowest : colors.surfaceContainerHighest),
        ),
      ),
      child: Material(
        color: isExpanded ? colors.surfaceContainerHigh : colors.surfaceContainerLow,
        animationDuration: const Duration(milliseconds: 250),
        borderRadius: BorderRadius.only(
          topLeft: AppRadius.lg,
          topRight: AppRadius.lg,
          bottomLeft: isExpanded ? Radius.zero : AppRadius.lg,
          bottomRight: isExpanded ? Radius.zero : AppRadius.lg,
        ),
        child: InkWell(
          onTap: () {
            AppHaptics.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.only(
            topLeft: AppRadius.lg,
            topRight: AppRadius.lg,
            bottomLeft: isExpanded ? Radius.zero : AppRadius.lg,
            bottomRight: isExpanded ? Radius.zero : AppRadius.lg,
          ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.label,
                      style: AppTextStyles.titleMd(color: colors.onSurface),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
                        borderRadius: AppRadius.pill,
                      ),
                      child: Text(
                        '${group.expenses.length} transaction${group.expenses.length == 1 ? '' : 's'}',
                        style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                fmt.format(group.total),
                style: AppTextStyles.dataMono(color: colors.primary),
              ),
              const SizedBox(width: AppSpacing.sm),
              AnimatedRotation(
                turns: isExpanded ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: colors.outline,
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

// =============================================================================
// Swipeable transaction row
// =============================================================================

class _SwipeableTransactionRow extends ConsumerWidget {
  final Expense expense;
  final bool isLast;

  const _SwipeableTransactionRow({
    required this.expense,
    this.isLast = false,
  });

  Future<void> _softDelete(BuildContext context, WidgetRef ref) async {
    AppHaptics.mediumImpact();
    // Optimistic remove from paginated buffer
    ref.read(historyPaginatedProvider.notifier).removeOptimistically(expense);

    final deleteFuture = ref
        .read(expenseRepositoryProvider)
        .delete(expense.id, userId: expense.userId);
    ref.invalidate(monthlyExpensesProvider);
    ref.invalidate(allExpensesProvider);

    if (context.mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Expense deleted'),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          backgroundColor: context.appColors.surfaceContainerHighest,
          action: SnackBarAction(
            label: 'Undo',
            textColor: context.appColors.primary,
            onPressed: () async {
              AppHaptics.lightImpact();
              try {
                await deleteFuture;
              } catch (_) {}
              await ref.read(expenseRepositoryProvider).insert(expense);
              ref.read(historyPaginatedProvider.notifier).addOptimistically(expense);
              ref.invalidate(monthlyExpensesProvider);
              ref.invalidate(allExpensesProvider);
            },
          ),
        ),
      );
    }
  }

  void _edit(BuildContext context) {
    context.push(AppRoutes.addExpense, extra: expense);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cat = ref.watch(categoryProvider.notifier).byId(expense.categoryId);
    final currencyCode = ref.watch(currencyProvider);
    final fmt = NumberFormat.simpleCurrency(name: currencyCode);
    final dateLabel = DateFormat('MMM d').format(expense.date);
    final colors = context.appColors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: isLast 
            ? BorderRadius.only(bottomLeft: AppRadius.lg, bottomRight: AppRadius.lg)
            : BorderRadius.zero,
        border: Border(
          left: BorderSide(color: colors.surfaceContainerHighest),
          right: BorderSide(color: colors.surfaceContainerHighest),
          bottom: BorderSide(color: isLast ? colors.surfaceContainerHighest : colors.outlineVariant.withValues(alpha: 0.2)),
        ),
      ),
      child: Dismissible(
        key: ValueKey(expense.id),
        direction: DismissDirection.endToStart,
        background: _SwipeBackground(
          color: colors.errorContainer,
          icon: Icons.delete_rounded,
          alignment: Alignment.centerRight,
        ),
        confirmDismiss: (direction) async {
          await _softDelete(context, ref);
          return false;
        },
        child: InkWell(
          onTap: () {
            AppHaptics.lightImpact();
            _edit(context);
          },
          onLongPress: () {
            TransactionActionSheet.show(context, expense);
          },
          borderRadius: isLast 
              ? BorderRadius.only(bottomLeft: AppRadius.lg, bottomRight: AppRadius.lg)
              : BorderRadius.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm + 2,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: cat.color.withValues(alpha: 0.12),
                    borderRadius: AppRadius.smAll,
                  ),
                  child: Icon(cat.icon, color: cat.color, size: 20),
                ),
                const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.name,
                      style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                    ),
                    if (expense.note != null && expense.note!.isNotEmpty)
                      _buildHighlightedNote(
                          expense.note!,
                          ref.watch(historyFiltersProvider).searchText,
                          context),
                    if (expense.tags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Wrap(
                          spacing: 4,
                          children: expense.tags
                              .map((t) => Text('#${t.name}',
                                  style: AppTextStyles.labelCaps(
                                      color: context.appColors.primary)))
                              .toList(),
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '-${fmt.format(expense.amount)}',
                    style: AppTextStyles.dataMono(
                        color: context.appColors.onSurface),
                  ),
                  Text(
                    dateLabel,
                    style: AppTextStyles.labelCaps(
                        color: context.appColors.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildHighlightedNote(
      String note, String query, BuildContext context) {
    final style =
        AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant);
    final trimmedQuery = query.trim().toLowerCase();
    final noteLower = note.toLowerCase();

    if (trimmedQuery.isEmpty || !noteLower.contains(trimmedQuery)) {
      return Text(note,
          style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
    }

    final startIndex = noteLower.indexOf(trimmedQuery);
    final endIndex = startIndex + trimmedQuery.length;

    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: style,
        children: [
          if (startIndex > 0)
            TextSpan(text: note.substring(0, startIndex)),
          TextSpan(
            text: note.substring(startIndex, endIndex),
            style: style.copyWith(
              color: context.appColors.primary,
              fontWeight: FontWeight.bold,
              backgroundColor:
                  context.appColors.primary.withValues(alpha: 0.18),
            ),
          ),
          if (endIndex < note.length)
            TextSpan(text: note.substring(endIndex)),
        ],
      ),
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  final Color color;
  final IconData icon;
  final Alignment alignment;

  const _SwipeBackground({
    required this.color,
    required this.icon,
    required this.alignment,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color.withValues(alpha: 0.15),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      alignment: alignment,
      child: Icon(icon, color: color, size: 22),
    );
  }
}

// =============================================================================
// Empty states
// =============================================================================

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.history_rounded, size: 56, color: context.appColors.outline),
          const SizedBox(height: AppSpacing.md),
          Text('No history yet', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
          const SizedBox(height: AppSpacing.xs),
          Text('Your past expenses will appear here.', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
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
              child: Icon(Icons.search_off_rounded, size: 36, color: colors.outline),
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

// =============================================================================
// Helper Models
// =============================================================================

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
