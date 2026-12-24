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
import '../models/account.dart';

/// Local-first repository for user-owned payment accounts (`Cash`, `UPI`, `Bank`,
/// `Card`, `Wallet`). Uses soft-archiving instead of hard deletion so historical
/// expenses and incomes keep valid references.
class AccountRepository implements IAccountRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;
  final Future<int> Function()? _onScheduleSync;
  final void Function(String message)? _onQueueError;

  AccountRepository(
    this._client, [
    this._cache,
    this._onScheduleSync,
    this._onQueueError,
  ]);

  @override
  Future<List<Account>> fetchAll(String userId) async {
    final result = await _fetchAllWithStatus(userId);
    return result.accounts;
  }

  Future<({List<Account> accounts, bool fetchSucceeded})> _fetchAllWithStatus(
    String userId,
  ) async {
    final cached = _cache?.getCachedAccounts(userId);
    try {
      final remote = await fetchAllPaged<Account>(
        idOf: (a) => a.id,
        fetchPage: (from, to) async {
          final rows = await _client
              .from('accounts')
              .select()
              .eq('user_id', userId)
              .order('is_archived', ascending: true)
              .order('id', ascending: true)
              .range(from, to)
              .timeout(const Duration(seconds: 8));
          return (rows as List)
              .map((r) => Account.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );
      final merged = _mergePending(userId, remote);
      await _cache?.cacheAccounts(userId, merged);
      return (accounts: merged, fetchSucceeded: true);
    } catch (e, st) {
      reportNonFatal(e, st, 'accounts.fetch_all');
      if (cached != null) {
        return (accounts: _mergePending(userId, cached), fetchSucceeded: false);
      }
      return (accounts: _mergePending(userId, const []), fetchSucceeded: false);
    }
  }

  @override
  Future<List<Account>> ensureDefaultAccounts(String userId) async {
    final result = await _fetchAllWithStatus(userId);
    if (result.accounts.isNotEmpty) return result.accounts;
    // Never seed defaults on a failed/offline fetch (would duplicate existing rows).
    if (!result.fetchSucceeded) return result.accounts;

    final now = DateTime.now();
    const defaults = [
      (name: 'Cash', type: AccountType.cash),
      (name: 'UPI', type: AccountType.upi),
      (name: 'Bank', type: AccountType.bank),
    ];

    final created = <Account>[];
    for (final d in defaults) {
      final acc = Account(
        id: const Uuid().v4(),
        userId: userId,
        name: d.name,
        type: d.type,
        isArchived: false,
        createdAt: now,
      );
      await insert(acc);
      created.add(acc);
    }
    return created;
  }

  @override
  Future<Account> insert(Account account) async {
    final effective =
        account.id.isEmpty ? account.copyWith(id: const Uuid().v4()) : account;
    await _persistAndQueue(
      localWrite: () => _cache?.saveLocalAccount(effective),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: effective.userId,
        action: OfflineAction.insertAccount,
        payload: effective.toMap(),
        createdAt: DateTime.now(),
      ),
    );
    return effective;
  }

  @override
  Future<Account> update(Account account) async {
    final baseUpdatedAt = account.updatedAt ??
        _cache
            ?.getCachedAccounts(account.userId)
            ?.where((a) => a.id == account.id)
            .firstOrNull
            ?.updatedAt;
    final payload = Map<String, dynamic>.from(account.toMap());
    if (baseUpdatedAt != null) {
      payload['base_updated_at'] = baseUpdatedAt;
    }

    await _persistAndQueue(
      localWrite: () => _cache?.saveLocalAccount(account),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: account.userId,
        action: OfflineAction.updateAccount,
        payload: payload,
        createdAt: DateTime.now(),
      ),
    );
    return account;
  }

  @override
  Future<void> setArchived(
    String id, {
    required String userId,
    required bool isArchived,
  }) async {
    await _persistAndQueue(
      localWrite: () => _cache?.setLocalAccountArchived(id, userId, isArchived),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: userId,
        action: OfflineAction.archiveAccount,
        payload: {'id': id, 'is_archived': isArchived},
        createdAt: DateTime.now(),
      ),
    );
  }

  List<Account> _mergePending(String userId, List<Account> base) {
    final cache = _cache;
    if (cache == null) return base;
    final mutations = cache.getPendingMutations(userId);
    if (mutations.isEmpty) return base;

    final list = List<Account>.from(base);
    for (final m in mutations) {
      if (m.action == OfflineAction.insertAccount ||
          m.action == OfflineAction.updateAccount) {
        final acc = Account.fromMap(m.payload);
        final idx = list.indexWhere((a) => a.id == acc.id);
        if (idx >= 0) {
          list[idx] = acc;
        } else {
          list.add(acc);
        }
      } else if (m.action == OfflineAction.archiveAccount) {
        final id = m.payload['id'] as String?;
        final isArchived = m.payload['is_archived'] as bool? ?? true;
        final idx = list.indexWhere((a) => a.id == id);
        if (idx >= 0) {
          list[idx] = list[idx].copyWith(isArchived: isArchived);
        }
      }
    }
    list.sort((a, b) {
      if (a.isArchived != b.isArchived) return a.isArchived ? 1 : -1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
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

final accountRepositoryProvider = Provider<IAccountRepository>((ref) {
  final demoDb = ref.watch(demoLocalDbProvider);
  if (demoDb != null) return DemoAccountRepository(demoDb);
  final client = ref.watch(supabaseClientProvider);
  final cache = ref.watch(offlineCacheServiceProvider);
  return AccountRepository(
    client,
    cache,
    () => ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations(),
    (msg) => ref.read(offlineSyncServiceProvider.notifier).reportError(msg),
  );
});
