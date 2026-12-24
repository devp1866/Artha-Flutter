part of 'history_screen.dart';

class _MonthHeader extends ConsumerWidget {
  final _MonthGroup group;
  final bool isExpanded;
  final VoidCallback onTap;

  const _MonthHeader({
    super.key,
    required this.group,
    required this.isExpanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);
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
          bottom: BorderSide(
            color: isExpanded
                ? colors.surfaceContainerLowest
                : colors.surfaceContainerHighest,
          ),
        ),
      ),
      child: Material(
        color: isExpanded
            ? colors.surfaceContainerHigh
            : colors.surfaceContainerLow,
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
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 10,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.titleMd(color: colors.onSurface),
                      ),
                      const SizedBox(height: 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest
                              .withValues(alpha: 0.6),
                          borderRadius: AppRadius.pill,
                        ),
                        child: Text(
                          '${group.expenses.length} transaction${group.expenses.length == 1 ? '' : 's'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatCurrency(
                    group.total,
                    currencyCode,
                    isMasked: isMasked,
                  ),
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

class _SwipeableTransactionRow extends ConsumerWidget {
  final Expense expense;
  final bool isLast;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final VoidCallback? onEnterSelectionMode;

  const _SwipeableTransactionRow({
    super.key,
    required this.expense,
    this.isLast = false,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    this.onEnterSelectionMode,
  });

  Future<void> _softDelete(BuildContext context, WidgetRef ref) async {
    AppHaptics.mediumImpact();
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
              } catch (e, st) {
                reportNonFatal(e, st, 'history.undo_delete_prior');
              }
              await ref.read(expenseRepositoryProvider).insert(expense);
              ref
                  .read(historyPaginatedProvider.notifier)
                  .addOptimistically(expense);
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
    final isMasked = ref.watch(privacyModeProvider);
    final dateLabel = DateFormat('MMM d').format(expense.date);
    final colors = context.appColors;

    return Container(
      decoration: BoxDecoration(
        color: isSelectionMode && isSelected
            ? colors.primaryContainer.withValues(alpha: 0.24)
            : colors.surfaceContainerLow,
        borderRadius: isLast
            ? BorderRadius.only(
                bottomLeft: AppRadius.lg,
                bottomRight: AppRadius.lg,
              )
            : BorderRadius.zero,
        border: Border(
          left: BorderSide(color: colors.surfaceContainerHighest),
          right: BorderSide(color: colors.surfaceContainerHighest),
          bottom: BorderSide(
            color: isLast
                ? colors.surfaceContainerHighest
                : colors.outlineVariant.withValues(alpha: 0.2),
          ),
        ),
      ),
      child: Dismissible(
        key: ValueKey(expense.id),
        direction: isSelectionMode
            ? DismissDirection.none
            : DismissDirection.endToStart,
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
            if (isSelectionMode) {
              onToggleSelect?.call();
              return;
            }
            AppHaptics.lightImpact();
            _edit(context);
          },
          onLongPress: () {
            if (isSelectionMode) {
              onToggleSelect?.call();
              return;
            }
            TransactionActionSheet.show(
              context,
              expense,
              onSelectMultiple: onEnterSelectionMode,
            );
          },
          borderRadius: isLast
              ? BorderRadius.only(
                  bottomLeft: AppRadius.lg,
                  bottomRight: AppRadius.lg,
                )
              : BorderRadius.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm + 2,
            ),
            child: Row(
              children: [
                if (isSelectionMode) ...[
                  Icon(
                    isSelected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: isSelected ? colors.primary : colors.outline,
                    size: 22,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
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
                        style: AppTextStyles.bodyLg(
                          color: context.appColors.onSurface,
                        ),
                      ),
                      if (expense.note != null && expense.note!.isNotEmpty)
                        _buildHighlightedNote(
                          expense.note!,
                          ref.watch(historyFiltersProvider).searchText,
                          context,
                        ),
                      if (expense.tags.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Wrap(
                            spacing: 4,
                            children: expense.tags
                                .map(
                                  (t) => Text(
                                    '#${t.name}',
                                    style: AppTextStyles.labelCaps(
                                      color: context.appColors.primary,
                                    ),
                                  ),
                                )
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
                      '-${formatCurrency(expense.amount, currencyCode, isMasked: isMasked)}',
                      style: AppTextStyles.dataMono(
                        color: context.appColors.onSurface,
                      ),
                    ),
                    Text(
                      dateLabel,
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.onSurfaceVariant,
                      ),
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
    String note,
    String query,
    BuildContext context,
  ) {
    final style =
        AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant);
    final trimmedQuery = query.trim().toLowerCase();
    final noteLower = note.toLowerCase();

    if (trimmedQuery.isEmpty || !noteLower.contains(trimmedQuery)) {
      return Text(
        note,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    final startIndex = noteLower.indexOf(trimmedQuery);
    final endIndex = startIndex + trimmedQuery.length;

    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: style,
        children: [
          if (startIndex > 0) TextSpan(text: note.substring(0, startIndex)),
          TextSpan(
            text: note.substring(startIndex, endIndex),
            style: style.copyWith(
              color: context.appColors.primary,
              fontWeight: FontWeight.bold,
              backgroundColor:
                  context.appColors.primary.withValues(alpha: 0.18),
            ),
          ),
          if (endIndex < note.length) TextSpan(text: note.substring(endIndex)),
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
