import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/categories/app_categories.dart';
import '../../categories/providers/category_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../expenses/screens/add_expense_screen.dart';
import '../../tags/providers/tag_provider.dart';

enum DateRangeFilter { all, thisMonth, lastMonth, last3Months, custom }

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  
  DateRangeFilter _dateFilter = DateRangeFilter.all;
  DateTimeRange? _customDateRange;
  
  final Set<String> _selectedCategories = {};
  final Set<String> _selectedTags = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    setState(() => _searchQuery = val.toLowerCase());
  }

  bool _matchesFilter(Expense e) {
    // 1. Search Query
    if (_searchQuery.isNotEmpty) {
      final catName = ref.watch(categoryProvider.notifier).byId(e.categoryId).name.toLowerCase();
      final note = (e.note ?? '').toLowerCase();
      final amountStr = e.amount.toString();
      if (!catName.contains(_searchQuery) &&
          !note.contains(_searchQuery) &&
          !amountStr.contains(_searchQuery)) {
        return false;
      }
    }

    // 2. Category Filter
    if (_selectedCategories.isNotEmpty) {
      if (!_selectedCategories.contains(e.categoryId)) {
        return false;
      }
    }

    // 3. Tag Filter
    if (_selectedTags.isNotEmpty) {
      if (!e.tags.any((t) => _selectedTags.contains(t.id))) {
        return false;
      }
    }

    // 4. Date Filter
    if (_dateFilter != DateRangeFilter.all) {
      final now = DateTime.now();
      if (_dateFilter == DateRangeFilter.thisMonth) {
        if (e.date.year != now.year || e.date.month != now.month) return false;
      } else if (_dateFilter == DateRangeFilter.lastMonth) {
        final lastMonth = DateTime(now.year, now.month - 1);
        if (e.date.year != lastMonth.year || e.date.month != lastMonth.month) return false;
      } else if (_dateFilter == DateRangeFilter.last3Months) {
        final cutoff = DateTime(now.year, now.month - 3);
        if (e.date.isBefore(cutoff)) return false;
      } else if (_dateFilter == DateRangeFilter.custom && _customDateRange != null) {
        final start = _customDateRange!.start;
        // End date inclusive up to 23:59:59
        final end = _customDateRange!.end.add(const Duration(days: 1)).subtract(const Duration(milliseconds: 1));
        if (e.date.isBefore(start) || e.date.isAfter(end)) return false;
      }
    }

    return true; // AND condition passed
  }

  Future<void> _pickCustomDate() async {
    final res = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (ctx, child) {
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: ColorScheme.dark(
              primary: context.appColors.primaryContainer,
              surface: context.appColors.surfaceContainer,
            ),
          ),
          child: child!,
        );
      }
    );
    if (res != null) {
      setState(() {
        _dateFilter = DateRangeFilter.custom;
        _customDateRange = res;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final allAsync = ref.watch(allExpensesProvider);
    final allTagsAsync = ref.watch(tagsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Sticky Filters Area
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
                    hintText: 'Search by note, category, or amount',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchQuery.isNotEmpty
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
                
                // Date Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: 'All Time',
                        selected: _dateFilter == DateRangeFilter.all,
                        onSelected: (_) => setState(() => _dateFilter = DateRangeFilter.all),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'This Month',
                        selected: _dateFilter == DateRangeFilter.thisMonth,
                        onSelected: (_) => setState(() => _dateFilter = DateRangeFilter.thisMonth),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Last Month',
                        selected: _dateFilter == DateRangeFilter.lastMonth,
                        onSelected: (_) => setState(() => _dateFilter = DateRangeFilter.lastMonth),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Last 3 Months',
                        selected: _dateFilter == DateRangeFilter.last3Months,
                        onSelected: (_) => setState(() => _dateFilter = DateRangeFilter.last3Months),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterChip(
                        label: 'Custom Range',
                        selected: _dateFilter == DateRangeFilter.custom,
                        onSelected: (_) => _pickCustomDate(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                
                // Category Chips (Multi-select)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ref.watch(categoryProvider).map((c) {
                      final isSelected = _selectedCategories.contains(c.id);
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: FilterChip(
                          label: Text(c.name),
                          selected: isSelected,
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                _selectedCategories.add(c.id);
                              } else {
                                _selectedCategories.remove(c.id);
                              }
                            });
                          },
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
                
                // Tag Chips (Multi-select)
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
                              final isSelected = _selectedTags.contains(t.id);
                              return Padding(
                                padding: const EdgeInsets.only(right: AppSpacing.sm),
                                child: FilterChip(
                                  label: Text('#${t.name}'),
                                  selected: isSelected,
                                  onSelected: (selected) {
                                    setState(() {
                                      if (selected) {
                                        _selectedTags.add(t.id);
                                      } else {
                                        _selectedTags.remove(t.id);
                                      }
                                    });
                                  },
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
                  }
                ),
              ],
            ),
          ),
          
          // Results Area
          Expanded(
            child: allAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(e.toString(), style: AppTextStyles.bodySm(color: context.appColors.error)),
              ),
              data: (expenses) {
                if (expenses.isEmpty) return const _EmptyHistory();
                
                final filtered = expenses.where(_matchesFilter).toList();
                
                if (filtered.isEmpty) {
                  return const _EmptyFilterResults();
                }

                final grouped = _groupByMonth(filtered);
                return _MonthList(grouped: grouped, ref: ref);
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Groups expenses by `yyyy-MM` key, sorted newest first.
  Map<String, List<Expense>> _groupByMonth(List<Expense> expenses) {
    final Map<String, List<Expense>> map = {};
    for (final e in expenses) {
      final key = DateFormat('yyyy-MM').format(e.date);
      map.putIfAbsent(key, () => []).add(e);
    }
    // Sort keys descending
    final sorted = map.keys.toList()..sort((a, b) => b.compareTo(a));
    return {for (final k in sorted) k: map[k]!};
  }
}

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
// Month list
// =============================================================================

