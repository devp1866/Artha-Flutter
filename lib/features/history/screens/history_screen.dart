import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/providers/privacy_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/csv_export_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../../accounts/providers/account_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../tags/providers/tag_provider.dart';
import '../providers/history_paginated_provider.dart';
import 'widgets/transaction_action_sheet.dart';

part 'history_screen_actions.dart';
part 'history_screen_filters.dart';
part 'history_screen_rows.dart';
part 'history_screen_widgets.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final Set<String> _expandedMonths = {};
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};
  bool _isBulkBusy = false;

  Timer? _searchDebounce;

  void _rebuild(VoidCallback fn) => setState(fn);

  void _enterSelectionMode([String? initialId]) {
    AppHaptics.selectionClick();
    setState(() {
      _isSelectionMode = true;
      if (initialId != null) {
        _selectedIds.add(initialId);
      }
    });
  }

  void _exitSelectionMode() {
    AppHaptics.lightImpact();
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelected(String id) {
    AppHaptics.selectionClick();
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAllVisible(List<Expense> loadedExpenses) {
    AppHaptics.selectionClick();
    final allIds = loadedExpenses.map((e) => e.id).toSet();
    setState(() {
      if (_selectedIds.length == allIds.length && allIds.isNotEmpty) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(allIds);
      }
    });
  }

  List<Expense> _selectedExpenses(List<Expense> loadedExpenses) =>
      loadedExpenses.where((e) => _selectedIds.contains(e.id)).toList();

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

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 250) {
      ref.read(historyPaginatedProvider.notifier).loadMore();
    }
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      ref.read(historyFiltersProvider.notifier).update(
            (f) => f.copyWith(searchText: val.trim()),
          );
    });
  }

  void _setDateFilter(DateRangeFilterType type) {
    AppHaptics.selectionClick();
    _expandedMonths.clear();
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
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: colors.primaryContainer,
                onPrimary: colors.onPrimaryContainer,
                surface: colors.surfaceContainer,
                onSurface: colors.onSurface,
              ),
        ),
        child: child!,
      ),
    );
    if (res != null) {
      AppHaptics.selectionClick();
      _expandedMonths.clear();
      ref.read(historyFiltersProvider.notifier).update(
            (f) => f.copyWith(
              dateFilter: DateRangeFilterType.custom,
              customDateFrom: res.start,
              customDateTo: res.end,
            ),
          );
    }
  }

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

  void _toggleAccount(String id) {
    AppHaptics.selectionClick();
    final current = ref.read(historyFiltersProvider).accountIds;
    final updated = current.contains(id)
        ? current.where((a) => a != id).toList()
        : [...current, id];
    ref.read(historyFiltersProvider.notifier).update(
          (f) => f.copyWith(accountIds: updated),
        );
  }

  Future<void> _exportCsv() async {
    AppHaptics.mediumImpact();
    final filters = ref.read(historyFiltersProvider);
    final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
    if (userId == null) return;

    final repo = ref.read(expenseRepositoryProvider);
    final all = await repo.fetchAll(userId: userId);
    final categories = ref.read(categoryProvider);
    final filtered = filterAndSortExpenses(
      expenses: all,
      filters: filters,
      categories: categories,
    );

    try {
      await ref.read(csvExportServiceProvider).exportExpenses(filtered);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(historyFiltersProvider);
    final paginatedState = ref.watch(historyPaginatedProvider);
    final allTagsAsync = ref.watch(tagsProvider);
    final loadedIds = paginatedState.expenses.map((e) => e.id).toSet();
    final allVisibleSelected = loadedIds.isNotEmpty &&
        _selectedIds.length >= loadedIds.length &&
        loadedIds.every(_selectedIds.contains);
    final selectedItems = _selectedExpenses(paginatedState.expenses);

    final showBulkBar = _isSelectionMode && selectedItems.isNotEmpty;
    final bulkBarBottom = MediaQuery.of(context).padding.bottom + 84.0;
    final motionFast = AppMotion.of(context, AppMotion.fast);
    final motionCurve = AppMotion.curveOf(context, AppMotion.standard);

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: SmoothStateSwitcher(
          duration: AppMotion.fast,
          child: _isSelectionMode
              ? AppBar(
                  key: const ValueKey('history_appbar_selection'),
                  leading: IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Cancel selection',
                    onPressed: _exitSelectionMode,
                  ),
                  title: Text('${_selectedIds.length} selected'),
                  centerTitle: true,
                  actions: [
                    IconButton(
                      icon: Icon(
                        allVisibleSelected
                            ? Icons.deselect_rounded
                            : Icons.select_all_rounded,
                      ),
                      tooltip: allVisibleSelected
                          ? 'Clear selection'
                          : 'Select all visible',
                      onPressed: () =>
                          _selectAllVisible(paginatedState.expenses),
                    ),
                  ],
                )
              : AppBar(
                  key: const ValueKey('history_appbar_default'),
                  title: const Text('History'),
                  centerTitle: true,
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.checklist_rounded),
                      tooltip: 'Select Multiple',
                      onPressed: () => _enterSelectionMode(),
                    ),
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
        ),
      ),
      body: Stack(
        children: [
          CustomScrollView(
            controller: _scrollCtrl,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildFiltersPanel(filters, allTagsAsync),
                    if (filters.hasAnyFilter)
                      _FilteredSummaryBar(
                        onClearAll: () {
                          AppHaptics.selectionClick();
                          _searchCtrl.clear();
                          _expandedMonths.clear();
                          ref.read(historyFiltersProvider.notifier).state =
                              const HistoryFilters();
                        },
                      ),
                  ],
                ),
              ),
              ..._buildSliverResults(paginatedState),
            ],
          ),
          Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: bulkBarBottom,
            child: IgnorePointer(
              ignoring: !showBulkBar,
              child: AnimatedSlide(
                duration: motionFast,
                curve: motionCurve,
                offset: showBulkBar ? Offset.zero : const Offset(0, 0.35),
                child: AnimatedOpacity(
                  duration: motionFast,
                  curve: motionCurve,
                  opacity: showBulkBar ? 1.0 : 0.0,
                  child: _BulkActionBar(
                    count: selectedItems.length,
                    isBusy: _isBulkBusy,
                    onChangeCategory: () =>
                        _showBulkCategorySheet(selectedItems),
                    onApplyTag: () => _showBulkTagSheet(selectedItems),
                    onDelete: () => _confirmBulkDelete(selectedItems),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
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
      final total = Money.sum(monthExpenses.map((e) => e.amount));
      final dt = DateFormat('yyyy-MM').parse(key);
      final label = DateFormat('MMMM yyyy').format(dt);
      return _MonthGroup(
        key: key,
        label: label,
        expenses: monthExpenses,
        total: total,
      );
    }).toList();
  }
}
