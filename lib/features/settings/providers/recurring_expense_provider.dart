import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/recurring_expense.dart';

class RecurringExpenseRepository {
  final SupabaseClient _client;
  RecurringExpenseRepository(this._client);

  Future<List<RecurringExpense>> fetchAll(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = 'cached_recurring_expenses_$userId';

    try {
      final rows = await _client
          .from('recurring_expenses')
          .select()
          .eq('user_id', userId)
          .order('next_date', ascending: true)
          .timeout(const Duration(seconds: 5));

      final items = (rows as List).map((r) => RecurringExpense.fromMap(r)).toList();
      await prefs.setString(cacheKey, jsonEncode(rows));
      return items;
    } catch (_) {
      final raw = prefs.getString(cacheKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as List;
        return decoded.map((r) => RecurringExpense.fromMap(r)).toList();
      }
      return [];
    }
  }

  Future<void> insert(RecurringExpense expense) async {
    await _client.from('recurring_expenses').insert(expense.toInsertMap());
  }
  
  Future<void> delete(String id) async {
    await _client.from('recurring_expenses').delete().eq('id', id);
  }
}

final recurringExpenseRepositoryProvider = Provider<RecurringExpenseRepository>((ref) {
  return RecurringExpenseRepository(ref.watch(supabaseClientProvider));
});

final recurringExpensesProvider = FutureProvider.autoDispose<List<RecurringExpense>>((ref) async {
  final repo = ref.watch(recurringExpenseRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  return repo.fetchAll(userId);
});
