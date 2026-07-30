import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/recurring_expense.dart';

class RecurringExpenseRepository {
  final SupabaseClient _client;
  RecurringExpenseRepository(this._client);

  Future<List<RecurringExpense>> fetchAll(String userId) async {
    final rows = await _client
        .from('recurring_expenses')
        .select()
        .eq('user_id', userId)
        .order('next_date', ascending: true);

    return (rows as List).map((r) => RecurringExpense.fromMap(r)).toList();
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
