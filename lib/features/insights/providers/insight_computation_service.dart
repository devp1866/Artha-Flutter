import 'dart:math';


import '../../analytics/models/budget.dart';
import '../../analytics/providers/budget_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../models/insight_data.dart';
import 'insight_repository.dart';

class InsightComputationService {
  final InsightRepository _insightRepo;
  final ExpenseRepository _expenseRepo;
  final BudgetRepository _budgetRepo;

  InsightComputationService(this._insightRepo, this._expenseRepo, this._budgetRepo);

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

    // 2. Fetch required data
    // For insights we need: current month expenses, previous month expenses, trailing 3 months for average, budgets.
    // It's easier to fetch all expenses for the user and filter in memory, assuming reasonable volume, 
    // or fetch specific ranges. We'll fetch all and filter to be safe and simple for patterns over time.
    final allExpenses = await _expenseRepo.fetchAll(userId: userId);
    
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
    
    double projectedMonthTotal = 0;
    if (isCurrentMonth) {
      final elapsedDays = max(1, now.day);
      final dailyRateSoFar = currentTotal / elapsedDays;
      projectedMonthTotal = dailyRateSoFar * daysInMonth;
    } else {
      projectedMonthTotal = currentTotal;
    }

    double totalTrailing3Month = _sum(trailing3MonthsExpenses);
    // Number of days in the 3 previous months
    final daysInT3M = _daysInMonth(t3m1.year, t3m1.month) +
        _daysInMonth(t3m2.year, t3m2.month) +
        _daysInMonth(t3m3.year, t3m3.month);
    
    final trailing3MonthDailyRate = daysInT3M > 0 ? totalTrailing3Month / daysInT3M : 0.0;
    final onTrack = isCurrentMonth 
        ? projectedMonthTotal <= (trailing3MonthDailyRate * daysInMonth * 1.1) // within 10% tolerance
        : currentTotal <= (trailing3MonthDailyRate * daysInMonth * 1.1);

    final forecast = Forecast(
      projectedMonthTotal: projectedMonthTotal,
      trailing3MonthAverageDailyRate: trailing3MonthDailyRate,
      onTrack: onTrack,
    );

    // --- Spending Patterns ---
    final patterns = _calculateSpendingPatterns(currentMonthExpenses);

    // --- Month Comparison ---
    final pctChange = lastTotal > 0 ? ((currentTotal - lastTotal) / lastTotal) * 100 : 0.0;
    
    final categoryTotalsCurrent = _groupByCategory(currentMonthExpenses);
    final categoryTotalsLast = _groupByCategory(lastMonthExpenses);
    final allCategoryIds = {...categoryTotalsCurrent.keys, ...categoryTotalsLast.keys};
    
    final categoryBreakdowns = allCategoryIds.map((cId) {
      return CategoryComparison(
        categoryId: cId,
        currentSpend: categoryTotalsCurrent[cId] ?? 0,
        previousSpend: categoryTotalsLast[cId] ?? 0,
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
    final totalScore = ((healthBreakdown.budgetAdherence + 
                        healthBreakdown.loggingConsistency + 
                        healthBreakdown.spendConsistency + 
                        healthBreakdown.monthlyTrend) / 4).round();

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

  double _sum(List<Expense> expenses) {
    return expenses.fold(0.0, (s, e) => s + e.amount);
  }

  Map<String, double> _groupByCategory(List<Expense> expenses) {
    final map = <String, double>{};
    for (var e in expenses) {
      map[e.categoryId] = (map[e.categoryId] ?? 0) + e.amount;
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
        averageExpenseAmount: 0,
        totalTransactionCount: 0,
      );
    }

    // day of week totals and counts
    final dowTotals = List.filled(8, 0.0); // 1..7 (Monday..Sunday)
    final dowCounts = List.filled(8, 0);

    final catCounts = <String, int>{};

    for (var e in expenses) {
      final dow = e.date.weekday;
      dowTotals[dow] += e.amount;
      dowCounts[dow] += 1;
      
      catCounts[e.categoryId] = (catCounts[e.categoryId] ?? 0) + 1;
    }

    int highestDow = 1;
    double maxAvg = -1;
    final perDayAvgs = <String, double>{};
    final dowNames = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    for (int i = 1; i <= 7; i++) {
      final avg = dowCounts[i] > 0 ? dowTotals[i] / dowCounts[i] : 0.0;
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
      averageExpenseAmount: totalAmount / expenses.length,
      totalTransactionCount: expenses.length,
    );
  }

  HealthBreakdown _calculateHealthBreakdown({
    required List<Expense> currentMonthExpenses,
    required List<Budget> budgets,
    required Map<String, double> categoryTotalsCurrent,
    required DateTime targetMonth,
    required double currentTotal,
    required double lastTotal,
    required double projectedMonthTotal,
  }) {
    // If there's absolutely no data, return a zero score instead of a misleading 75
    if (currentMonthExpenses.isEmpty && lastTotal == 0) {
      return const HealthBreakdown(
        budgetAdherence: 0.0,
        loggingConsistency: 0.0,
        spendConsistency: 0.0,
        monthlyTrend: 0.0,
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
          final spend = categoryTotalsCurrent[b.categoryId] ?? 0;
          if (spend > b.amount) {
            overBudgetCategories++;
          }
        } else {
          // Overall budget
          if (currentTotal > b.amount) {
            overBudgetCategories++; // We count overall budget as a category for adherence
          }
        }
      }
      budgetAdherenceScore = 100.0 - ((overBudgetCategories / budgets.length) * 100.0);
    }

    // 2. Logging Consistency
    final now = DateTime.now();
    final endRef = (targetMonth.year == now.year && targetMonth.month == now.month)
        ? now
        : DateTime(targetMonth.year, targetMonth.month + 1, 0); // last day of month

    // Look back 30 days from endRef, regardless of month boundary, for consistency.
    // Wait, the requirement says "computed live from expense dates". 
    // We only passed currentMonthExpenses. To look back 30 days we might need previous month's expenses.
    // However, if we just check active days WITHIN the month up to 30 days, that might be simpler.
    // Let's use currentMonthExpenses only.
    final activeDays = currentMonthExpenses.map((e) => e.date.day).toSet().length;
    final daysToConsider = min(30, endRef.day);
    double loggingConsistencyScore = daysToConsider > 0 ? (activeDays / daysToConsider) * 100.0 : 100.0;

    // 3. Spend Consistency
    // this month's projected total vs last month's actual - closer scores higher.
    double spendConsistencyScore = 100.0;
    if (lastTotal > 0) {
      final diff = (projectedMonthTotal - lastTotal).abs();
      spendConsistencyScore = max(0.0, 100.0 - (diff / lastTotal) * 100.0);
    }

    // 4. Monthly Trend
    // rewards flat/declining spend vs last month.
    double monthlyTrendScore = 100.0;
    if (lastTotal > 0) {
      final change = (projectedMonthTotal / lastTotal) - 1; 
      // if change <= 0 (declined or flat), perfect score
      // if change > 0, reduce score. e.g. 10% increase -> 90 score.
      if (change > 0) {
        monthlyTrendScore = max(0.0, 100.0 - (change * 100.0));
      }
    }

    final totalScore = ((budgetAdherenceScore + loggingConsistencyScore + spendConsistencyScore + monthlyTrendScore) / 4).round();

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
      grade: grade,
      summary: summary,
    );
  }
}
