import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/supabase/supabase_paging.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/recurring_expense.dart';

class RecurringExpenseRepository implements IRecurringExpenseRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;

  RecurringExpenseRepository(this._client, [this._cache]);

  @override
  Future<List<RecurringExpense>> fetchAll(String userId) async {
    try {
      final items = await fetchAllPaged<RecurringExpense>(
        idOf: (r) => r.id,
        fetchPage: (from, to) async {
          final rows = await _client
              .from('recurring_expenses')
              .select()
              .eq('user_id', userId)
              .order('next_date', ascending: true)
              .order('id', ascending: true)
              .range(from, to)
              .timeout(const Duration(seconds: 5));
          return (rows as List)
              .map((r) =>
                  RecurringExpense.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );
      await _cache?.cacheRecurringExpenses(userId, items);
      return items;
    } catch (_) {
      return _cache?.getCachedRecurringExpenses(userId) ?? [];
    }
  }

  @override
  Future<RecurringExpense> insert(RecurringExpense expense) async {
    final row = await _client
        .from('recurring_expenses')
        .insert(expense.toInsertMap())
        .select()
        .single();
    final created =
        RecurringExpense.fromMap(Map<String, dynamic>.from(row));
    await _cache?.saveLocalRecurringExpense(created);
    return created;
  }

  @override
  Future<RecurringExpense> update(RecurringExpense expense) async {
    final row = await _client
        .from('recurring_expenses')
        .update(expense.toInsertMap())
        .eq('id', expense.id)
        .select()
        .single();
    final updated =
        RecurringExpense.fromMap(Map<String, dynamic>.from(row));
    await _cache?.saveLocalRecurringExpense(updated);
    return updated;
  }

  @override
  Future<RecurringExpense> toggleActive(RecurringExpense expense) async {
    return update(expense.copyWith(isActive: !expense.isActive));
  }

  @override
  Future<void> delete(String id, {String? userId}) async {
    await _client.from('recurring_expenses').delete().eq('id', id);
    if (userId != null) {
      await _cache?.removeLocalRecurringExpense(id, userId);
    }
  }
}

final recurringExpenseRepositoryProvider =
    Provider<IRecurringExpenseRepository>((ref) {
  return RecurringExpenseRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(offlineCacheServiceProvider),
  );
});

final recurringExpensesProvider =
    FutureProvider.autoDispose<List<RecurringExpense>>((ref) async {
  final repo = ref.watch(recurringExpenseRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  return repo.fetchAll(userId);
});
