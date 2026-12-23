import 'package:intl/intl.dart';
import '../../../core/utils/money.dart';
import '../../analytics/models/budget.dart';
import '../../expenses/models/expense.dart';

class CategoryMover {
  final String categoryId;
  final Money delta;
  final Money previousSpend;
  final Money currentSpend;

  const CategoryMover({
    required this.categoryId,
    required this.delta,
    required this.previousSpend,
    required this.currentSpend,
  });

  double? get percentChange => previousSpend.isPositive
      ? ((currentSpend - previousSpend).ratioTo(previousSpend)) * 100
      : null;
}

class MonthlyRecap {
  final DateTime month;
  final Money totalSpent;
  final Money previousMonthTotal;
  final int transactionCount;
  final int activeLoggingDays;
  final int daysInMonth;
  final int? noSpendDays; // null if logging coverage < 5 days
  final Money avgDailySpend;
  final Money? overallBudget;
  final String? topCategoryId;
  final Money topCategorySpend;
  final CategoryMover? biggestIncrease;
  final CategoryMover? biggestDrop;

  const MonthlyRecap({
    required this.month,
    required this.totalSpent,
    required this.previousMonthTotal,
    required this.transactionCount,
    required this.activeLoggingDays,
    required this.daysInMonth,
    required this.noSpendDays,
    required this.avgDailySpend,
    required this.overallBudget,
    required this.topCategoryId,
    required this.topCategorySpend,
    required this.biggestIncrease,
    required this.biggestDrop,
  });

  String get monthLabel => DateFormat('MMMM yyyy').format(month);
  String get shortMonthLabel => DateFormat('MMM').format(month);

  double? get momPercentChange => previousMonthTotal.isPositive
      ? (totalSpent - previousMonthTotal).ratioTo(previousMonthTotal) * 100
      : null;

  Money? get budgetDelta =>
      overallBudget != null && overallBudget!.isPositive
          ? overallBudget! - totalSpent
          : null;
}

/// Computes a monthly wrap-up digest for [targetMonth] from [allExpenses] and [budgets].
/// Returns `null` if there are zero transactions in [targetMonth].
MonthlyRecap? computeMonthlyRecap({
  required DateTime targetMonth,
  required List<Expense> allExpenses,
  List<Budget> targetBudgets = const [],
}) {
  final monthStart = DateTime(targetMonth.year, targetMonth.month, 1);
  final prevMonth = DateTime(targetMonth.year, targetMonth.month - 1, 1);
  final daysInMonth = DateTime(targetMonth.year, targetMonth.month + 1, 0).day;

  final monthExpenses = allExpenses
      .where((e) =>
          e.date.year == monthStart.year && e.date.month == monthStart.month)
      .toList();

  if (monthExpenses.isEmpty) return null;

  final prevExpenses = allExpenses
      .where((e) =>
          e.date.year == prevMonth.year && e.date.month == prevMonth.month)
      .toList();

  final totalSpent = Money.sum(monthExpenses.map((e) => e.amount));
  final prevTotal = Money.sum(prevExpenses.map((e) => e.amount));

  final loggedDays = <int>{};
  final Map<String, Money> currByCat = {};
  for (final e in monthExpenses) {
    loggedDays.add(e.date.day);
    currByCat[e.categoryId] = (currByCat[e.categoryId] ?? Money.zero) + e.amount;
  }

  final Map<String, Money> prevByCat = {};
  for (final e in prevExpenses) {
    prevByCat[e.categoryId] = (prevByCat[e.categoryId] ?? Money.zero) + e.amount;
  }

  String? topCategoryId;
  Money topCategorySpend = Money.zero;
  currByCat.forEach((id, amt) {
    if (amt > topCategorySpend) {
      topCategorySpend = amt;
      topCategoryId = id;
    }
  });

  CategoryMover? biggestIncrease;
  CategoryMover? biggestDrop;
  if (prevExpenses.isNotEmpty) {
    final allCats = {...currByCat.keys, ...prevByCat.keys};
    for (final catId in allCats) {
      final c = currByCat[catId] ?? Money.zero;
      final p = prevByCat[catId] ?? Money.zero;
      final delta = c - p;
      if (delta.isPositive &&
          (biggestIncrease == null || delta > biggestIncrease.delta)) {
        biggestIncrease = CategoryMover(
          categoryId: catId,
          delta: delta,
          previousSpend: p,
          currentSpend: c,
        );
      } else if (delta.isNegative &&
          (biggestDrop == null || delta < biggestDrop.delta)) {
        biggestDrop = CategoryMover(
          categoryId: catId,
          delta: delta,
          previousSpend: p,
          currentSpend: c,
        );
      }
    }
  }

  final overallBudget = Money.sum(
    targetBudgets
        .where((b) =>
            b.categoryId == null &&
            b.year == monthStart.year &&
            b.month == monthStart.month)
        .map((b) => b.amount),
  );

  // Only surface no-spend day count when the user actively tracked >= 5 days
  final int? noSpendDays = loggedDays.length >= 5
      ? (daysInMonth - loggedDays.length).clamp(0, daysInMonth)
      : null;

  return MonthlyRecap(
    month: monthStart,
    totalSpent: totalSpent,
    previousMonthTotal: prevTotal,
    transactionCount: monthExpenses.length,
    activeLoggingDays: loggedDays.length,
    daysInMonth: daysInMonth,
    noSpendDays: noSpendDays,
    avgDailySpend: daysInMonth > 0 ? totalSpent.divideByInt(daysInMonth) : Money.zero,
    overallBudget: overallBudget.isPositive ? overallBudget : null,
    topCategoryId: topCategoryId,
    topCategorySpend: topCategorySpend,
    biggestIncrease: biggestIncrease,
    biggestDrop: biggestDrop,
  );
}
