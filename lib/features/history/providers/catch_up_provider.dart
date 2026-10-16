import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';

final catchUpDismissedProvider = StateProvider<bool>((ref) => false);

/// Returns the number of consecutive days since the last logged expense.
/// Returns 0 if latest expense was logged today, yesterday, or if no expenses exist.
final missedDaysCountProvider = Provider<int>((ref) {
  final allExpensesAsync = ref.watch(allExpensesProvider);
  final expenses = allExpensesAsync.valueOrNull ?? [];
  if (expenses.isEmpty) return 0;

  DateTime? latestDate;
  for (final e in expenses) {
    if (latestDate == null || e.date.isAfter(latestDate)) {
      latestDate = e.date;
    }
  }

  if (latestDate == null) return 0;

  final now = DateTime.now();
  final todayMidnight = DateTime(now.year, now.month, now.day);
  final latestMidnight =
      DateTime(latestDate.year, latestDate.month, latestDate.day);

  final diffDays = todayMidnight.difference(latestMidnight).inDays;
  return diffDays >= 2 ? diffDays : 0;
});

/// Returns expenses matching a specific calendar day (ignoring time)
final expensesForDateProvider =
    Provider.family<List<Expense>, DateTime>((ref, targetDate) {
  final allExpensesAsync = ref.watch(allExpensesProvider);
  final expenses = allExpensesAsync.valueOrNull ?? [];

  return expenses.where((e) {
    return e.date.year == targetDate.year &&
        e.date.month == targetDate.month &&
        e.date.day == targetDate.day;
  }).toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
});
