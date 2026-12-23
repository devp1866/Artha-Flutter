import 'dart:math';


import '../../../core/utils/money.dart';
import '../../analytics/models/budget.dart';
import '../../analytics/providers/budget_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../subscriptions/models/subscription.dart';
import '../../subscriptions/providers/subscription_provider.dart';
import '../models/insight_data.dart';
import 'insight_repository.dart';

class InsightComputationService {
  final InsightRepository _insightRepo;
  final ExpenseRepository _expenseRepo;
  final BudgetRepository _budgetRepo;
  final SubscriptionRepository _subRepo;

  InsightComputationService(this._insightRepo, this._expenseRepo, this._budgetRepo, this._subRepo);

  /// Computes the insights for a given [month] and [userId].
  /// If [forceRefresh] is false and cache is fresh, returns cached data.
  Future<InsightData> computeInsights({
    required String userId,
    required DateTime month,
    bool forceRefresh = false,
  }) async {
    final targetMonth = DateTime(month.year, month.month, 1);

    // 1. Check Cache
    if (!forceRefresh) {
      final cached = await _insightRepo.fetchInsight(userId, targetMonth);
      if (cached != null && cached.computedAt != null) {
        final age = DateTime.now().difference(cached.computedAt!);
        if (age.inHours < 4) {
          return cached;
        }
      }
    }

    // 2. Fetch required data — only the last 4 months (current + 3 trailing)
    final rangeStart = DateTime(targetMonth.year, targetMonth.month - 3, 1);
    final rangeEnd = DateTime(targetMonth.year, targetMonth.month + 1, 0);
    final allExpenses = await _expenseRepo.fetchForRange(
      userId: userId,
      from: rangeStart,
      to: rangeEnd,
    );
    
    // Budgets for current month
    final budgets = await _budgetRepo.fetchForMonth(
      userId: userId,
      year: targetMonth.year,
      month: targetMonth.month,
    );

    // 3. Filter expenses
    final currentMonthExpenses = _filterByMonth(allExpenses, targetMonth);
    
    final lastMonth = DateTime(targetMonth.year, targetMonth.month - 1, 1);
    final lastMonthExpenses = _filterByMonth(allExpenses, lastMonth);

    // trailing 3 months (excluding current month, as per "3 completed months prior")
    final t3m1 = DateTime(targetMonth.year, targetMonth.month - 1, 1);
    final t3m2 = DateTime(targetMonth.year, targetMonth.month - 2, 1);
    final t3m3 = DateTime(targetMonth.year, targetMonth.month - 3, 1);
    final trailing3MonthsExpenses = allExpenses.where((e) {
      final m = DateTime(e.date.year, e.date.month, 1);
      return m == t3m1 || m == t3m2 || m == t3m3;
    }).toList();

    // 4. Calculate Sub-components
    
    final currentTotal = _sum(currentMonthExpenses);
    final lastTotal = _sum(lastMonthExpenses);

    // --- Forecast ---
    final now = DateTime.now();
    final isCurrentMonth = targetMonth.year == now.year && targetMonth.month == now.month;
    final daysInMonth = _daysInMonth(targetMonth.year, targetMonth.month);
    
    // Active subscriptions not already reflected in this month's expenses
    Money subscriptionCost = Money.zero;
    if (isCurrentMonth) {
      try {
        final subs = await _subRepo.fetchAll(userId);
        final notes = currentMonthExpenses
            .map((e) => (e.note ?? '').toLowerCase())
            .toList();
        for (final Subscription s in subs.where((s) => s.isActive)) {
          final name = s.name.toLowerCase();
          final captured = name.isNotEmpty && notes.any((n) => n.contains(name));
          if (!captured) subscriptionCost += s.monthlyCost;
        }
      } catch (_) {
        subscriptionCost = Money.zero;
      }
    }

    Money projectedMonthTotal = Money.zero;
    if (isCurrentMonth) {
      final elapsedDays = max(1, now.day);
      projectedMonthTotal =
          currentTotal.multiplyByFraction(daysInMonth, elapsedDays) +
              subscriptionCost;
    } else {
      projectedMonthTotal = currentTotal;
    }

    final totalTrailing3Month = _sum(trailing3MonthsExpenses);
    // Number of days in the 3 previous months
    final daysInT3M = _daysInMonth(t3m1.year, t3m1.month) +
        _daysInMonth(t3m2.year, t3m2.month) +
        _daysInMonth(t3m3.year, t3m3.month);

    final trailing3MonthDailyRate = daysInT3M > 0
        ? totalTrailing3Month.divideByInt(daysInT3M)
        : Money.zero;
    final toleranceCap = daysInT3M > 0
        ? totalTrailing3Month
            .multiplyByFraction(daysInMonth, daysInT3M)
            .multiplyByRatio(1.1)
        : Money.zero;
    final onTrack = isCurrentMonth
        ? projectedMonthTotal <= toleranceCap
        : currentTotal <= toleranceCap;

    final forecast = Forecast(
      projectedMonthTotal: projectedMonthTotal,
      trailing3MonthAverageDailyRate: trailing3MonthDailyRate,
      onTrack: onTrack,
      subscriptionCost: subscriptionCost,
    );

    // --- Spending Patterns ---
    final patterns = _calculateSpendingPatterns(currentMonthExpenses);

    // --- Month Comparison ---
    final pctChange = lastTotal.isPositive
        ? (currentTotal - lastTotal).ratioTo(lastTotal) * 100
        : 0.0;
    
    final categoryTotalsCurrent = _groupByCategory(currentMonthExpenses);
    final categoryTotalsLast = _groupByCategory(lastMonthExpenses);
    final allCategoryIds = {...categoryTotalsCurrent.keys, ...categoryTotalsLast.keys};
    
    final categoryBreakdowns = allCategoryIds.map((cId) {
      return CategoryComparison(
        categoryId: cId,
        currentSpend: categoryTotalsCurrent[cId] ?? Money.zero,
        previousSpend: categoryTotalsLast[cId] ?? Money.zero,
      );
    }).toList();
    categoryBreakdowns.sort((a, b) => b.currentSpend.compareTo(a.currentSpend));

    final monthComparison = MonthComparison(
      currentTotal: currentTotal,
      previousTotal: lastTotal,
      percentageChange: pctChange,
      categoryBreakdown: categoryBreakdowns,
    );

    // --- Health Breakdown ---
    final healthBreakdown = _calculateHealthBreakdown(
      currentMonthExpenses: currentMonthExpenses,
      budgets: budgets,
      categoryTotalsCurrent: categoryTotalsCurrent,
      targetMonth: targetMonth,
      currentTotal: currentTotal,
      lastTotal: lastTotal,
      projectedMonthTotal: projectedMonthTotal,
    );

    // Calculate total score
    final bonus = healthBreakdown.streak >= 5 ? 3 : 0;
    final totalScore = (((healthBreakdown.budgetAdherence +
                        healthBreakdown.loggingConsistency +
                        healthBreakdown.spendConsistency +
                        healthBreakdown.monthlyTrend +
                        healthBreakdown.budgetCoverage) / 5).round() + bonus);

    // 5. Build Result
    final insightData = InsightData(
      userId: userId,
      month: targetMonth,
      healthScore: totalScore.clamp(0, 100),
      healthBreakdown: healthBreakdown,
      spendingPatterns: patterns,
      forecast: forecast,
      monthComparison: monthComparison,
    );

    // 6. Save and Return
    await _insightRepo.upsertInsight(insightData);
    
    return insightData;
  }

