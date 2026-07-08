import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/categories/app_categories.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../expenses/screens/add_expense_screen.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allAsync = ref.watch(allExpensesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        centerTitle: true,
      ),
      body: allAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(e.toString(),
              style: AppTextStyles.bodySm(color: AppColors.error)),
        ),
        data: (expenses) {
          if (expenses.isEmpty) {
            return _EmptyHistory();
          }
          final grouped = _groupByMonth(expenses);
          return _MonthList(grouped: grouped, ref: ref);
        },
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
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: AppColors.surfaceContainerHighest),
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
                          style: AppTextStyles.titleMd(color: AppColors.onSurface),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.count} transaction${widget.count == 1 ? '' : 's'}',
                          style: AppTextStyles.bodySm(
                              color: AppColors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    fmt.format(widget.total),
                    style: AppTextStyles.dataMono(color: AppColors.primary),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  RotationTransition(
                    turns: Tween(begin: 0.0, end: 0.5).animate(_expandAnim),
                    child: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.outline,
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
                  color: AppColors.outlineVariant.withValues(alpha: 0.20),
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

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete expense?'),
        content: const Text('This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(expenseRepositoryProvider).delete(expense.id);
    ref.invalidate(allExpensesProvider);
    ref.invalidate(monthlyExpensesProvider);
  }

  void _edit(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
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
    final cat = AppCategories.byId(expense.categoryId);
    final fmt = NumberFormat.currency(symbol: '\$');
    final dateLabel = DateFormat('MMM d').format(expense.date);

    return Dismissible(
      key: ValueKey(expense.id),
      background: const _SwipeBackground(
        color: AppColors.secondaryContainer,
        icon: Icons.edit_rounded,
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: const _SwipeBackground(
        color: AppColors.errorContainer,
        icon: Icons.delete_rounded,
        alignment: Alignment.centerRight,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          _edit(context);
          return false; // don't dismiss, just open edit
        } else {
          await _delete(context);
          return false; // deletion handled inside
        }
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
                      style: AppTextStyles.bodyLg(color: AppColors.onSurface),
                    ),
                    if (expense.note != null && expense.note!.isNotEmpty)
                      Text(
                        expense.note!,
                        style: AppTextStyles.bodySm(
                            color: AppColors.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '-${fmt.format(expense.amount)}',
                    style: AppTextStyles.dataMono(color: AppColors.onSurface),
                  ),
                  Text(
                    dateLabel,
                    style: AppTextStyles.labelCaps(
                        color: AppColors.onSurfaceVariant),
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
// Empty state
// =============================================================================

class _EmptyHistory extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.history_rounded,
            size: 56,
            color: AppColors.outline,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'No history yet',
            style: AppTextStyles.titleMd(color: AppColors.onSurface),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Your past expenses will appear here.',
            style: AppTextStyles.bodySm(color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
