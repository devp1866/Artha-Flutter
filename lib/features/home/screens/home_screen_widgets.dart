part of 'home_screen.dart';

class _CategoryChip extends ConsumerWidget {
  final String categoryId;
  final Money amount;

  const _CategoryChip({required this.categoryId, required this.amount});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryProvider);
    final cat = ref.watch(categoryProvider.notifier).byId(categoryId);
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);

    final budgetsAsync = ref.watch(homeBudgetsProvider);
    final budgets = budgetsAsync.valueOrNull ?? const [];
    final categoryBudget = budgets.cast<Budget?>().firstWhere(
          (b) => b?.categoryId == categoryId,
          orElse: () => null,
        );

    final hasBudget =
        categoryBudget != null && categoryBudget.amount.isPositive;
    final budgetAmount = hasBudget ? categoryBudget.amount : Money.zero;
    final ratio =
        hasBudget ? amount.ratioTo(budgetAmount).clamp(0.0, 1.0) : 0.0;
    final isOver = hasBudget && amount > budgetAmount;
    final percent =
        hasBudget ? (amount.ratioTo(budgetAmount) * 100).toInt() : 0;

    final progressColor = isOver
        ? context.appColors.error
        : ratio >= 0.85
            ? const Color(0xFFF59E0B)
            : cat.color;

    return PressScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
        borderRadius: AppRadius.card,
        onTap: () {
          final expenses = ref.read(monthlyExpensesProvider).valueOrNull ?? [];
          final selectedMonth = ref.read(currentMonthProvider);
          CategoryDrilldownSheet.show(
            context: context,
            categoryId: categoryId,
            allMonthExpenses: expenses,
            selectedMonth: selectedMonth,
          );
        },
        child: Container(
          width: 152,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: context.appColors.surfaceContainer,
            borderRadius: AppRadius.card,
            border: Border.all(
              color: isOver
                  ? context.appColors.error.withValues(alpha: 0.4)
                  : context.appColors.cardBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: cat.color.withValues(alpha: 0.12),
                      borderRadius: AppRadius.smAll,
                    ),
                    child: Icon(cat.icon, color: cat.color, size: 20),
                  ),
                  if (hasBudget)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: progressColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isOver ? 'OVER' : '$percent%',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: progressColor,
                        ),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                cat.name,
                style: AppTextStyles.bodySm(
                  color: context.appColors.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatCurrency(amount, currencyCode, isMasked: isMasked),
                  style: AppTextStyles.titleMd(
                    color: context.appColors.onSurface,
                  ),
                ),
              ),
              if (hasBudget) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 4,
                    color: progressColor,
                    backgroundColor: context.appColors.surfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '/ ${formatCurrency(budgetAmount, currencyCode, isMasked: isMasked)}',
                  style: AppTextStyles.labelCaps(
                    color: isOver
                        ? context.appColors.error
                        : context.appColors.outline,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ] else ...[
                const SizedBox(height: 4),
                Text(
                  'No cap set',
                  style: AppTextStyles.labelCaps(
                    color: context.appColors.onSurfaceVariant
                        .withValues(alpha: 0.5),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _DateHeader extends StatelessWidget {
  final String label;
  const _DateHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs + 2,
      ),
      color: context.appColors.surfaceContainerLowest.withValues(alpha: 0.50),
      child: Text(
        label.toUpperCase(),
        style: AppTextStyles.labelCaps(
          color: context.appColors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TransactionTile extends ConsumerWidget {
  final Expense expense;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _TransactionTile({required this.expense, this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryProvider);
    final cat = ref.watch(categoryProvider.notifier).byId(expense.categoryId);
    final currencyCode = ref.watch(currencyProvider);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: cat.color.withValues(alpha: 0.12),
                borderRadius: AppRadius.smAll,
              ),
              child: Icon(cat.icon, color: cat.color, size: 22),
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
                    Text(
                      expense.note!,
                      style: AppTextStyles.bodySm(
                        color: context.appColors.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Text(
              formatCurrency(
                expense.amount,
                currencyCode,
                isMasked: ref.watch(privacyModeProvider),
              ),
              style: AppTextStyles.titleMd(color: context.appColors.onSurface),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({super.key, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.stackGap),
        child: StaggeredEntrance(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color:
                    context.appColors.primaryContainer.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.receipt_long_outlined,
                color: context.appColors.primary,
                size: 36,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No expenses yet',
              style: AppTextStyles.titleMd(color: context.appColors.onSurface),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Tap + to record your first expense.',
              style: AppTextStyles.bodySm(
                color: context.appColors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.stackGap),
            ElevatedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Expense'),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

void _showHomeLayoutSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.appColors.surfaceContainerLow,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => const _HomeLayoutSheet(),
  );
}

class _HomeLayoutSheet extends ConsumerWidget {
  const _HomeLayoutSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(homeLayoutProvider);
    final colors = context.appColors;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.outlineVariant.withValues(alpha: 0.4),
                  borderRadius: AppRadius.pill,
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Customize Home',
                      style: AppTextStyles.titleMd(color: colors.onSurface),
                    ),
                    Text(
                      'Reorder or hide dashboard widgets',
                      style: AppTextStyles.bodyXs(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () {
                    AppHaptics.selectionClick();
                    ref.read(homeLayoutProvider.notifier).resetDefault();
                  },
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.55,
              ),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: layout.sections.length,
                onReorder: (oldIndex, newIndex) {
                  AppHaptics.selectionClick();
                  ref
                      .read(homeLayoutProvider.notifier)
                      .reorder(oldIndex, newIndex);
                },
                itemBuilder: (ctx, i) {
                  final sec = layout.sections[i];
                  return Container(
                    key: ValueKey(sec.id),
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: AppRadius.mdAll,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: 2,
                      ),
                      leading: ReorderableDragStartListener(
                        index: i,
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      title: Text(
                        sec.id.title,
                        style: AppTextStyles.bodyMd(color: colors.onSurface)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        sec.id.subtitle,
                        style: AppTextStyles.bodyXs(
                          color: colors.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Switch.adaptive(
                        value: sec.enabled,
                        onChanged: (v) {
                          AppHaptics.selectionClick();
                          ref
                              .read(homeLayoutProvider.notifier)
                              .toggleSection(sec.id, v);
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
