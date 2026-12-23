import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/supabase/supabase_paging.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../demo/demo_mode_service.dart';
import '../../demo/demo_repositories.dart';
import '../models/income.dart';

/// Local-first repository for income entries. Works fully offline and keeps
/// ledger repayments strictly outside income.
class IncomeRepository implements IIncomeRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;
  final Future<int> Function()? _onScheduleSync;
  final void Function(String message)? _onQueueError;

  IncomeRepository(
    this._client, [
    this._cache,
    this._onScheduleSync,
    this._onQueueError,
  ]);

  @override
  Future<List<Income>> fetchMonth({
    required String userId,
    required DateTime month,
  }) async {
    final all = await fetchAll(userId: userId);
    return all
        .where(
          (i) => i.date.year == month.year && i.date.month == month.month,
        )
        .toList();
  }

  @override
  Future<List<Income>> fetchAll({required String userId}) async {
    final cached = _cache?.getCachedAllIncomes(userId);
    try {
      final remote = await fetchAllPaged<Income>(
        idOf: (i) => i.id,
        fetchPage: (from, to) async {
          final rows = await _client
              .from('incomes')
              .select()
              .eq('user_id', userId)
              .order('income_date', ascending: false)
              .order('id', ascending: false)
              .range(from, to)
              .timeout(const Duration(seconds: 8));
          return (rows as List)
              .map((r) => Income.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );
      final merged = _mergePending(userId, remote);
      await _cache?.cacheAllIncomes(userId, merged);
      return merged;
    } catch (e, st) {
      reportNonFatal(e, st, 'incomes.fetch_all');
      if (cached != null) return _mergePending(userId, cached);
      return _mergePending(userId, const []);
    }
  }

  @override
  Future<Income> insert(Income income) async {
    final effective =
        income.id.isEmpty ? income.copyWith(id: const Uuid().v4()) : income;
    await _persistAndQueue(
      localWrite: () => _cache?.saveLocalIncome(effective),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: effective.userId,
        action: OfflineAction.insertIncome,
        payload: effective.toMap(),
        createdAt: DateTime.now(),
      ),
    );
    return effective;
  }

  @override
  Future<Income> update(Income income) async {
    final baseUpdatedAt = income.updatedAt ??
        _cache
            ?.getCachedAllIncomes(income.userId)
            ?.where((i) => i.id == income.id)
            .firstOrNull
            ?.updatedAt;
    final payload = Map<String, dynamic>.from(income.toMap());
    if (baseUpdatedAt != null) {
      payload['base_updated_at'] = baseUpdatedAt;
    }
    await _persistAndQueue(
      localWrite: () => _cache?.saveLocalIncome(income),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: income.userId,
        action: OfflineAction.updateIncome,
        payload: payload,
        createdAt: DateTime.now(),
      ),
    );
    return income;
  }

  @override
  Future<void> delete(String id, {String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid == null) {
      await _client.from('incomes').delete().eq('id', id);
      return;
    }
    await _persistAndQueue(
      localWrite: () => _cache?.removeLocalIncome(id, uid),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: uid,
        action: OfflineAction.deleteIncome,
        payload: {'id': id},
        createdAt: DateTime.now(),
      ),
    );
  }

  List<Income> _mergePending(String userId, List<Income> base) {
    final cache = _cache;
    if (cache == null) return base;
    final mutations = cache.getPendingMutations(userId);
    if (mutations.isEmpty) return base;

    final list = List<Income>.from(base);
    for (final m in mutations) {
      if (m.action == OfflineAction.insertIncome ||
          m.action == OfflineAction.updateIncome) {
        final item = Income.fromMap(m.payload);
        final idx = list.indexWhere((i) => i.id == item.id);
        if (idx >= 0) {
          list[idx] = item;
        } else {
          list.insert(0, item);
        }
      } else if (m.action == OfflineAction.deleteIncome) {
        final id = m.payload['id'] as String?;
        list.removeWhere((i) => i.id == id);
      }
    }
    list.sort((a, b) {
      final dCmp = b.date.compareTo(a.date);
      return dCmp != 0 ? dCmp : b.id.compareTo(a.id);
    });
    return list;
  }

  Future<void> _persistAndQueue({
    required Future<void>? Function() localWrite,
    required OfflineMutation mutation,
  }) async {
    final cache = _cache;
    if (cache == null) {
      throw const OfflineQueueException(
        'Offline storage is unavailable. Your change was not saved.',
      );
    }
    try {
      await localWrite();
      await cache.enqueueMutation(mutation);
    } on OfflineQueueException catch (e) {
      _onQueueError?.call(e.message);
      rethrow;
    }
    unawaited(_onScheduleSync?.call());
  }
}

final incomeRepositoryProvider = Provider<IIncomeRepository>((ref) {
  final demoDb = ref.watch(demoLocalDbProvider);
  if (demoDb != null) return DemoIncomeRepository(demoDb);
  final client = ref.watch(supabaseClientProvider);
  final cache = ref.watch(offlineCacheServiceProvider);
  return IncomeRepository(
    client,
    cache,
    () => ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations(),
    (msg) => ref.read(offlineSyncServiceProvider.notifier).reportError(msg),
  );
});
