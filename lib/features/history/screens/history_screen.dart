import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../expenses/screens/add_expense_screen.dart';
import '../../tags/providers/tag_provider.dart';
import '../providers/history_paginated_provider.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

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
    ref.read(historyFiltersProvider.notifier).update(
          (f) => f.copyWith(
            dateFilter: type,
            customDateFrom: null,
            customDateTo: null,
          ),
        );
  }

  Future<void> _pickCustomDate() async {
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
    final current = ref.read(historyFiltersProvider).tagIds;
    final updated = current.contains(id)
        ? current.where((t) => t != id).toList()
        : [...current, id];
    ref.read(historyFiltersProvider.notifier).update(
          (f) => f.copyWith(tagIds: updated),
        );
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
      ),
      body: Column(
        children: [
          // ── Sticky Filters Area ─────────────────────────────────────────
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
                        onSelected: (_) => _setDateFilter(DateRangeFilterType.all),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'This Month',
                        selected: filters.dateFilter == DateRangeFilterType.thisMonth,
                        onSelected: (_) => _setDateFilter(DateRangeFilterType.thisMonth),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Last Month',
                        selected: filters.dateFilter == DateRangeFilterType.lastMonth,
                        onSelected: (_) => _setDateFilter(DateRangeFilterType.lastMonth),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Last 3 Months',
                        selected: filters.dateFilter == DateRangeFilterType.last3Months,
                        onSelected: (_) => _setDateFilter(DateRangeFilterType.last3Months),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Custom Range',
                        selected: filters.dateFilter == DateRangeFilterType.custom,
                        onSelected: (_) => _pickCustomDate(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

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

          // ── Results Area ────────────────────────────────────────────────
          Expanded(
            child: _buildResults(paginatedState),
          ),
        ],
      ),
    );
  }

  Widget _buildResults(HistoryPaginatedState state) {
    // Initial load
    if (state.isLoadingMore && state.expenses.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null && state.expenses.isEmpty) {
      return Center(
        child: Text(state.error!,
            style: AppTextStyles.bodySm(color: context.appColors.error)),
      );
    }

    if (state.expenses.isEmpty) {
      final filters = ref.read(historyFiltersProvider);
      return filters.hasAnyFilter
          ? const _EmptyFilterResults()
          : const _EmptyHistory();
    }

    final grouped = _groupByMonth(state.expenses);

    return ListView.separated(
      controller: _scrollCtrl,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      itemCount: grouped.length + 1, // +1 for footer
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, i) {
        if (i == grouped.length) {
          // Footer: loading spinner or "all loaded" caption
          if (state.isLoadingMore) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (state.allFetched && state.expenses.isNotEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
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

        final entry = grouped[i];
        return _MonthCard(
          label: entry.label,
          count: entry.expenses.length,
          total: entry.total,
          expenses: entry.expenses,
          ref: ref,
        );
      },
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
// Month card — taps to expand transaction list
// =============================================================================

class _MonthCard extends StatefulWidget {
  final String label;
  final int count;
  final double total;
  final List<Expense> expenses;
  final WidgetRef ref;

  const _MonthCard({
    required this.label,
    required this.count,
    required this.total,
    required this.expenses,
    required this.ref,
  });

  @override
  State<_MonthCard> createState() => _MonthCardState();
}

class _MonthCardState extends State<_MonthCard>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  late final AnimationController _ctrl;
  late final Animation<double> _expandAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    _expanded ? _ctrl.forward() : _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(symbol: '\$');

    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainerLow,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.surfaceContainerHighest),
      ),
      child: Column(
        children: [
          // Header row
          InkWell(
            onTap: _toggle,
            borderRadius: AppRadius.lgAll,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.label,
                          style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.count} transaction${widget.count == 1 ? '' : 's'}',
                          style: AppTextStyles.bodySm(
                              color: context.appColors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    fmt.format(widget.total),
                    style: AppTextStyles.dataMono(color: context.appColors.primary),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  RotationTransition(
                    turns: Tween(begin: 0.0, end: 0.5).animate(_expandAnim),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: context.appColors.outline,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Expanded transaction list
          SizeTransition(
            sizeFactor: _expandAnim,
            child: Column(
              children: [
                Divider(
                  height: 1,
                  color: context.appColors.outlineVariant.withValues(alpha: 0.20),
                ),
                ...widget.expenses.map(
                  (e) => _SwipeableTransactionRow(
                    expense: e,
                    ref: widget.ref,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Swipeable transaction row
// =============================================================================

class _SwipeableTransactionRow extends StatelessWidget {
  final Expense expense;
  final WidgetRef ref;

  const _SwipeableTransactionRow({required this.expense, required this.ref});

  Future<void> _softDelete(BuildContext context) async {
    HapticFeedback.mediumImpact();
    // Optimistic remove from paginated buffer
    ref.read(historyPaginatedProvider.notifier).removeOptimistically(expense);

    bool undoPressed = false;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Expense deleted'),
        duration: const Duration(seconds: 5),
        backgroundColor: context.appColors.surfaceContainerHighest,
        action: SnackBarAction(
          label: 'Undo',
          textColor: context.appColors.primary,
          onPressed: () {
            undoPressed = true;
            HapticFeedback.lightImpact();
            ref.read(historyPaginatedProvider.notifier).addOptimistically(expense);
          },
        ),
      ),
    );

    await Future.delayed(const Duration(seconds: 5));

    if (!undoPressed) {
      try {
        await ref.read(expenseRepositoryProvider).delete(expense.id);
        ref.invalidate(monthlyExpensesProvider);
      } catch (e) {
        if (context.mounted) {
          ref.read(historyPaginatedProvider.notifier).addOptimistically(expense);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete: $e'),
              backgroundColor: context.appColors.errorContainer,
            ),
          );
        }
      }
    }
  }

  void _edit(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.92,
        maxChildSize: 0.97,
        builder: (_, ctrl) => ProviderScope(
          overrides: const [],
          child: AddExpenseScreen(existing: expense),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cat = ref.watch(categoryProvider.notifier).byId(expense.categoryId);
    final fmt = NumberFormat.currency(symbol: '\$');
    final dateLabel = DateFormat('MMM d').format(expense.date);

    return Dismissible(
      key: ValueKey(expense.id),
      direction: DismissDirection.endToStart,
      background: _SwipeBackground(
        color: context.appColors.errorContainer,
        icon: Icons.delete_rounded,
        alignment: Alignment.centerRight,
      ),
      confirmDismiss: (direction) async {
        await _softDelete(context);
        return false;
      },
      child: InkWell(
        onTap: () => _edit(context),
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
                      Text(
                        expense.note!,
                        style: AppTextStyles.bodySm(
                            color: context.appColors.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (expense.tags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Wrap(
                          spacing: 4,
                          children: expense.tags.map((t) => Text('#${t.name}', style: AppTextStyles.labelCaps(color: context.appColors.primary))).toList(),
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
                    style: AppTextStyles.dataMono(color: context.appColors.onSurface),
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
  const _EmptyFilterResults();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off_rounded, size: 56, color: context.appColors.outline),
          const SizedBox(height: AppSpacing.md),
          Text('No matches found', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
          const SizedBox(height: AppSpacing.xs),
          Text('Try adjusting your search or filters.', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
        ],
      ),
    );
  }
}
