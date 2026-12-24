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
import '../models/category.dart';

final categoryRepositoryProvider = Provider<ICategoryRepository>((ref) {
  return CategoryRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(offlineCacheServiceProvider),
    () => ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations(),
    (msg) => ref.read(offlineSyncServiceProvider.notifier).reportError(msg),
  );
});

class CategoryRepository implements ICategoryRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;
  final Future<int> Function()? _onScheduleSync;
  final void Function(String message)? _onQueueError;

  CategoryRepository(
    this._client, [
    this._cache,
    this._onScheduleSync,
    this._onQueueError,
  ]);

  @override
  Future<List<CustomCategory>> fetchAll(String userId) async {
    final cached = _cache?.getCachedCustomCategories(userId);

    try {
      final remote = await fetchAllPaged<CustomCategory>(
        idOf: (c) => c.id,
        fetchPage: (from, to) async {
          final rows = await _client
              .from('categories')
              .select()
              .eq('user_id', userId)
              .order('name', ascending: true)
              .order('id', ascending: true)
              .range(from, to)
              .timeout(const Duration(seconds: 6));
          return (rows as List)
              .map((r) => CustomCategory.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );
      final merged = _mergePendingCategories(userId, remote);
      await _cache?.cacheCustomCategories(userId, merged);
      return merged;
    } catch (e, st) {
      reportNonFatal(e, st, 'categories.fetch_all');
      if (cached != null) {
        return _mergePendingCategories(userId, cached);
      }
      return _mergePendingCategories(userId, <CustomCategory>[]);
    }
  }

  List<CustomCategory> _mergePendingCategories(
    String userId,
    List<CustomCategory> base,
  ) {
    final cache = _cache;
    if (cache == null) return base;
    final mutations = cache.getPendingMutations(userId);
    if (mutations.isEmpty) return base;

    final list = List<CustomCategory>.from(base);

    for (final m in mutations) {
      if (m.action == OfflineAction.insertCategory) {
        final cat = CustomCategory.fromMap(m.payload);
        final idx = list.indexWhere((c) =>
            c.id == cat.id ||
            c.name.toLowerCase() == cat.name.toLowerCase());
        if (idx >= 0) {
          list[idx] = cat;
        } else {
          list.add(cat);
        }
      } else if (m.action == OfflineAction.deleteCategory) {
        final id = m.payload['id'] as String;
        list.removeWhere((c) => c.id == id);
      }
    }

    return list;
  }

  @override
  Future<CustomCategory> upsert(CustomCategory category) =>
      saveCategory(category);

  /// Local-first save: writes locally + enqueues mutation + triggers background sync.
  @override
  Future<CustomCategory> saveCategory(CustomCategory category) async {
    final existingLocal = _cache
        ?.getCachedCustomCategories(category.userId)
        ?.where((c) =>
            (category.id.isNotEmpty && c.id == category.id) ||
            c.name.toLowerCase() == category.name.toLowerCase())
        .firstOrNull;
    final effectiveCategory = category.id.isEmpty
        ? category.copyWith(id: existingLocal?.id ?? const Uuid().v4())
        : category;

    final cache = _cache;
    if (cache == null) {
      throw const OfflineQueueException(
        'Offline storage is unavailable. Your category was not saved.',
      );
    }

    try {
      await cache.saveLocalCustomCategory(effectiveCategory);
      await cache.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: effectiveCategory.userId,
        action: OfflineAction.insertCategory,
        payload: effectiveCategory.toMap(),
        createdAt: DateTime.now(),
      ));
    } on OfflineQueueException catch (e) {
      _onQueueError?.call(e.message);
      rethrow;
    }

    unawaited(_onScheduleSync?.call());
    return effectiveCategory;
  }

  /// Local-first delete: removes locally + enqueues delete that supersedes pending inserts.
  @override
  Future<void> deleteCategory(String categoryId, String userId) async {
    final cache = _cache;
    if (cache == null) {
      throw const OfflineQueueException(
        'Offline storage is unavailable. Your change was not saved.',
      );
    }

    try {
      await cache.removeLocalCustomCategory(categoryId, userId);
      await cache.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: userId,
        action: OfflineAction.deleteCategory,
        payload: {'id': categoryId, 'userId': userId},
        createdAt: DateTime.now(),
      ));
    } on OfflineQueueException catch (e) {
      _onQueueError?.call(e.message);
      rethrow;
    }

    unawaited(_onScheduleSync?.call());
  }
}
