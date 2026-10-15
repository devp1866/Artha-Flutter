import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/tag.dart';

class TagRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;
  TagRepository(this._client, [this._cache]);

  Future<List<Tag>> fetchAll(String userId) async {
    final cached = _cache?.getCachedTags(userId);

    try {
      final rows = await _client
          .from('tags')
          .select()
          .eq('user_id', userId)
          .order('name', ascending: true)
          .timeout(const Duration(seconds: 6));

      final remote = (rows as List).map((r) => Tag.fromMap(r)).toList();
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

  Future<Tag> insert(Tag tag) async {
    final effectiveTag =
        tag.id.isEmpty ? tag.copyWith(id: const Uuid().v4()) : tag;

    await _cache?.saveLocalTag(effectiveTag);

    try {
      final row = await _client
          .from('tags')
          .insert(effectiveTag.toInsertMap())
          .select()
          .single()
          .timeout(const Duration(seconds: 5));

      final saved = Tag.fromMap(row);
      await _cache?.saveLocalTag(saved);
      return saved;
    } catch (_) {
      await _cache?.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: effectiveTag.userId,
        action: OfflineAction.insertTag,
        payload: effectiveTag.toMap(),
        createdAt: DateTime.now(),
      ));
      return effectiveTag;
    }
  }

  Future<void> delete(String tagId, {String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid != null) {
      await _cache?.removeLocalTag(tagId, uid);
    }

    try {
      await _client
          .from('tags')
          .delete()
          .eq('id', tagId)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      if (uid != null) {
        await _cache?.enqueueMutation(OfflineMutation(
          id: const Uuid().v4(),
          userId: uid,
          action: OfflineAction.deleteTag,
          payload: {'id': tagId},
          createdAt: DateTime.now(),
        ));
      }
    }
  }
}

final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return TagRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(offlineCacheServiceProvider),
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
    
    // Check if tag already exists in memory
    if (state.value != null) {
      final existing = state.value!.where((t) => t.name.toLowerCase() == name.toLowerCase()).toList();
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
