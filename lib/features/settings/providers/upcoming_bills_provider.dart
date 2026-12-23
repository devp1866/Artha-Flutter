import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../subscriptions/providers/subscription_provider.dart';
import '../models/upcoming_bill.dart';
import 'recurring_expense_provider.dart';

final upcomingBillsProvider =
    StateNotifierProvider<UpcomingBillsNotifier, AsyncValue<List<UpcomingBill>>>((ref) {
  return UpcomingBillsNotifier(ref);
});

class UpcomingBillsNotifier extends StateNotifier<AsyncValue<List<UpcomingBill>>> {
  final Ref _ref;
  final Set<String> _snoozedIds = {};

  UpcomingBillsNotifier(this._ref) : super(const AsyncLoading()) {
    _init();
    _ref.listen(subscriptionsProvider, (_, __) => _compute());
    _ref.listen(recurringExpensesProvider, (_, __) => _compute());
  }

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final todayStr = DateTime.now().toIso8601String().split('T').first;
      final snoozed = prefs.getStringList('snoozed_bills_$todayStr') ?? [];
      _snoozedIds.addAll(snoozed);
    } catch (e, st) {
      reportNonFatal(e, st, 'upcoming_bills.load_snoozed');
    }
    _compute();
  }

  void _compute() {
    final subsAsync = _ref.read(subscriptionsProvider);
    final recurringsAsync = _ref.read(recurringExpensesProvider);

    final subs = subsAsync.valueOrNull ?? [];
    final recurrings = recurringsAsync.valueOrNull ?? [];

    final List<UpcomingBill> list = [];

    // Subscriptions due in <= 2 days
    for (final s in subs) {
      if (!s.isActive) continue;
      if (_snoozedIds.contains(s.id)) continue;

      final bill = UpcomingBill(
        id: s.id,
        name: s.name,
        amount: s.amount,
        categoryId: s.categoryId,
        dueDate: s.nextRenewalDate,
        isSubscription: true,
        frequency: s.billingCycle,
      );

      if (bill.daysUntilDue <= 2) {
        list.add(bill);
      }
    }

    // Recurring expenses due in <= 2 days
    for (final r in recurrings) {
      if (_snoozedIds.contains(r.id)) continue;

      final bill = UpcomingBill(
        id: r.id,
        name: r.name,
        amount: r.amount,
        categoryId: r.categoryId,
        dueDate: r.nextDate,
        isSubscription: false,
        frequency: r.frequency,
      );

      if (bill.daysUntilDue <= 2) {
        list.add(bill);
      }
    }

    list.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    state = AsyncData(list);
  }

  Future<void> snoozeBill(String billId) async {
    _snoozedIds.add(billId);
    try {
      final prefs = await SharedPreferences.getInstance();
      final todayStr = DateTime.now().toIso8601String().split('T').first;
      await prefs.setStringList('snoozed_bills_$todayStr', _snoozedIds.toList());
    } catch (e, st) {
      reportNonFatal(e, st, 'upcoming_bills.save_snoozed');
    }
    _compute();
  }

  Future<void> logBill(UpcomingBill bill) async {
    final client = _ref.read(supabaseClientProvider);
    final userId = client.auth.currentUser?.id;
    if (userId == null) return;

    // 1. Create and save the expense
    final expense = Expense(
      id: const Uuid().v4(),
      userId: userId,
      categoryId: bill.categoryId ?? 'bills',
      amount: bill.amount,
      date: DateTime.now(),
      note: bill.isSubscription ? 'Subscription: ${bill.name}' : 'Recurring: ${bill.name}',
      tags: [],
      createdAt: DateTime.now(),
    );

    await _ref.read(expenseRepositoryProvider).insert(expense);

    // 2. Advance the due date
    final nextDate = _calculateNextDate(bill.dueDate, bill.frequency);

    if (bill.isSubscription) {
      final subs = _ref.read(subscriptionsProvider).valueOrNull ?? [];
      final existingSub = subs.where((s) => s.id == bill.id).firstOrNull;
      if (existingSub != null) {
        final updatedSub = existingSub.copyWith(nextRenewalDate: nextDate);
        await _ref.read(subscriptionRepositoryProvider).update(updatedSub);
      }
    } else {
      await client
          .from('recurring_expenses')
          .update({'next_date': nextDate.toIso8601String().split('T').first})
          .eq('id', bill.id);
    }

    // 3. Invalidate to refresh balances and remove from upcoming list
    _ref.invalidate(subscriptionsProvider);
    _ref.invalidate(recurringExpensesProvider);
    _ref.invalidate(monthlyExpensesProvider);
    _ref.invalidate(allExpensesProvider);
  }

  DateTime _calculateNextDate(DateTime current, String frequency) {
    if (frequency.toLowerCase() == 'yearly') {
      return DateTime(current.year + 1, current.month, current.day);
    } else if (frequency.toLowerCase() == 'weekly') {
      return current.add(const Duration(days: 7));
    } else {
      // Monthly default
      var newMonth = current.month + 1;
      var newYear = current.year;
      if (newMonth > 12) {
        newMonth = 1;
        newYear++;
      }
      return DateTime(newYear, newMonth, current.day);
    }
  }
}
