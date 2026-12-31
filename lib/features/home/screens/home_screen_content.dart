part of 'home_screen.dart';

class _HomeContent extends ConsumerWidget {
  final List<Expense> expenses;
  final VoidCallback onAdd;

  const _HomeContent({super.key, required this.expenses, required this.onAdd});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = Money.sum(expenses.map((e) => e.amount));
    final layout = ref.watch(homeLayoutProvider);

    final Map<String, Money> catTotals = {};
    for (final e in expenses) {
      catTotals[e.categoryId] =
          (catTotals[e.categoryId] ?? Money.zero) + e.amount;
    }
    final topCategories = catTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final Map<String, List<Expense>> byDate = {};
    for (final e in expenses) {
      final key = DateFormat('MMM d, yyyy').format(e.date);
      byDate.putIfAbsent(key, () => []).add(e);
    }

    List<Widget> buildSection(HomeSectionId id) {
      switch (id) {
        case HomeSectionId.heroSummary:
          return [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Consumer(
                  builder: (context, ref, child) {
                    final budgetsAsync = ref.watch(homeBudgetsProvider);
                    final currencyCode = ref.watch(currencyProvider);
                    return budgetsAsync.when(
                      data: (budgets) {
                        final overallBudget = Money.sum(
                          budgets
                              .where((b) => b.categoryId == null)
                              .map((b) => b.amount),
                        );
                        return _RotatingStatCard(
                          total: total,
                          expenses: expenses,
                          budget: overallBudget,
                          currencyCode: currencyCode,
                        );
                      },
                      loading: () => const ShimmerBox.card(height: 110),
                      error: (_, __) => _RotatingStatCard(
                        total: total,
                        expenses: expenses,
                        budget: Money.zero,
                        currencyCode: currencyCode,
                      ),
                    );
                  },
                ),
              ),
            ),
          ];
        case HomeSectionId.cashFlow:
          return const [
            SliverToBoxAdapter(child: CashFlowSummaryCard()),
          ];
        case HomeSectionId.alerts:
          return const [
            SliverToBoxAdapter(child: DueBillsBanner()),
            SliverToBoxAdapter(child: MissedDaysBanner()),
          ];
        case HomeSectionId.topCategories:
          return [
            SliverToBoxAdapter(
              child: AnimatedSize(
                duration: AppMotion.of(context, AppMotion.slow),
                curve: AppMotion.curveOf(context, AppMotion.emphasized),
                child: topCategories.length <= 1
                    ? const SizedBox(width: double.infinity)
                    : SizedBox(
                        height: 168,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          itemCount: topCategories.length > 10
                              ? 10
                              : topCategories.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: AppSpacing.md),
                          itemBuilder: (context, i) {
                            final entry = topCategories[i];
                            return _CategoryChip(
                              categoryId: entry.key,
                              amount: entry.value,
                            );
                          },
                        ),
                      ),
              ),
            ),
          ];
        case HomeSectionId.quickPresets:
          return const [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(
                  top: AppSpacing.sm,
                  bottom: AppSpacing.xs,
                ),
                child: QuickPresetStrip(allowQuickLog: true),
              ),
            ),
            SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
          ];
        case HomeSectionId.recentActivity:
          return [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'RECENT ACTIVITY',
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        context.go(AppRoutes.history);
                      },
                      child: Text(
                        'SEE ALL',
                        style: AppTextStyles.labelCaps(
                          color: context.appColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final entry in byDate.entries) ...[
              SliverToBoxAdapter(
                child: _DateHeader(label: entry.key),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final expense = entry.value[i];
                    return Dismissible(
                      key: ValueKey(expense.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: context.appColors.error,
                        child: Icon(
                          Icons.delete_outline,
                          color: context.appColors.onError,
                        ),
                      ),
                      confirmDismiss: (_) async {
                        AppHaptics.mediumImpact();
                        ref
                            .read(historyPaginatedProvider.notifier)
                            .removeOptimistically(expense);

                        final deleteFuture = ref
                            .read(expenseRepositoryProvider)
                            .delete(expense.id, userId: expense.userId);
                        ref.invalidate(monthlyExpensesProvider);
                        ref.invalidate(allExpensesProvider);
                        ref.invalidate(homeBudgetsProvider);

                        if (context.mounted) {
                          ScaffoldMessenger.of(context).clearSnackBars();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('Expense deleted'),
                              duration: const Duration(seconds: 3),
                              behavior: SnackBarBehavior.floating,
                              margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.mdAll,
                              ),
                              action: SnackBarAction(
                                label: 'UNDO',
                                textColor: context.appColors.primary,
                                onPressed: () async {
                                  AppHaptics.lightImpact();
                                  try {
                                    await deleteFuture;
                                  } catch (e, st) {
                                    reportNonFatal(
                                      e,
                                      st,
                                      'home.undo_delete_prior',
                                    );
                                  }
                                  await ref
                                      .read(expenseRepositoryProvider)
                                      .insert(expense);
                                  ref
                                      .read(historyPaginatedProvider.notifier)
                                      .addOptimistically(expense);
                                  ref.invalidate(monthlyExpensesProvider);
                                  ref.invalidate(allExpensesProvider);
                                  ref.invalidate(homeBudgetsProvider);
                                },
                              ),
                            ),
                          );
                        }
                        return true;
                      },
                      child: _TransactionTile(
                        expense: expense,
                        onTap: () {
                          AppHaptics.lightImpact();
                          context.push(AppRoutes.addExpense, extra: expense);
                        },
                        onLongPress: () {
                          TransactionActionSheet.show(context, expense);
                        },
                      ),
                    );
                  },
                  childCount: entry.value.length,
                ),
              ),
            ],
          ];
      }
    }

    final dynamicSlivers = <Widget>[
      for (final section in layout.sections)
        if (section.enabled) ...buildSection(section.id),
    ];

    return RefreshIndicator(
      color: context.appColors.primaryContainer,
      backgroundColor: context.appColors.surfaceContainerHigh,
      onRefresh: () async {
        ref.invalidate(monthlyExpensesProvider);
        ref.invalidate(homeBudgetsProvider);
        await ref.read(monthlyExpensesProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          if (dynamicSlivers.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.dashboard_customize_outlined,
                      size: 42,
                      color: context.appColors.onSurfaceVariant,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'All Home sections are hidden',
                      style: AppTextStyles.titleMd(
                        color: context.appColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: () => _showHomeLayoutSheet(context),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('Customize Dashboard'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...dynamicSlivers,
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }
}