  List<Expense> _filterByMonth(List<Expense> all, DateTime month) {
    return all.where((e) => e.date.year == month.year && e.date.month == month.month).toList();
  }

  Money _sum(List<Expense> expenses) {
    return Money.sum(expenses.map((e) => e.amount));
  }

  Map<String, Money> _groupByCategory(List<Expense> expenses) {
    final map = <String, Money>{};
    for (var e in expenses) {
      map[e.categoryId] = (map[e.categoryId] ?? Money.zero) + e.amount;
    }
    return map;
  }

  int _daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  SpendingPatterns _calculateSpendingPatterns(List<Expense> expenses) {
    if (expenses.isEmpty) {
      return const SpendingPatterns(
        highestSpendingDayOfWeek: 1,
        perDayAverages: {},
        averageExpenseAmount: Money.zero,
        totalTransactionCount: 0,
      );
    }

    // day of week totals and counts
    final dowTotals = List.filled(8, Money.zero); // 1..7 (Monday..Sunday)
    final dowCounts = List.filled(8, 0);

    final catCounts = <String, int>{};

    for (var e in expenses) {
      final dow = e.date.weekday;
      dowTotals[dow] = dowTotals[dow] + e.amount;
      dowCounts[dow] += 1;
      
      catCounts[e.categoryId] = (catCounts[e.categoryId] ?? 0) + 1;
    }

    int highestDow = 1;
    Money maxAvg = const Money.fromMinorUnits(-1);
    final perDayAvgs = <String, Money>{};
    final dowNames = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    for (int i = 1; i <= 7; i++) {
      final avg = dowCounts[i] > 0
          ? dowTotals[i].divideByInt(dowCounts[i])
          : Money.zero;
      perDayAvgs[dowNames[i]] = avg;
      
      if (avg > maxAvg) {
        maxAvg = avg;
        highestDow = i;
      }
    }

    String? mostFreqCat;
    int maxCatCount = 0;
    catCounts.forEach((cat, count) {
      if (count > maxCatCount) {
        maxCatCount = count;
        mostFreqCat = cat;
      }
    });

    final totalAmount = _sum(expenses);

    return SpendingPatterns(
      highestSpendingDayOfWeek: highestDow,
      perDayAverages: perDayAvgs,
      mostFrequentCategoryId: mostFreqCat,
      averageExpenseAmount: totalAmount.divideByInt(expenses.length),
      totalTransactionCount: expenses.length,
    );
  }

