part of 'home_screen.dart';

class _RotatingStatCard extends ConsumerStatefulWidget {
  final Money total;
  final List<Expense> expenses;
  final Money budget;
  final String currencyCode;
  const _RotatingStatCard({
    required this.total,
    required this.expenses,
    required this.budget,
    required this.currencyCode,
  });

  @override
  ConsumerState<_RotatingStatCard> createState() => _RotatingStatCardState();
}

class _RotatingStatCardState extends ConsumerState<_RotatingStatCard> {
  final PageController _pageController = PageController();
  Timer? _timer;
  int _currentPage = 0;
  Money _prevTotal = Money.zero;
  int? _scrubbedDay;

  @override
  void initState() {
    super.initState();
    _prevTotal = widget.total;
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _RotatingStatCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.total != widget.total) {
      _prevTotal = oldWidget.total;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!mounted || _scrubbedDay != null) return;
      int nextPage = (_currentPage + 1) % 3;
      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      );
    });
  }

  void _onPageChanged(int index) {
    AppHaptics.selectionClick();
    setState(() {
      _currentPage = index;
    });
    _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final selectedMonth = ref.watch(currentMonthProvider);
    final isCurrentMonth =
        selectedMonth.year == now.year && selectedMonth.month == now.month;
    final lastDayOfMonth =
        DateTime(selectedMonth.year, selectedMonth.month + 1, 0);
    final daysInMonth = lastDayOfMonth.day;
    final currentDay = isCurrentMonth ? now.day : daysInMonth;
    final remainingDays =
        isCurrentMonth ? (daysInMonth - now.day + 1).clamp(1, 31) : 1;

    final isMasked = ref.watch(privacyModeProvider);

    final Map<int, Money> dailyMap = {};
    for (final e in widget.expenses) {
      if (e.date.year == selectedMonth.year &&
          e.date.month == selectedMonth.month) {
        dailyMap[e.date.day] = (dailyMap[e.date.day] ?? Money.zero) + e.amount;
      }
    }
    final List<Money> cumulativeData = [];
    Money running = Money.zero;
    for (int d = 1; d <= currentDay; d++) {
      running += (dailyMap[d] ?? Money.zero);
      cumulativeData.add(running);
    }

    final hasBudget = widget.budget.isPositive;
    final remainingBudget = widget.budget - widget.total;
    final isOverBudget = hasBudget && widget.total > widget.budget;
    final safePerDay = (hasBudget && !isOverBudget)
        ? remainingBudget.divideByInt(remainingDays)
        : Money.zero;
    final avgPerDay = (widget.total.isPositive && currentDay > 0)
        ? widget.total.divideByInt(currentDay)
        : Money.zero;

    final Money displayTotal = _scrubbedDay != null &&
            _scrubbedDay! >= 1 &&
            _scrubbedDay! <= cumulativeData.length
        ? cumulativeData[_scrubbedDay! - 1]
        : widget.total;

    final totalSpentWidget = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          _scrubbedDay != null
              ? 'DAY $_scrubbedDay CUMULATIVE SPEND'
              : 'TOTAL SPENT',
          style: AppTextStyles.labelCaps(
            color: _scrubbedDay != null
                ? context.appColors.secondary
                : context.appColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(
            begin: _prevTotal.toChartDouble(),
            end: displayTotal.toChartDouble(),
          ),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          builder: (context, animatedVal, _) {
            return Text(
              formatCurrency(
                Money.fromDouble(animatedVal),
                widget.currencyCode,
                isMasked: isMasked,
              ),
              style: AppTextStyles.dataMonoHero(
                color: context.appColors.primaryContainer,
              ),
            );
          },
        ),
      ],
    );

    final daysLeft = isCurrentMonth ? (daysInMonth - now.day) : 0;
    final daysLeftWidget = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'DAYS LEFT IN MONTH',
          style: AppTextStyles.labelCaps(
            color: context.appColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '$daysLeft',
          style: AppTextStyles.dataMonoHero(
            color: context.appColors.primaryContainer,
          ),
        ),
      ],
    );

    int daysSince = 0;
    if (widget.expenses.isNotEmpty) {
      final mostRecent = widget.expenses
          .reduce((a, b) => a.date.isAfter(b.date) ? a : b)
          .date;
      daysSince = now.difference(mostRecent).inDays;
      if (daysSince < 0) daysSince = 0;
    }
    final daysSinceWidget = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'DAYS SINCE LAST EXPENSE',
          style: AppTextStyles.labelCaps(
            color: context.appColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          widget.expenses.isNotEmpty ? '$daysSince' : 'N/A',
          style: AppTextStyles.dataMonoHero(
            color: context.appColors.primaryContainer,
          ),
        ),
      ],
    );

    return GestureDetector(
      onLongPress: () {
        AppHaptics.mediumImpact();
        ref.read(privacyModeProvider.notifier).toggle();
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ref.read(privacyModeProvider)
                  ? 'Privacy Mode enabled — Balances hidden'
                  : 'Privacy Mode disabled — Balances visible',
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          ),
        );
      },
      onDoubleTap: () {
        AppHaptics.selectionClick();
        ref.read(privacyModeProvider.notifier).toggle();
      },
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: context.appColors.surfaceContainerLow,
          borderRadius: AppRadius.card,
          border: Border.all(color: context.appColors.cardBorder),
          boxShadow: [
            BoxShadow(
              color: context.appColors.primaryContainer.withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isOverBudget
                        ? context.appColors.errorContainer
                            .withValues(alpha: 0.15)
                        : (hasBudget
                            ? context.appColors.secondaryContainer
                                .withValues(alpha: 0.15)
                            : context.appColors.primaryContainer
                                .withValues(alpha: 0.12)),
                    borderRadius: AppRadius.pill,
                    border: Border.all(
                      color: isOverBudget
                          ? context.appColors.error.withValues(alpha: 0.35)
                          : (hasBudget
                              ? context.appColors.secondary
                                  .withValues(alpha: 0.35)
                              : context.appColors.primaryContainer
                                  .withValues(alpha: 0.25)),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOverBudget
                            ? Icons.warning_amber_rounded
                            : (hasBudget
                                ? Icons.bolt_rounded
                                : Icons.speed_rounded),
                        size: 13,
                        color: isOverBudget
                            ? context.appColors.error
                            : (hasBudget
                                ? context.appColors.secondary
                                : context.appColors.primary),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isOverBudget
                            ? 'Over by ${formatCurrency(-remainingBudget, widget.currencyCode, isMasked: isMasked)}'
                            : (hasBudget
                                ? '${formatCurrency(safePerDay, widget.currencyCode, isMasked: isMasked)}/day safe'
                                : 'Avg ${formatCurrency(avgPerDay, widget.currencyCode, isMasked: isMasked)}/day'),
                        style: AppTextStyles.labelCaps(
                          color: isOverBudget
                              ? context.appColors.error
                              : (hasBudget
                                  ? context.appColors.secondary
                                  : context.appColors.primary),
                        ).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isMasked)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.lock_outline_rounded,
                          size: 12,
                          color: context.appColors.outline,
                        ),
                      ),
                    Text(
                      'HOLD TO HIDE',
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.outline.withValues(alpha: 0.6),
                      ).copyWith(fontSize: 9),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: 84,
              child: PageView(
                controller: _pageController,
                onPageChanged: _onPageChanged,
                children: [totalSpentWidget, daysLeftWidget, daysSinceWidget],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(3, (index) {
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  height: 5,
                  width: _currentPage == index ? 14 : 5,
                  decoration: BoxDecoration(
                    color: _currentPage == index
                        ? context.appColors.primary
                        : context.appColors.outlineVariant
                            .withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
            const SizedBox(height: AppSpacing.md),
            if (cumulativeData.isNotEmpty)
              _buildSparklineSection(
                context: context,
                dailyMap: dailyMap,
                cumulativeData: cumulativeData,
                displayTotal: displayTotal,
                daysInMonth: daysInMonth,
                currentDay: currentDay,
                isMasked: isMasked,
              ),
            if (widget.budget.isPositive) ...[
              const SizedBox(height: AppSpacing.xs),
              ClipRRect(
                borderRadius: AppRadius.pill,
                child: LinearProgressIndicator(
                  value: widget.total.ratioTo(widget.budget).clamp(0.0, 1.0),
                  minHeight: 6,
                  color: isOverBudget
                      ? context.appColors.error
                      : context.appColors.primaryContainer,
                  backgroundColor:
                      context.appColors.surfaceVariant.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(widget.total.ratioTo(widget.budget) * 100).toInt()}% of budget',
                    style: AppTextStyles.labelCaps(
                      color: context.appColors.onSurfaceVariant,
                    ).copyWith(fontSize: 10),
                  ),
                  Text(
                    'Budget: ${formatCurrency(widget.budget, widget.currencyCode, isMasked: isMasked)}',
                    style: AppTextStyles.labelCaps(
                      color: isOverBudget
                          ? context.appColors.error
                          : context.appColors.outline,
                    ).copyWith(fontSize: 10),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'No overall budget set',
                    style: AppTextStyles.labelCaps(
                      color: context.appColors.onSurfaceVariant
                          .withValues(alpha: 0.6),
                    ).copyWith(fontSize: 10),
                  ),
                  GestureDetector(
                    onTap: () {
                      AppHaptics.lightImpact();
                      context.push(AppRoutes.budgets);
                    },
                    child: Text(
                      'SET BUDGET',
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.primary,
                      ).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSparklineSection({
    required BuildContext context,
    required Map<int, Money> dailyMap,
    required List<Money> cumulativeData,
    required Money displayTotal,
    required int daysInMonth,
    required int currentDay,
    required bool isMasked,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        children: [
          if (_scrubbedDay != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: context.appColors.secondary.withValues(alpha: 0.15),
                  borderRadius: AppRadius.pill,
                  border: Border.all(
                    color: context.appColors.secondary.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.touch_app_rounded,
                      size: 13,
                      color: context.appColors.secondary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Day $_scrubbedDay: ${formatCurrency(dailyMap[_scrubbedDay!] ?? Money.zero, widget.currencyCode, isMasked: isMasked)} on date • ${formatCurrency(displayTotal, widget.currencyCode, isMasked: isMasked)} cumulative',
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.secondary,
                      ).copyWith(fontSize: 9.5),
                    ),
                  ],
                ),
              ),
            ),
          _SpendVelocitySparkline(
            cumulativeSpend:
                cumulativeData.map((m) => m.toChartDouble()).toList(),
            maxBudget: widget.budget.toChartDouble(),
            totalDays: daysInMonth,
            currentDay: currentDay,
            scrubbedDay: _scrubbedDay,
            primaryColor: context.appColors.primaryContainer,
            guideColor: context.appColors.outline,
            accentColor: context.appColors.secondary,
            onScrub: (day) {
              if (_scrubbedDay != day) {
                AppHaptics.selectionClick();
                setState(() => _scrubbedDay = day);
              }
            },
            onScrubEnd: () => setState(() => _scrubbedDay = null),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Day 1',
                style: AppTextStyles.labelCaps(color: context.appColors.outline)
                    .copyWith(fontSize: 9),
              ),
              Text(
                'Scrub curve to inspect daily pace',
                style: AppTextStyles.labelCaps(
                  color: context.appColors.outline.withValues(alpha: 0.6),
                ).copyWith(fontSize: 8),
              ),
              Text(
                'Day $daysInMonth',
                style: AppTextStyles.labelCaps(color: context.appColors.outline)
                    .copyWith(fontSize: 9),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
