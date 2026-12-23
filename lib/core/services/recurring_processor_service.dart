import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/analytics/providers/budget_provider.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/expenses/providers/expense_provider.dart';
import '../../features/settings/providers/recurring_expense_provider.dart';
import '../../features/subscriptions/providers/subscription_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../errors/app_error.dart';
import '../repositories/repository_interfaces.dart';
import '../supabase/supabase_provider.dart';
import 'notification_service.dart';

class RecurringProcessorService {
  final SupabaseClient _client;
  final IExpenseRepository _expenseRepo;
  final ISubscriptionRepository _subRepo;
  final IRecurringExpenseRepository _recurringRepo;
  final Ref _ref;

  RecurringProcessorService({
    required SupabaseClient client,
    required IExpenseRepository expenseRepo,
    required ISubscriptionRepository subRepo,
    required IRecurringExpenseRepository recurringRepo,
    required Ref ref,
  })  : _client = client,
        _expenseRepo = expenseRepo,
        _subRepo = subRepo,
        _recurringRepo = recurringRepo,
        _ref = ref;

  Future<void> processAll() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    try {
      final subs = await _subRepo.fetchAll(user.id);
      final recurrings = await _recurringRepo.fetchAll(user.id);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      bool anyInserted = false;

      // Process Subscriptions
      for (var sub in subs) {
        if (!sub.isActive) continue;

        var nextDate = sub.nextRenewalDate;
        nextDate = DateTime(nextDate.year, nextDate.month, nextDate.day);

        bool updated = false;

        while (nextDate.compareTo(today) <= 0) {
          // Generate expense
          final expense = Expense(
            id: '', // Will be ignored on insert
            userId: user.id,
            categoryId: sub.categoryId,
            amount: sub.amount,
            date: nextDate,
            note: 'Subscription: ${sub.name}',
            createdAt: DateTime.now(),
            tags: [],
          );

          await _expenseRepo.insert(expense);

          // Advance nextDate
          nextDate = _advanceDate(nextDate, sub.billingCycle);
          updated = true;
          anyInserted = true;
        }

        if (updated) {
          final updatedSub = sub.copyWith(nextRenewalDate: nextDate);
          await _subRepo.update(updatedSub);
        }
      }

      // Process Recurring Expenses
      for (var rec in recurrings) {
        if (!rec.isActive) continue;

        var nextDate = rec.nextDate;
        nextDate = DateTime(nextDate.year, nextDate.month, nextDate.day);

        bool updated = false;

        while (nextDate.compareTo(today) <= 0) {
          // Generate expense
          final expense = Expense(
            id: '',
            userId: user.id,
            categoryId: rec.categoryId ?? 'other',
            amount: rec.amount,
            date: nextDate,
            note: 'Recurring: ${rec.name}',
            createdAt: DateTime.now(),
            tags: [],
          );

          await _expenseRepo.insert(expense);

          // Trigger budget checks for this background insertion
          NotificationService().checkBudgets(
            ref: _ref,
            amount: rec.amount,
            categoryId: rec.categoryId ?? 'other',
            date: nextDate,
            existingAmount: null,
          );

          if (nextDate == today) {
            unawaited(NotificationService().showAutoLogged(name: rec.name, amount: rec.amount));
          }

          // Advance nextDate
          nextDate = _advanceDate(nextDate, rec.frequency);
          updated = true;
          anyInserted = true;
        }

        if (updated) {
          await _recurringRepo.update(rec.copyWith(nextDate: nextDate));
        }
      }

      if (anyInserted) {
        _ref.read(expenseDataVersionProvider.notifier).state++;
        _ref.invalidate(monthlyExpensesProvider);
        _ref.invalidate(allExpensesProvider);
        _ref.invalidate(homeBudgetsProvider);
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'recurring_processor.process_all');
    }
  }

  DateTime _advanceDate(DateTime current, String cycle) {
    if (cycle.toLowerCase() == 'weekly') {
      return current.add(const Duration(days: 7));
    } else if (cycle.toLowerCase() == 'monthly') {
      int year = current.year;
      int month = current.month + 1;
      if (month > 12) {
        month = 1;
        year += 1;
      }
      int day = current.day;
      final daysInNewMonth = DateTime(year, month + 1, 0).day;
      if (day > daysInNewMonth) {
        day = daysInNewMonth;
      }
      return DateTime(year, month, day);
    } else if (cycle.toLowerCase() == 'yearly') {
      int year = current.year + 1;
      int month = current.month;
      int day = current.day;
      if (month == 2 && day == 29) {
        day = 28;
      }
      return DateTime(year, month, day);
    }
    // Fallback for unknown
    return current.add(const Duration(days: 30));
  }
}

final recurringProcessorProvider = Provider<RecurringProcessorService>((ref) {
  return RecurringProcessorService(
    client: ref.watch(supabaseClientProvider),
    expenseRepo: ref.watch(expenseRepositoryProvider),
    subRepo: ref.watch(subscriptionRepositoryProvider),
    recurringRepo: ref.watch(recurringExpenseRepositoryProvider),
    ref: ref,
  );
});