  HealthBreakdown _calculateHealthBreakdown({
    required List<Expense> currentMonthExpenses,
    required List<Budget> budgets,
    required Map<String, Money> categoryTotalsCurrent,
    required DateTime targetMonth,
    required Money currentTotal,
    required Money lastTotal,
    required Money projectedMonthTotal,
  }) {
    // If there's absolutely no data, return a zero score instead of a misleading 75
    if (currentMonthExpenses.isEmpty && lastTotal.isZero) {
      return const HealthBreakdown(
        budgetAdherence: 0.0,
        loggingConsistency: 0.0,
        spendConsistency: 0.0,
        monthlyTrend: 0.0,
        budgetCoverage: 0.0,
        grade: 'N/A',
        summary: 'Not enough data yet. Log some expenses to generate a health score!',
      );
    }

    // 1. Budget Adherence
    double budgetAdherenceScore = 100.0;
    if (budgets.isNotEmpty) {
      int overBudgetCategories = 0;
      for (var b in budgets) {
        if (b.categoryId != null) {
          final spend = categoryTotalsCurrent[b.categoryId] ?? Money.zero;
          if (spend > b.amount) {
            overBudgetCategories++;
          }
        } else {
          if (currentTotal > b.amount) {
            overBudgetCategories++;
          }
        }
      }
      budgetAdherenceScore = 100.0 - ((overBudgetCategories / budgets.length) * 100.0);
    }

    // 2. Logging Consistency — based on active weeks (7-day blocks)
    final now = DateTime.now();
    final isCurrent = targetMonth.year == now.year && targetMonth.month == now.month;
    final endRef = isCurrent ? now : DateTime(targetMonth.year, targetMonth.month + 1, 0);
    final totalWeeks = max(1, (endRef.day / 7).ceil());
    final activeWeeks = currentMonthExpenses
        .map((e) => (e.date.day - 1) ~/ 7)
        .where((w) => w < totalWeeks)
        .toSet()
        .length;
    double loggingConsistencyScore = (activeWeeks / totalWeeks) * 100.0;
    if (currentMonthExpenses.isNotEmpty) {
      loggingConsistencyScore = max(30.0, loggingConsistencyScore);
    }

    // 3. Spend Consistency — lower spend than last month is always perfect
    double spendConsistencyScore = 100.0;
    if (lastTotal.isPositive && projectedMonthTotal > lastTotal) {
      spendConsistencyScore = max(
        0.0,
        100.0 - (projectedMonthTotal - lastTotal).ratioTo(lastTotal) * 100.0,
      );
    }

    // 4. Monthly Trend — 10% tolerance, floor of 20
    double monthlyTrendScore = 100.0;
    if (lastTotal.isPositive) {
      final change = projectedMonthTotal.ratioTo(lastTotal) - 1;
      if (change > 0.10) {
        monthlyTrendScore = max(20.0, 100.0 - ((change - 0.10) * 100.0));
      }
    }

    // 5. Budget Coverage
    double budgetCoverageScore = 50.0;
    if (budgets.isNotEmpty) {
      budgetCoverageScore = 75.0;
      final hasOverall = budgets.any((b) => b.categoryId == null);
      final sortedCats = categoryTotalsCurrent.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final topTwo = sortedCats.take(2).map((e) => e.key).toList();
      final budgetedCats = budgets.where((b) => b.categoryId != null).map((b) => b.categoryId).toSet();
      if (hasOverall || (topTwo.isNotEmpty && topTwo.every(budgetedCats.contains))) {
        budgetCoverageScore = 100.0;
      }
    }

    // Streak — max consecutive days with at least 1 expense
    final loggedDays = currentMonthExpenses.map((e) => e.date.day).toSet().toList()..sort();
    int streak = 0, run = 0, prev = -2;
    for (final d in loggedDays) {
      run = (d == prev + 1) ? run + 1 : 1;
      streak = max(streak, run);
      prev = d;
    }

    final totalScore = (((budgetAdherenceScore + loggingConsistencyScore + spendConsistencyScore + monthlyTrendScore + budgetCoverageScore) / 5).round() + (streak >= 5 ? 3 : 0)).clamp(0, 100);

    String grade;
    String summary;
    if (totalScore >= 85) {
      grade = 'A';
      summary = 'Excellent financial health! Keep up the great habits.';
    } else if (totalScore >= 70) {
      grade = 'B';
      summary = 'Good health. A little fine-tuning can get you to an A.';
    } else if (totalScore >= 55) {
      grade = 'C';
      summary = 'Fair. Watch out for overspending in key categories.';
    } else if (totalScore >= 40) {
      grade = 'D';
      summary = 'Needs attention. Re-evaluate your budget this month.';
    } else {
      grade = 'F';
      summary = 'Critical. Significant overspending detected.';
    }

    return HealthBreakdown(
      budgetAdherence: budgetAdherenceScore.clamp(0, 100),
      loggingConsistency: loggingConsistencyScore.clamp(0, 100),
      spendConsistency: spendConsistencyScore.clamp(0, 100),
      monthlyTrend: monthlyTrendScore.clamp(0, 100),
      budgetCoverage: budgetCoverageScore.clamp(0, 100),
      streak: streak,
      grade: grade,
      summary: summary,
    );
  }
}
