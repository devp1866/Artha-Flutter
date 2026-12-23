import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase/supabase_provider.dart';
import '../utils/money.dart';
import 'offline_cache_service.dart';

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
  }) {
    return SyncState(
      isSyncing: isSyncing ?? this.isSyncing,
      pendingCount: pendingCount ?? this.pendingCount,
      failedCount: failedCount ?? this.failedCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: lastError,
    );
  }
}

final offlineSyncServiceProvider =
    StateNotifierProvider<OfflineSyncService, SyncState>((ref) {
  final cacheService = ref.watch(offlineCacheServiceProvider);
  final client = ref.watch(supabaseClientProvider);
  return OfflineSyncService(cacheService, client);
});

class OfflineSyncService extends StateNotifier<SyncState> {
  final OfflineCacheService _cacheService;
  final SupabaseClient _client;
  bool _isProcessing = false;

  OfflineSyncService(this._cacheService, this._client)
      : super(const SyncState()) {
    _refreshCount();
  }

  void _refreshCount() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      state = state.copyWith(pendingCount: 0, failedCount: 0);
      return;
    }
    final pending = _cacheService.getPendingCount(userId);
    final failed = _cacheService.getFailedCount(userId);
    final lastSynced = _cacheService.getLastSyncedAt(userId);
    state = state.copyWith(
      pendingCount: pending,
      failedCount: failed,
      lastSyncedAt: lastSynced,
    );
  }

  List<FailedMutation> getFailedMutations() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    return _cacheService.getFailedMutations(userId);
  }

  Future<int> retryFailedMutation(String mutationId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return 0;
    final failed = _cacheService.getFailedMutations(userId);
    final match =
        failed.where((f) => f.mutation.id == mutationId).firstOrNull;
    if (match == null) return 0;
    await _cacheService.removeFailedMutation(mutationId);
    await _cacheService.enqueueMutation(match.mutation);
    _refreshCount();
    return syncPendingMutations();
  }

  Future<int> retryAllFailedMutations() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return 0;
    final failed = _cacheService.getFailedMutations(userId);
    for (final f in failed) {
      await _cacheService.removeFailedMutation(f.mutation.id);
      await _cacheService.enqueueMutation(f.mutation);
    }
    _refreshCount();
    return syncPendingMutations();
  }

  Future<void> discardFailedMutation(String mutationId) async {
    await _cacheService.removeFailedMutation(mutationId);
    _refreshCount();
  }

  Future<int> syncPendingMutations() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || _isProcessing) return 0;

    final mutations = _cacheService.getPendingMutations(userId);
    if (mutations.isEmpty) {
      await _cacheService.setLastSyncedAt(userId, DateTime.now());
      _refreshCount();
      state = state.copyWith(pendingCount: 0, isSyncing: false);
      return 0;
    }

    _isProcessing = true;
    state = state.copyWith(isSyncing: true, pendingCount: mutations.length);

    int syncedCount = 0;
    bool networkDropped = false;

    try {
      for (final mutation in mutations) {
        try {
          switch (mutation.action) {
            case OfflineAction.insertExpense:
              await _syncInsertExpense(mutation.payload);
              break;
            case OfflineAction.updateExpense:
              await _syncUpdateExpense(mutation.payload);
              break;
            case OfflineAction.deleteExpense:
              await _syncDeleteExpense(mutation.payload['id'] as String);
              break;
            case OfflineAction.insertLedgerEntry:
              await _syncInsertLedgerEntry(mutation.payload);
              break;
            case OfflineAction.updateLedgerEntry:
              await _syncUpdateLedgerEntry(mutation.payload);
              break;
            case OfflineAction.settleLedgerEntry:
              await _syncSettleLedgerEntry(
                mutation.payload['id'] as String,
                mutation.payload['isSettled'] as bool? ?? true,
              );
              break;
            case OfflineAction.settleAllLedgerEntriesForPerson:
              await _syncSettleAllLedgerEntriesForPerson(
                mutation.payload['personId'] as String,
              );
              break;
            case OfflineAction.deleteLedgerEntry:
              await _syncDeleteLedgerEntry(mutation.payload['id'] as String);
              break;
            case OfflineAction.insertLedgerPerson:
              await _syncInsertLedgerPerson(mutation.payload);
              break;
            case OfflineAction.updateLedgerPerson:
              await _syncUpdateLedgerPerson(mutation.payload);
              break;
            case OfflineAction.deleteLedgerPerson:
              await _syncDeleteLedgerPerson(mutation.payload['id'] as String);
              break;
            case OfflineAction.insertCategory:
              await _syncInsertCategory(mutation.payload);
              break;
            case OfflineAction.deleteCategory:
              await _syncDeleteCategory(
                mutation.payload['id'] as String,
                mutation.payload['userId'] as String?,
              );
              break;
            case OfflineAction.insertTag:
              await _syncInsertTag(mutation.payload);
              break;
            case OfflineAction.deleteTag:
              await _syncDeleteTag(mutation.payload['id'] as String);
              break;
          }

          // Successfully executed against remote backend: remove from queue!
          await _cacheService.removeMutation(mutation.id);
          syncedCount++;
        } on SocketException {
          networkDropped = true;
          break;
        } catch (e) {
          final errStr = e.toString().toLowerCase();
          if (errStr.contains('socket') ||
              errStr.contains('clientexception') ||
              errStr.contains('failed host lookup') ||
              errStr.contains('timeout')) {
            networkDropped = true;
            break;
          }
          // Non-network error (e.g., constraint/auth error): preserve in Dead-Letter Vault
          // instead of silently discarding financial data.
          await _cacheService.recordFailedMutation(mutation, e.toString());
          await _cacheService.removeMutation(mutation.id);
        }
      }
      if (!networkDropped) {
        await _cacheService.setLastSyncedAt(userId, DateTime.now());
      }
    } finally {
      _isProcessing = false;
      _refreshCount();
      state = state.copyWith(isSyncing: false);
    }

    return syncedCount;
  }

  // ── Handlers ─────────────────────────────────────────────────────────────

  Future<void> _syncInsertExpense(Map<String, dynamic> payload) async {
    final insertMap = {
      'id': payload['id'],
      'user_id': payload['user_id'],
      'category_id': payload['category_id'],
      'amount': Money.fromMap(payload).toDecimalString(),
      'expense_date': (payload['expense_date'] as String).split('T').first,
      'note': payload['note'],
      if (payload['import_job_id'] != null)
        'import_job_id': payload['import_job_id'],
    };

    await _client.from('expenses').upsert(insertMap);

    // Sync tags if present
    final tags = payload['tags'] as List?;
    if (tags != null && tags.isNotEmpty) {
      final tagInserts = tags.map((t) => {
            'user_id': payload['user_id'],
            'expense_id': payload['id'],
            'tag_id': t['id'],
          }).toList();
      await _client.from('expense_tags').upsert(tagInserts);
    }
  }

  Future<void> _syncUpdateExpense(Map<String, dynamic> payload) async {
    await _client.from('expenses').update({
      'category_id': payload['category_id'],
      'amount': Money.fromMap(payload).toDecimalString(),
      'expense_date': (payload['expense_date'] as String).split('T').first,
      'note': payload['note'],
    }).eq('id', payload['id']);
  }

  Future<void> _syncDeleteExpense(String id) async {
    await _client.from('expenses').delete().eq('id', id);
  }

  Future<void> _syncInsertLedgerEntry(Map<String, dynamic> payload) async {
    await _client.from('ledger_entries').upsert({
      'id': payload['id'],
      'user_id': payload['user_id'],
      'person_id': payload['person_id'],
      'amount': Money.fromMap(payload).toDecimalString(),
      'direction': payload['direction'],
      'note': payload['note'],
      'entry_date': (payload['entry_date'] as String).split('T').first,
      'is_settled': payload['is_settled'] ?? false,
    });
  }

  Future<void> _syncSettleLedgerEntry(String id, bool isSettled) async {
    await _client
        .from('ledger_entries')
        .update({'is_settled': isSettled}).eq('id', id);
  }

  Future<void> _syncInsertLedgerPerson(Map<String, dynamic> payload) async {
    await _client.from('ledger_people').upsert({
      'id': payload['id'],
      'user_id': payload['user_id'],
      'name': payload['name'],
    });
  }

  Future<void> _syncUpdateLedgerEntry(Map<String, dynamic> payload) async {
    await _client.from('ledger_entries').update({
      'person_id': payload['person_id'],
      'amount': Money.fromMap(payload).toDecimalString(),
      'direction': payload['direction'],
      'note': payload['note'],
      'entry_date': (payload['entry_date'] as String).split('T').first,
      'is_settled': payload['is_settled'] ?? false,
    }).eq('id', payload['id']);
  }

  Future<void> _syncSettleAllLedgerEntriesForPerson(String personId) async {
    await _client
        .from('ledger_entries')
        .update({'is_settled': true})
        .eq('person_id', personId)
        .eq('is_settled', false);
  }

  Future<void> _syncDeleteLedgerEntry(String id) async {
    await _client.from('ledger_entries').delete().eq('id', id);
  }

  Future<void> _syncUpdateLedgerPerson(Map<String, dynamic> payload) async {
    await _client.from('ledger_people').update({
      'name': payload['name'],
    }).eq('id', payload['id']);
  }

  Future<void> _syncDeleteLedgerPerson(String id) async {
    await _client.from('ledger_people').delete().eq('id', id);
  }

  Future<void> _syncInsertCategory(Map<String, dynamic> payload) async {
    final insertMap = {
      if (payload['id'] != null && (payload['id'] as String).isNotEmpty)
        'id': payload['id'],
      'user_id': payload['user_id'],
      'name': payload['name'],
      if (payload['icon'] != null) 'icon': payload['icon'],
      if (payload['color'] != null) 'color': payload['color'],
    };
    await _client.from('categories').upsert(insertMap);
  }

  Future<void> _syncDeleteCategory(String id, String? userId) async {
    if (userId != null) {
      await _client
          .from('expenses')
          .update({'category_id': 'other'})
          .eq('user_id', userId)
          .eq('category_id', id);
    }
    await _client.from('categories').delete().eq('id', id);
  }

  Future<void> _syncInsertTag(Map<String, dynamic> payload) async {
    final insertMap = {
      if (payload['id'] != null && (payload['id'] as String).isNotEmpty)
        'id': payload['id'],
      'user_id': payload['user_id'],
      'name': payload['name'],
      if (payload['color'] != null) 'color': payload['color'],
    };
    await _client.from('tags').upsert(insertMap);
  }

  Future<void> _syncDeleteTag(String id) async {
    await _client.from('tags').delete().eq('id', id);
  }
}
