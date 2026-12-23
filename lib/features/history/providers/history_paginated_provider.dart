import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/categories/app_categories.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/money.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../tags/models/tag.dart';

// =============================================================================
// History Filters — value class that drives queries & client-side smart search
// =============================================================================

enum DateRangeFilterType { all, thisMonth, lastMonth, last3Months, custom }

class HistoryFilters {
  final DateRangeFilterType dateFilter;
  final DateTime? customDateFrom;
  final DateTime? customDateTo;
  final List<String> categoryIds;
  final List<String> tagIds;
  final List<String> accountIds;
  final String searchText; // empty = no text filter
  final int sortType; // 0: newest, 1: oldest, 2: amountHighToLow, 3: amountLowToHigh

  const HistoryFilters({
    this.dateFilter = DateRangeFilterType.all,
    this.customDateFrom,
    this.customDateTo,
    this.categoryIds = const [],
    this.tagIds = const [],
    this.accountIds = const [],
    this.searchText = '',
    this.sortType = 0,
  });

  HistoryFilters copyWith({
    DateRangeFilterType? dateFilter,
    DateTime? customDateFrom,
    DateTime? customDateTo,
    List<String>? categoryIds,
    List<String>? tagIds,
    List<String>? accountIds,
    String? searchText,
    int? sortType,
  }) {
    return HistoryFilters(
      dateFilter: dateFilter ?? this.dateFilter,
      customDateFrom: customDateFrom ?? this.customDateFrom,
      customDateTo: customDateTo ?? this.customDateTo,
      categoryIds: categoryIds ?? this.categoryIds,
      tagIds: tagIds ?? this.tagIds,
      accountIds: accountIds ?? this.accountIds,
      searchText: searchText ?? this.searchText,
      sortType: sortType ?? this.sortType,
    );
  }

  /// Resolve the date bounds for queries.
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
      accountIds.isNotEmpty ||
      searchText.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is HistoryFilters &&
      other.dateFilter == dateFilter &&
      other.customDateFrom == customDateFrom &&
      other.customDateTo == customDateTo &&
      listEquals(other.categoryIds, categoryIds) &&
      listEquals(other.tagIds, tagIds) &&
      listEquals(other.accountIds, accountIds) &&
      other.searchText == searchText &&
      other.sortType == sortType;

  @override
  int get hashCode => Object.hash(
        dateFilter,
        customDateFrom,
        customDateTo,
        Object.hashAll(categoryIds),
        Object.hashAll(tagIds),
        Object.hashAll(accountIds),
        searchText,
        sortType,
      );
}

// =============================================================================
// Smart Multi-Field Filter & Summary
// =============================================================================

class HistoryFilteredSummary {
  final int count;
  final Money totalAmount;
  final Money averageAmount;

  const HistoryFilteredSummary({
    required this.count,
    required this.totalAmount,
    required this.averageAmount,
  });
}

