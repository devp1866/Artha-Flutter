import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../../core/supabase/supabase_provider.dart';

// =============================================================================
// History Filters — value class that drives server-side queries
// =============================================================================

enum DateRangeFilterType { all, thisMonth, lastMonth, last3Months, custom }

class HistoryFilters {
  final DateRangeFilterType dateFilter;
  final DateTime? customDateFrom;
  final DateTime? customDateTo;
  final List<String> categoryIds;
  final List<String> tagIds;
  final String searchText; // empty = no text filter
  final int sortType; // 0: newest, 1: oldest, 2: amountHighToLow, 3: amountLowToHigh

  const HistoryFilters({
    this.dateFilter = DateRangeFilterType.all,
    this.customDateFrom,
    this.customDateTo,
    this.categoryIds = const [],
    this.tagIds = const [],
    this.searchText = '',
    this.sortType = 0,
  });

  HistoryFilters copyWith({
    DateRangeFilterType? dateFilter,
    DateTime? customDateFrom,
    DateTime? customDateTo,
    List<String>? categoryIds,
    List<String>? tagIds,
    String? searchText,
    int? sortType,
  }) {
    return HistoryFilters(
      dateFilter: dateFilter ?? this.dateFilter,
      customDateFrom: customDateFrom ?? this.customDateFrom,
      customDateTo: customDateTo ?? this.customDateTo,
      categoryIds: categoryIds ?? this.categoryIds,
      tagIds: tagIds ?? this.tagIds,
      searchText: searchText ?? this.searchText,
      sortType: sortType ?? this.sortType,
    );
  }

  /// Resolve the date bounds for the Supabase query.
  (DateTime?, DateTime?) get resolvedDateRange {
    final now = DateTime.now();
    switch (dateFilter) {
      case DateRangeFilterType.all:
        return (null, null);
      case DateRangeFilterType.thisMonth:
        final start = DateTime(now.year, now.month, 1);
        final end = DateTime(now.year, now.month + 1, 0); // last day of month
        return (start, end);
      case DateRangeFilterType.lastMonth:
        final start = DateTime(now.year, now.month - 1, 1);
        final end = DateTime(now.year, now.month, 0);
        return (start, end);
      case DateRangeFilterType.last3Months:
        final start = DateTime(now.year, now.month - 3, 1);
        return (start, null);
      case DateRangeFilterType.custom:
        return (customDateFrom, customDateTo);
    }
  }

  bool get hasAnyFilter =>
      dateFilter != DateRangeFilterType.all ||
      categoryIds.isNotEmpty ||
      tagIds.isNotEmpty ||
      searchText.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is HistoryFilters &&
      other.dateFilter == dateFilter &&
      other.customDateFrom == customDateFrom &&
      other.customDateTo == customDateTo &&
      other.categoryIds.length == categoryIds.length &&
      other.tagIds.length == tagIds.length &&
      other.searchText == searchText &&
      other.sortType == sortType;

  @override
  int get hashCode => Object.hash(
        dateFilter,
        customDateFrom,
        customDateTo,
        categoryIds.length,
        tagIds.length,
        searchText,
        sortType,
      );
}

// =============================================================================
// State
// =============================================================================

class HistoryPaginatedState {
  final List<Expense> expenses;
  final bool isLoadingMore;
  final bool allFetched;
  final String? error;
  final int currentPage;

  const HistoryPaginatedState({
    this.expenses = const [],
    this.isLoadingMore = false,
    this.allFetched = false,
    this.error,
    this.currentPage = 0,
  });

  HistoryPaginatedState copyWith({
    List<Expense>? expenses,
    bool? isLoadingMore,
    bool? allFetched,
    String? error,
    int? currentPage,
  }) {
    return HistoryPaginatedState(
      expenses: expenses ?? this.expenses,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      allFetched: allFetched ?? this.allFetched,
      error: error,
      currentPage: currentPage ?? this.currentPage,
    );
  }
}

// =============================================================================
// Providers
// =============================================================================

final historyFiltersProvider =
    StateProvider<HistoryFilters>((ref) => const HistoryFilters());

final historyPaginatedProvider = StateNotifierProvider.autoDispose<
    HistoryPaginatedNotifier, HistoryPaginatedState>((ref) {
  final notifier = HistoryPaginatedNotifier(ref);
  // Watch filters — reset and refetch when they change
  ref.listen<HistoryFilters>(historyFiltersProvider, (prev, next) {
    if (prev != next) {
      notifier.resetAndFetch();
    }
  });
  notifier.resetAndFetch();
  return notifier;
});

// =============================================================================
// Notifier
// =============================================================================

class HistoryPaginatedNotifier
    extends StateNotifier<HistoryPaginatedState> {
  static const int _pageSize = 30;

  final Ref _ref;
  bool _fetching = false;

  HistoryPaginatedNotifier(this._ref)
      : super(const HistoryPaginatedState());

  /// Resets pagination to page 0 and fetches first page.
  Future<void> resetAndFetch() async {
    state = const HistoryPaginatedState(isLoadingMore: true);
    _fetching = false;
    await _fetchPage(0);
  }

  /// Loads the next page. Debounced — safe to call on scroll.
  Future<void> loadMore() async {
    if (_fetching || state.allFetched || state.isLoadingMore) return;
    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true);
    await _fetchPage(nextPage);
  }

  Future<void> _fetchPage(int page) async {
    _fetching = true;
    try {
      final client = _ref.read(supabaseClientProvider);
      final userId = client.auth.currentUser?.id;
      if (userId == null) {
        state = state.copyWith(isLoadingMore: false, allFetched: true);
        _fetching = false;
        return;
      }

      final filters = _ref.read(historyFiltersProvider);
      final (dateFrom, dateTo) = filters.resolvedDateRange;
      final repo = _ref.read(expenseRepositoryProvider);

      final newExpenses = await repo.fetchPage(
        userId: userId,
        page: page,
        pageSize: _pageSize,
        dateFrom: dateFrom,
        dateTo: dateTo,
        categoryIds: filters.categoryIds.isEmpty ? null : filters.categoryIds,
        tagIds: filters.tagIds.isEmpty ? null : filters.tagIds,
        searchText: filters.searchText.isEmpty ? null : filters.searchText,
        sortType: filters.sortType,
      );

      final allFetched = newExpenses.length < _pageSize;
      final combined =
          page == 0 ? newExpenses : [...state.expenses, ...newExpenses];

      state = state.copyWith(
        expenses: combined,
        isLoadingMore: false,
        allFetched: allFetched,
        currentPage: page,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingMore: false,
        error: e.toString(),
      );
    } finally {
      _fetching = false;
    }
  }

  // ── Optimistic mutations ──────────────────────────────────────────────────

  void removeOptimistically(Expense expense) {
    state = state.copyWith(
      expenses: state.expenses.where((e) => e.id != expense.id).toList(),
    );
  }

  void addOptimistically(Expense expense) {
    final newList = List<Expense>.from(state.expenses);
    final index = newList.indexWhere((e) => e.date.isBefore(expense.date));
    newList.insert(index == -1 ? 0 : index, expense);
    state = state.copyWith(expenses: newList);
  }

  void updateOptimistically(Expense expense) {
    state = state.copyWith(
      expenses: state.expenses
          .map((e) => e.id == expense.id ? expense : e)
          .toList(),
    );
  }
}
