import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/supabase/supabase_paging.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/tag.dart';

class TagRepository implements ITagRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;
  final Future<int> Function()? _onScheduleSync;
  final void Function(String message)? _onQueueError;

  TagRepository(
    this._client, [
    this._cache,
    this._onScheduleSync,
    this._onQueueError,
  ]);

  @override
  Future<List<Tag>> fetchAll(String userId) async {
    final cached = _cache?.getCachedTags(userId);

    try {
      final remote = await fetchAllPaged<Tag>(
        idOf: (t) => t.id,
        fetchPage: (from, to) async {
          final rows = await _client
              .from('tags')
              .select()
              .eq('user_id', userId)
              .order('name', ascending: true)
              .order('id', ascending: true)
              .range(from, to)
              .timeout(const Duration(seconds: 6));
          return (rows as List)
              .map((r) => Tag.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );
      final merged = _mergePendingTags(userId, remote);
      await _cache?.cacheTags(userId, merged);
      return merged;
    } catch (_) {
      if (cached != null) {
        return _mergePendingTags(userId, cached);
      }
      return _mergePendingTags(userId, <Tag>[]);
    }
  }

  List<Tag> _mergePendingTags(String userId, List<Tag> base) {
    final cache = _cache;
    if (cache == null) return base;
    final mutations = cache.getPendingMutations(userId);
    if (mutations.isEmpty) return base;

    final list = List<Tag>.from(base);

    for (final m in mutations) {
      if (m.action == OfflineAction.insertTag) {
        final tag = Tag.fromMap(m.payload);
        final idx = list.indexWhere((t) =>
            t.id == tag.id ||
            t.name.toLowerCase() == tag.name.toLowerCase());
        if (idx >= 0) {
          list[idx] = tag;
        } else {
          list.add(tag);
        }
      } else if (m.action == OfflineAction.deleteTag) {
        final id = m.payload['id'] as String;
        list.removeWhere((t) => t.id == id);
      }
    }

    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  /// Local-first insert: persists locally + enqueues mutation + triggers sync.
  @override
  Future<Tag> insert(Tag tag) async {
    final effectiveTag =
        tag.id.isEmpty ? tag.copyWith(id: const Uuid().v4()) : tag;

    final cache = _cache;
    if (cache == null) {
      throw const OfflineQueueException(
        'Offline storage is unavailable. Your tag was not saved.',
      );
    }

    try {
      await cache.saveLocalTag(effectiveTag);
      await cache.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: effectiveTag.userId,
        action: OfflineAction.insertTag,
        payload: effectiveTag.toMap(),
        createdAt: DateTime.now(),
      ));
    } on OfflineQueueException catch (e) {
      _onQueueError?.call(e.message);
      rethrow;
    }

    unawaited(_onScheduleSync?.call());
    return effectiveTag;
  }

  /// Local-first delete: removes locally + enqueues delete superseding inserts.
  @override
  Future<void> delete(String tagId, {String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid == null) {
      await _client
          .from('tags')
          .delete()
          .eq('id', tagId)
          .timeout(const Duration(seconds: 5));
      return;
    }

    final cache = _cache;
    if (cache == null) {
      throw const OfflineQueueException(
        'Offline storage is unavailable. Your change was not saved.',
      );
    }

    try {
      await cache.removeLocalTag(tagId, uid);
      await cache.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: uid,
        action: OfflineAction.deleteTag,
        payload: {'id': tagId},
        createdAt: DateTime.now(),
      ));
    } on OfflineQueueException catch (e) {
      _onQueueError?.call(e.message);
      rethrow;
    }

    unawaited(_onScheduleSync?.call());
  }
}

final tagRepositoryProvider = Provider<ITagRepository>((ref) {
  return TagRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(offlineCacheServiceProvider),
    () => ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations(),
    (msg) => ref.read(offlineSyncServiceProvider.notifier).reportError(msg),
  );
});

final tagsProvider = AsyncNotifierProvider<TagsNotifier, List<Tag>>(() {
  return TagsNotifier();
});

class TagsNotifier extends AsyncNotifier<List<Tag>> {
  @override
  Future<List<Tag>> build() async {
    final repo = ref.watch(tagRepositoryProvider);
    final client = ref.watch(supabaseClientProvider);
    final userId = client.auth.currentUser?.id;
    if (userId == null) return [];

    return repo.fetchAll(userId);
  }

  Future<Tag> addTag(String name) async {
    final client = ref.read(supabaseClientProvider);
    final userId = client.auth.currentUser!.id;
    final repo = ref.read(tagRepositoryProvider);

    if (state.value != null) {
      final existing = state.value!
          .where((t) => t.name.toLowerCase() == name.toLowerCase())
          .toList();
      if (existing.isNotEmpty) return existing.first;
    }

    final newTag = Tag(id: '', userId: userId, name: name);
    final savedTag = await repo.insert(newTag);

    if (state.value != null) {
      final list = List<Tag>.from(state.value!);
      list.add(savedTag);
      list.sort((a, b) => a.name.compareTo(b.name));
      state = AsyncData(list);
    } else {
      ref.invalidateSelf();
    }

    return savedTag;
  }

  Future<void> deleteTag(String tagId) async {
    final repo = ref.read(tagRepositoryProvider);
    await repo.delete(tagId);

    if (state.value != null) {
      final list = List<Tag>.from(state.value!);
      list.removeWhere((t) => t.id == tagId);
      state = AsyncData(list);
    }
  }
}