/// Applies date, category, tag, and smart search (note, category name, #tag,
/// amount, or comparison operators like `>500`, `<=200`) then sorts cleanly.
List<Expense> filterAndSortExpenses({
  required List<Expense> expenses,
  required HistoryFilters filters,
  required List<AppCategory> categories,
}) {
  final categoryMap = {for (final c in categories) c.id: c.name.toLowerCase()};
  final (start, end) = filters.resolvedDateRange;
  final startDay =
      start != null ? DateTime(start.year, start.month, start.day) : null;
  final exclusiveEndDay =
      end != null ? DateTime(end.year, end.month, end.day + 1) : null;

  final rawQuery = filters.searchText.trim();
  final queryLower = rawQuery.toLowerCase();

  // Check comparison syntax: >=500, <=200, >500, <200
  String? amountOp;
  Money? amountThreshold;
  if (queryLower.isNotEmpty) {
    final opMatch =
        RegExp(r'^(>=|<=|>|<)\s*([\d,]+(?:\.\d+)?)$').firstMatch(queryLower);
    if (opMatch != null) {
      amountOp = opMatch.group(1);
      amountThreshold = Money.tryParse(opMatch.group(2));
    }
  }

  final numericQuery = Money.tryParse(queryLower);
  final tagQuery =
      queryLower.startsWith('#') ? queryLower.substring(1).trim() : queryLower;

  final filtered = expenses.where((e) {
    final expenseDay = DateTime(e.date.year, e.date.month, e.date.day);
    if (startDay != null && expenseDay.isBefore(startDay)) return false;
    if (exclusiveEndDay != null && !expenseDay.isBefore(exclusiveEndDay)) {
      return false;
    }

    if (filters.categoryIds.isNotEmpty &&
        !filters.categoryIds.contains(e.categoryId)) {
      return false;
    }

    if (filters.tagIds.isNotEmpty &&
        !e.tags.any((t) => filters.tagIds.contains(t.id))) {
      return false;
    }

    if (filters.accountIds.isNotEmpty &&
        (e.accountId == null || !filters.accountIds.contains(e.accountId))) {
      return false;
    }

    if (queryLower.isNotEmpty) {
      if (amountOp != null && amountThreshold != null) {
        return switch (amountOp) {
          '>' => e.amount > amountThreshold,
          '>=' => e.amount >= amountThreshold,
          '<' => e.amount < amountThreshold,
          '<=' => e.amount <= amountThreshold,
          _ => false,
        };
      }

      final noteMatch = (e.note ?? '').toLowerCase().contains(queryLower);
      final catName = categoryMap[e.categoryId] ??
          AppCategories.byId(e.categoryId).name.toLowerCase();
      final catMatch = catName.contains(queryLower);
      final tagMatch = tagQuery.isNotEmpty &&
          e.tags.any((t) => t.name.toLowerCase().contains(tagQuery));
      final amountMatch = numericQuery != null &&
          (e.amount == numericQuery ||
              e.amount.toDecimalString().contains(queryLower));

      if (!noteMatch && !catMatch && !tagMatch && !amountMatch) {
        return false;
      }
    }

    return true;
  }).toList();

  switch (filters.sortType) {
    case 1:
      filtered.sort((a, b) => a.date.compareTo(b.date));
      break;
    case 2:
      filtered.sort((a, b) => b.amount.compareTo(a.amount));
      break;
    case 3:
      filtered.sort((a, b) => a.amount.compareTo(b.amount));
      break;
    case 0:
    default:
      filtered.sort((a, b) => b.date.compareTo(a.date));
      break;
  }

  return filtered;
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

/// Computes total count & amount across ALL matching transactions whenever
/// any filter or search query is active.
final historyFilteredSummaryProvider =
    FutureProvider.autoDispose<HistoryFilteredSummary?>((ref) async {
  final filters = ref.watch(historyFiltersProvider);
  if (!filters.hasAnyFilter) return null;

  final all = await ref.watch(allExpensesProvider.future);
  final categories = ref.watch(categoryProvider);
  final matched = filterAndSortExpenses(
    expenses: all,
    filters: filters,
    categories: categories,
  );
  final total = Money.sum(matched.map((e) => e.amount));
  final avg = matched.isNotEmpty ? total.divideByInt(matched.length) : Money.zero;
  return HistoryFilteredSummary(
    count: matched.length,
    totalAmount: total,
    averageAmount: avg,
  );
});

final historyPaginatedProvider = StateNotifierProvider.autoDispose<
    HistoryPaginatedNotifier, HistoryPaginatedState>((ref) {
  final notifier = HistoryPaginatedNotifier(ref);
  // Watch filters — reset and refetch when they change
  ref.listen<HistoryFilters>(historyFiltersProvider, (prev, next) {
    if (prev != next) {
      notifier.resetAndFetch();
    }
  });
  // Refresh History immediately when expenses are added, edited, or deleted elsewhere
  ref.listen<int>(expenseDataVersionProvider, (prev, next) {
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
  int _requestToken = 0;

  HistoryPaginatedNotifier(this._ref)
      : super(const HistoryPaginatedState());

  /// Resets pagination to page 0 and fetches first page.
  Future<void> resetAndFetch() async {
    _requestToken++;
    state = const HistoryPaginatedState(isLoadingMore: true);
    _fetching = false;
    await _fetchPage(0, token: _requestToken);
  }

  /// Loads the next page. Debounced — safe to call on scroll.
  Future<void> loadMore() async {
    if (_fetching || state.allFetched || state.isLoadingMore) return;
    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true);
    await _fetchPage(nextPage, token: _requestToken);
  }

  Future<void> _fetchPage(int page, {int? token}) async {
    final activeToken = token ?? _requestToken;
    _fetching = true;
    try {
      final client = _ref.read(supabaseClientProvider);
      final userId = client.auth.currentUser?.id;
      if (userId == null) {
        if (activeToken == _requestToken) {
          state = state.copyWith(isLoadingMore: false, allFetched: true);
        }
        return;
      }

      final filters = _ref.read(historyFiltersProvider);
      final repo = _ref.read(expenseRepositoryProvider);

      // When smart text search or tag filtering is active, filter accurately
      // across the full history (supports category names, #tags, amounts, >500).
      if (filters.searchText.isNotEmpty || filters.tagIds.isNotEmpty) {
        final all = await repo.fetchAll(userId: userId);
        if (activeToken != _requestToken) return;
        final categories = _ref.read(categoryProvider);
        final matched = filterAndSortExpenses(
          expenses: all,
          filters: filters,
          categories: categories,
        );
        final start = page * _pageSize;
        if (start >= matched.length) {
          state = state.copyWith(
            expenses: page == 0 ? [] : state.expenses,
            isLoadingMore: false,
            allFetched: true,
            currentPage: page,
          );
        } else {
          final end = (start + _pageSize < matched.length)
              ? start + _pageSize
              : matched.length;
          final pageSlice = matched.sublist(start, end);
          final combined =
              page == 0 ? pageSlice : [...state.expenses, ...pageSlice];
          state = state.copyWith(
            expenses: combined,
            isLoadingMore: false,
            allFetched: end >= matched.length,
            currentPage: page,
          );
        }
        return;
      }

      final (dateFrom, dateTo) = filters.resolvedDateRange;
      final newExpenses = await repo.fetchPage(
        userId: userId,
        page: page,
        pageSize: _pageSize,
        dateFrom: dateFrom,
        dateTo: dateTo,
        categoryIds: filters.categoryIds.isEmpty ? null : filters.categoryIds,
        tagIds: null,
        searchText: null,
        sortType: filters.sortType,
      );
      if (activeToken != _requestToken) return;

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
      if (activeToken == _requestToken) {
        state = state.copyWith(
          isLoadingMore: false,
          error: e.toString(),
        );
      }
    } finally {
      if (activeToken == _requestToken) {
        _fetching = false;
      }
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

  // ── Multi-Select Bulk Actions ─────────────────────────────────────────────

  Future<void> bulkChangeCategory(
    List<Expense> items,
    String categoryId,
  ) async {
    final repo = _ref.read(expenseRepositoryProvider);
    final updatedMap = <String, Expense>{};
    for (final e in items) {
      final next = e.copyWith(categoryId: categoryId);
      final saved = await repo.update(next);
      updatedMap[saved.id] = saved;
    }
    state = state.copyWith(
      expenses: state.expenses
          .map((e) => updatedMap[e.id] ?? e)
          .toList(),
    );
    _ref.invalidate(monthlyExpensesProvider);
    _ref.invalidate(allExpensesProvider);
  }

  Future<void> bulkApplyTag(List<Expense> items, Tag tag) async {
    final repo = _ref.read(expenseRepositoryProvider);
    final updatedMap = <String, Expense>{};
    for (final e in items) {
      if (e.tags.any((t) => t.id == tag.id)) continue;
      final next = e.copyWith(tags: [...e.tags, tag]);
      final saved = await repo.update(next);
      updatedMap[saved.id] = saved;
    }
    state = state.copyWith(
      expenses: state.expenses
          .map((e) => updatedMap[e.id] ?? e)
          .toList(),
    );
    _ref.invalidate(monthlyExpensesProvider);
    _ref.invalidate(allExpensesProvider);
  }

  Future<void> bulkDelete(List<Expense> items) async {
    final repo = _ref.read(expenseRepositoryProvider);
    final deletedIds = items.map((e) => e.id).toSet();
    state = state.copyWith(
      expenses: state.expenses
          .where((e) => !deletedIds.contains(e.id))
          .toList(),
    );
    for (final e in items) {
      await repo.delete(e.id, userId: e.userId);
    }
    _ref.invalidate(monthlyExpensesProvider);
    _ref.invalidate(allExpensesProvider);
  }
}
