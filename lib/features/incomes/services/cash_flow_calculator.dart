import '../../../core/utils/money.dart';
import '../../expenses/models/expense.dart';
import '../../settings/models/recurring_expense.dart';

/// Monthly cash-flow & safe-to-spend summary backed strictly by integer [Money].
class MonthlyCashFlowSummary {
  final Money income;
  final Money spent;
  final Money balance;
  final double? savingsRatePercent;
  final Money unpaidBillsDue;
  final Money? safeToSpendToday;
  final Money? limitUsed;
  final bool hasBudgetOrIncome;
  final int daysLeftIncludingToday;

  const MonthlyCashFlowSummary({
    required this.income,
    required this.spent,
    required this.balance,
    required this.savingsRatePercent,
    required this.unpaidBillsDue,
    required this.safeToSpendToday,
    required this.limitUsed,
    required this.hasBudgetOrIncome,
    required this.daysLeftIncludingToday,
  });
}

/// Computes:
/// `safeToSpendToday = max(0, limit - spent - unpaidBillsDueThisMonth) / daysLeftIncludingToday`
/// where `limit = overallBudget` if positive, else `monthIncome`.
/// If neither budget nor income is set, returns `safeToSpendToday = null`.
///
/// Bills that already have a matching recorded expense in the same month
/// (same normalized title/note or matching category + exact amount) are excluded
/// from `unpaidBillsDue` so they are never double-counted.
MonthlyCashFlowSummary computeMonthlyCashFlow({
  required Money monthIncome,
  required Money overallBudget,
  required List<Expense> monthExpenses,
  required List<RecurringExpense> recurringBills,
  required DateTime month,
  required DateTime today,
}) {
  final spent = Money.sum(monthExpenses.map((e) => e.amount));
  final balance = monthIncome - spent;
  final savingsRatePercent = monthIncome.isPositive
      ? (balance.minorUnits / monthIncome.minorUnits) * 100.0
      : null;

  final unpaidBillsDue = computeUnpaidBillsDueThisMonth(
    recurringBills: recurringBills,
    monthExpenses: monthExpenses,
    month: month,
  );

  final lastDay = DateTime(month.year, month.month + 1, 0).day;
  final isCurrentMonth = month.year == today.year && month.month == today.month;
  final daysLeft = isCurrentMonth
      ? (lastDay - today.day + 1).clamp(1, 31)
      : (month.isBefore(DateTime(today.year, today.month)) ? 1 : lastDay);

  final hasBudget = overallBudget.isPositive;
  final hasIncome = monthIncome.isPositive;
  if (!hasBudget && !hasIncome) {
    return MonthlyCashFlowSummary(
      income: monthIncome,
      spent: spent,
      balance: balance,
      savingsRatePercent: null,
      unpaidBillsDue: unpaidBillsDue,
      safeToSpendToday: null,
      limitUsed: null,
      hasBudgetOrIncome: false,
      daysLeftIncludingToday: daysLeft,
    );
  }

  final limit = hasBudget ? overallBudget : monthIncome;
  final rawRemaining = limit - spent - unpaidBillsDue;
  final safePool = rawRemaining.isPositive ? rawRemaining : Money.zero;
  final safeToday = safePool.divideByInt(daysLeft);

  return MonthlyCashFlowSummary(
    income: monthIncome,
    spent: spent,
    balance: balance,
    savingsRatePercent: savingsRatePercent,
    unpaidBillsDue: unpaidBillsDue,
    safeToSpendToday: safeToday,
    limitUsed: limit,
    hasBudgetOrIncome: true,
    daysLeftIncludingToday: daysLeft,
  );
}

/// Sums active recurring bills whose `nextDate` falls in [month] and that do
/// not already appear in [monthExpenses].
Money computeUnpaidBillsDueThisMonth({
  required List<RecurringExpense> recurringBills,
  required List<Expense> monthExpenses,
  required DateTime month,
}) {
  Money total = Money.zero;
  for (final bill in recurringBills) {
    if (!bill.isActive) continue;
    if (bill.nextDate.year != month.year ||
        bill.nextDate.month != month.month) {
      continue;
    }
    if (_isBillAlreadyRecorded(bill, monthExpenses)) continue;
    total += bill.amount;
  }
  return total;
}

bool _isBillAlreadyRecorded(RecurringExpense bill, List<Expense> expenses) {
  final billName = bill.name.trim().toLowerCase();
  for (final e in expenses) {
    if (e.amount != bill.amount) continue;
    final note = (e.note ?? '').trim().toLowerCase();
    if (billName.isNotEmpty && note.contains(billName)) {
      return true;
    }
    if (bill.categoryId != null && e.categoryId == bill.categoryId) {
      return true;
    }
  }
  return false;
}
