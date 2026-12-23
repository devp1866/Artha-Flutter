import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase/supabase_provider.dart';
import '../utils/money.dart';
import '../../features/expenses/models/expense.dart';
import 'offline_cache_service.dart';
import 'sync_helpers.dart';

class SyncState {
  final bool isSyncing;
  final int pendingCount;
  final int failedCount;
  final DateTime? lastSyncedAt;
  final String? lastError;

  const SyncState({
    this.isSyncing = false,
    this.pendingCount = 0,
    this.failedCount = 0,
    this.lastSyncedAt,
    this.lastError,
  });

  SyncState copyWith({
    bool? isSyncing,
    int? pendingCount,
    int? failedCount,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return SyncState(
      isSyncing: isSyncing ?? this.isSyncing,
      pendingCount: pendingCount ?? this.pendingCount,
      failedCount: failedCount ?? this.failedCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Abstract sync transport so conflict, retry, and session-refresh behavior can
/// be thoroughly unit-tested without hitting live Supabase.
abstract class SyncRemoteAdapter {
  String? get currentUserId;
  Future<void> refreshSession();
  Future<void> executeMutation(OfflineMutation mutation);
}

final offlineSyncServiceProvider =
    StateNotifierProvider<OfflineSyncService, SyncState>((ref) {
  final cacheService = ref.watch(offlineCacheServiceProvider);
  final client = ref.watch(supabaseClientProvider);
  return OfflineSyncService(
    cacheService,
    SupabaseSyncRemoteAdapter(client, cacheService),
  );
});

class OfflineSyncService extends StateNotifier<SyncState> {
  final OfflineCacheService _cacheService;
  final SyncRemoteAdapter _remote;

  Future<int>? _inFlightSync;
  bool _rerunRequested = false;

  OfflineSyncService(this._cacheService, this._remote)
      : super(const SyncState()) {
    _refreshCount();
  }

  void _refreshCount({String? lastError, bool clearError = false}) {
    final userId = _remote.currentUserId;
    if (userId == null) {
      state = state.copyWith(
        pendingCount: 0,
        failedCount: 0,
        lastError: lastError,
        clearError: clearError,
      );
      return;
    }
    state = state.copyWith(
      pendingCount: _cacheService.getPendingCount(userId),
      failedCount: _cacheService.getFailedCount(userId),
      lastSyncedAt: _cacheService.getLastSyncedAt(userId),
      lastError: lastError,
      clearError: clearError,
    );
  }

  /// Records a visible error message (e.g. when a local queue write fails).
  void reportError(String message) {
    _refreshCount(lastError: message);
  }

  List<FailedMutation> getFailedMutations() {
    final userId = _remote.currentUserId;
    if (userId == null) return const [];
    return _cacheService.getFailedMutations(userId);
  }

  Future<int> retryFailedMutation(String mutationId) async {
    final userId = _remote.currentUserId;
    if (userId == null) return 0;
    final failed = _cacheService.getFailedMutations(userId);
    final match = failed.where((f) => f.mutation.id == mutationId).firstOrNull;
    if (match == null) return 0;
    await _cacheService.removeFailedMutation(mutationId);
    await _cacheService.enqueueMutation(match.mutation);
    _refreshCount(clearError: true);
    return syncPendingMutations();
  }

  Future<int> retryAllFailedMutations() async {
    final userId = _remote.currentUserId;
    if (userId == null) return 0;
    final failed = _cacheService.getFailedMutations(userId);
    for (final f in failed) {
      await _cacheService.removeFailedMutation(f.mutation.id);
      await _cacheService.enqueueMutation(f.mutation);
    }
    _refreshCount(clearError: true);
    return syncPendingMutations();
  }

  Future<void> discardFailedMutation(String mutationId) async {
    await _cacheService.removeFailedMutation(mutationId);
    _refreshCount();
  }

  /// Runs pending mutations strictly one sync at a time.
  /// Concurrent callers await the same in-flight future, and any mutations
  /// queued while syncing trigger an immediate follow-up drain pass.
  Future<int> syncPendingMutations() {
    final existing = _inFlightSync;
    if (existing != null) {
      _rerunRequested = true;
      return existing;
    }

    final future = _runSyncLoop();
    _inFlightSync = future;
    future.whenComplete(() {
      _inFlightSync = null;
    });
    return future;
  }

  Future<int> _runSyncLoop() async {
    var totalSynced = 0;
    String? errorToShow;
    var clearError = false;

    try {
      do {
        _rerunRequested = false;
        final userId = _remote.currentUserId;
        if (userId == null) break;

        final mutations = _cacheService.getPendingMutations(userId);
        if (mutations.isEmpty) {
          await _cacheService.setLastSyncedAt(userId, DateTime.now());
          clearError = true;
          break;
        }

        state = state.copyWith(
          isSyncing: true,
          pendingCount: mutations.length,
          clearError: true,
        );

        var pausedForNetwork = false;
        var pausedForAuth = false;

        for (final mutation in mutations) {
          try {
            await _executeWithSessionRefresh(mutation);
            await _cacheService.removeMutation(mutation.id);
            totalSynced++;
          } catch (e) {
            if (isNetworkError(e)) {
              pausedForNetwork = true;
              break;
            }
            if (isAuthExpiredError(e)) {
              // Refresh already failed or session is no longer valid — keep item
              // safely in the pending queue instead of moving to Failed.
              pausedForAuth = true;
              errorToShow =
                  'Your session expired. Please sign in again to finish syncing.';
              break;
            }
            final conflict = classifySyncConflict(e);
            final message = conflict != null
                ? conflictUserMessage(conflict)
                : e.toString();
            await _cacheService.recordFailedMutation(mutation, message);
            await _cacheService.removeMutation(mutation.id);
            if (conflict != null) {
              errorToShow = message;
            }
          }
        }

        if (pausedForNetwork || pausedForAuth) {
          _rerunRequested = false;
          break;
        }

        await _cacheService.setLastSyncedAt(userId, DateTime.now());
        if (errorToShow == null) {
          clearError = true;
        }
      } while (_rerunRequested);
    } on OfflineQueueException catch (e) {
      errorToShow = e.message;
    } finally {
      state = state.copyWith(isSyncing: false);
      _refreshCount(lastError: errorToShow, clearError: clearError);
    }

    return totalSynced;
  }

  Future<void> _executeWithSessionRefresh(OfflineMutation mutation) async {
    try {
      await _remote.executeMutation(mutation);
    } catch (e) {
      if (!isAuthExpiredError(e)) rethrow;
      await _remote.refreshSession();
      await _remote.executeMutation(mutation);
    }
  }
}

/// Production Supabase implementation of [SyncRemoteAdapter].
class SupabaseSyncRemoteAdapter implements SyncRemoteAdapter {
  final SupabaseClient _client;
  final OfflineCacheService? _cacheService;

  SupabaseSyncRemoteAdapter(this._client, [this._cacheService]);

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Future<void> refreshSession() async {
    await _client.auth.refreshSession();
  }

  @override
  Future<void> executeMutation(OfflineMutation mutation) async {
    final p = mutation.payload;
    switch (mutation.action) {
      case OfflineAction.insertExpense:
        await _syncSaveExpense(p, mutationId: mutation.id, isUpdate: false);
        break;
      case OfflineAction.updateExpense:
        await _syncSaveExpense(p, mutationId: mutation.id, isUpdate: true);
        break;
      case OfflineAction.deleteExpense:
        await _client.from('expenses').delete().eq('id', p['id'] as String);
        break;
      case OfflineAction.insertLedgerEntry:
        await _client.from('ledger_entries').upsert({
          'id': p['id'],
          'user_id': p['user_id'],
          'person_id': p['person_id'],
          'amount': Money.fromMap(p).toDecimalString(),
          'direction': p['direction'],
          'note': p['note'],
          'entry_date': (p['entry_date'] as String).split('T').first,
          'is_settled': p['is_settled'] ?? false,
        });
        break;
      case OfflineAction.updateLedgerEntry:
        await _checkRowBeforeUpdate(
          table: 'ledger_entries',
          id: p['id'] as String,
          baseUpdatedAt: p['base_updated_at'] as String?,
        );
        await _client.from('ledger_entries').update({
          'person_id': p['person_id'],
          'amount': Money.fromMap(p).toDecimalString(),
          'direction': p['direction'],
          'note': p['note'],
          'entry_date': (p['entry_date'] as String).split('T').first,
          'is_settled': p['is_settled'] ?? false,
        }).eq('id', p['id'] as String);
        break;
      case OfflineAction.settleLedgerEntry:
        await _checkRowBeforeUpdate(
          table: 'ledger_entries',
          id: p['id'] as String,
          baseUpdatedAt: p['base_updated_at'] as String?,
        );
        await _client
            .from('ledger_entries')
            .update({'is_settled': p['isSettled'] as bool? ?? true})
            .eq('id', p['id'] as String);
        break;
      case OfflineAction.settleAllLedgerEntriesForPerson:
        await _client
            .from('ledger_entries')
            .update({'is_settled': true})
            .eq('person_id', p['personId'] as String)
            .eq('is_settled', false);
        break;
      case OfflineAction.deleteLedgerEntry:
        await _client
            .from('ledger_entries')
            .delete()
            .eq('id', p['id'] as String);
        break;
      case OfflineAction.insertLedgerPerson:
        await _client.from('ledger_people').upsert({
          'id': p['id'],
          'user_id': p['user_id'],
          'name': p['name'],
        });
        break;
      case OfflineAction.updateLedgerPerson:
        await _checkRowBeforeUpdate(
          table: 'ledger_people',
          id: p['id'] as String,
          baseUpdatedAt: p['base_updated_at'] as String?,
        );
        await _client
            .from('ledger_people')
            .update({'name': p['name']})
            .eq('id', p['id'] as String);
        break;
      case OfflineAction.deleteLedgerPerson:
        await _client
            .from('ledger_people')
            .delete()
            .eq('id', p['id'] as String);
        break;
      case OfflineAction.insertCategory:
        await _client.from('categories').upsert({
          if (p['id'] != null && (p['id'] as String).isNotEmpty) 'id': p['id'],
          'user_id': p['user_id'],
          'name': p['name'],
          if (p['icon'] != null) 'icon': p['icon'],
          if (p['color'] != null) 'color': p['color'],
        });
        break;
      case OfflineAction.deleteCategory:
        final userId = p['userId'] as String?;
        if (userId != null) {
          await _client
              .from('expenses')
              .update({'category_id': 'other'})
              .eq('user_id', userId)
              .eq('category_id', p['id'] as String);
        }
        await _client.from('categories').delete().eq('id', p['id'] as String);
        break;
      case OfflineAction.insertTag:
        await _client.from('tags').upsert({
          if (p['id'] != null && (p['id'] as String).isNotEmpty) 'id': p['id'],
          'user_id': p['user_id'],
          'name': p['name'],
          if (p['color'] != null) 'color': p['color'],
        });
        break;
      case OfflineAction.deleteTag:
        await _client.from('tags').delete().eq('id', p['id'] as String);
        break;
      case OfflineAction.insertAccount:
        await _client.from('accounts').upsert({
          if (p['id'] != null && (p['id'] as String).isNotEmpty) 'id': p['id'],
          'user_id': p['user_id'],
          'name': p['name'],
          'type': p['type'],
          'is_archived': p['is_archived'] ?? false,
        });
        break;
      case OfflineAction.updateAccount:
        await _checkRowBeforeUpdate(
          table: 'accounts',
          id: p['id'] as String,
          baseUpdatedAt: p['base_updated_at'] as String?,
        );
        await _client.from('accounts').update({
          'name': p['name'],
          'type': p['type'],
          'is_archived': p['is_archived'] ?? false,
        }).eq('id', p['id'] as String);
        break;
      case OfflineAction.archiveAccount:
        await _client
            .from('accounts')
            .update({'is_archived': p['is_archived'] as bool? ?? true})
            .eq('id', p['id'] as String);
        break;
      case OfflineAction.insertIncome:
        await _client.from('incomes').upsert({
          if (p['id'] != null && (p['id'] as String).isNotEmpty) 'id': p['id'],
          'user_id': p['user_id'],
          'amount': Money.fromMap(p).toDecimalString(),
          'source': p['source'],
          'account_id': p['account_id'],
          'income_date': (p['income_date'] as String).split('T').first,
          'note': p['note'],
        });
        break;
      case OfflineAction.updateIncome:
        await _checkRowBeforeUpdate(
          table: 'incomes',
          id: p['id'] as String,
          baseUpdatedAt: p['base_updated_at'] as String?,
        );
        await _client.from('incomes').update({
          'amount': Money.fromMap(p).toDecimalString(),
          'source': p['source'],
          'account_id': p['account_id'],
          'income_date': (p['income_date'] as String).split('T').first,
          'note': p['note'],
        }).eq('id', p['id'] as String);
        break;
      case OfflineAction.deleteIncome:
        await _client.from('incomes').delete().eq('id', p['id'] as String);
        break;
    }
  }

  Future<void> _syncSaveExpense(
    Map<String, dynamic> p, {
    required String mutationId,
    required bool isUpdate,
  }) async {
    final tagIds = extractTagIdsFromPayload(p);
    final baseUpdatedAt = p['base_updated_at'] as String?;
    final accountId = p['account_id'] as String?;

    try {
      dynamic saved;
      try {
        saved = await _client.rpc(
          'save_expense_with_tags_v2',
          params: {
            'p_id': p['id'],
            'p_category_id': p['category_id'],
            'p_amount': Money.fromMap(p).toDecimalString(),
            'p_expense_date': (p['expense_date'] as String).split('T').first,
            'p_note': p['note'],
            'p_import_job_id': p['import_job_id'],
            'p_tag_ids': tagIds,
            'p_expected_updated_at': baseUpdatedAt,
            'p_is_update': isUpdate,
            'p_account_id': accountId,
          },
        );
      } catch (e) {
        if (!isRpcMissingError(e)) rethrow;
        saved = await _client.rpc(
          'save_expense_with_tags',
          params: {
            'p_id': p['id'],
            'p_category_id': p['category_id'],
            'p_amount': Money.fromMap(p).toDecimalString(),
            'p_expense_date': (p['expense_date'] as String).split('T').first,
            'p_note': p['note'],
            'p_import_job_id': p['import_job_id'],
            'p_tag_ids': tagIds,
            'p_expected_updated_at': baseUpdatedAt,
            'p_is_update': isUpdate,
          },
        );
      }
      final cache = _cacheService;
      if (saved is Map && cache != null) {
        final savedMap = Map<String, dynamic>.from(saved);
        final userId = savedMap['user_id'] as String?;
        final expenseId = savedMap['id'] as String?;
        if (userId != null && expenseId != null) {
          final hasNewerPending = cache
              .getPendingMutations(userId)
              .any((m) =>
                  m.id != mutationId && m.payload['id'] == expenseId);
          if (!hasNewerPending) {
            await cache.saveLocalExpense(Expense.fromMap(savedMap));
          }
        }
      }
      return;
    } catch (e) {
      if (!isRpcMissingError(e)) rethrow;
    }

    // Phased-rollout fallback when Phase 2 SQL migration is not yet applied.
    if (isUpdate) {
      await _client.from('expenses').update({
        'category_id': p['category_id'],
        'amount': Money.fromMap(p).toDecimalString(),
        'expense_date': (p['expense_date'] as String).split('T').first,
        'note': p['note'],
      }).eq('id', p['id'] as String);
    } else {
      await _client.from('expenses').upsert({
        'id': p['id'],
        'user_id': p['user_id'],
        'category_id': p['category_id'],
        'amount': Money.fromMap(p).toDecimalString(),
        'expense_date': (p['expense_date'] as String).split('T').first,
        'note': p['note'],
        if (p['import_job_id'] != null) 'import_job_id': p['import_job_id'],
      });
    }

    // Replace tags without calling upsert (expense_tags has no UPDATE policy).
    await _client
        .from('expense_tags')
        .delete()
        .eq('expense_id', p['id'] as String);
    if (tagIds.isNotEmpty) {
      await _client.from('expense_tags').insert(
            tagIds
                .map((tagId) => {
                      'user_id': p['user_id'],
                      'expense_id': p['id'],
                      'tag_id': tagId,
                    })
                .toList(),
          );
    }
  }

  Future<void> _checkRowBeforeUpdate({
    required String table,
    required String id,
    required String? baseUpdatedAt,
  }) async {
    if (baseUpdatedAt == null) return;
    final existing = await _client
        .from(table)
        .select('id, updated_at')
        .eq('id', id)
        .maybeSingle();
    if (existing == null) {
      throw SyncConflictException(
        SyncConflictKind.deletedRemotely,
        conflictUserMessage(SyncConflictKind.deletedRemotely),
      );
    }
    final serverUpdatedAt = existing['updated_at'] as String?;
    if (isServerRowNewer(
      serverUpdatedAt: serverUpdatedAt,
      baseUpdatedAt: baseUpdatedAt,
    )) {
      throw SyncConflictException(
        SyncConflictKind.staleEdit,
        conflictUserMessage(SyncConflictKind.staleEdit),
      );
    }
  }
}