class _MonthList extends StatelessWidget {
  final Map<String, List<Expense>> grouped;
  final WidgetRef ref;

  const _MonthList({required this.grouped, required this.ref});

  @override
  Widget build(BuildContext context) {
    final keys = grouped.keys.toList();

    return ListView.separated(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      itemCount: keys.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, i) {
        final key = keys[i];
        final monthExpenses = grouped[key]!;
        final total = monthExpenses.fold(0.0, (s, e) => s + e.amount);
        final dt = DateFormat('yyyy-MM').parse(key);
        final label = DateFormat('MMMM yyyy').format(dt);

        return _MonthCard(
          label: label,
          count: monthExpenses.length,
          total: total,
          expenses: monthExpenses,
          ref: ref,
        );
      },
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
// Swipeable transaction row (delete ← | edit →)
// =============================================================================

class _SwipeableTransactionRow extends StatelessWidget {
  final Expense expense;
  final WidgetRef ref;

  const _SwipeableTransactionRow({required this.expense, required this.ref});

  Future<void> _softDelete(BuildContext context) async {
    HapticFeedback.mediumImpact(); // Haptic for delete
    // Optimistic remove
    ref.read(allExpensesProvider.notifier).removeOptimistically(expense);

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
            HapticFeedback.lightImpact(); // Haptic for undo
            ref.read(allExpensesProvider.notifier).addOptimistically(expense);
          },
        ),
      ),
    );

    // Wait for undo window
    await Future.delayed(const Duration(seconds: 5));

    if (!undoPressed) {
      try {
        await ref.read(expenseRepositoryProvider).delete(expense.id);
        ref.invalidate(monthlyExpensesProvider); // Refresh dashboard totals
      } catch (e) {
        if (context.mounted) {
          ref.read(allExpensesProvider.notifier).addOptimistically(expense);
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
        return false; // deletion handled inside via optimistic update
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
            style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
          ),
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
          Icon(
            Icons.search_off_rounded,
            size: 56,
            color: context.appColors.outline,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'No matches found',
            style: AppTextStyles.titleMd(color: context.appColors.onSurface),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Try adjusting your search or filters.',
            style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
