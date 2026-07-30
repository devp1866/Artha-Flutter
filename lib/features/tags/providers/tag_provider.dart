import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/tag.dart';

class TagRepository {
  final SupabaseClient _client;
  TagRepository(this._client);

  Future<List<Tag>> fetchAll(String userId) async {
    final rows = await _client
        .from('tags')
        .select()
        .eq('user_id', userId)
        .order('name', ascending: true);

    return (rows as List).map((r) => Tag.fromMap(r)).toList();
  }

  Future<Tag> insert(Tag tag) async {
    final row = await _client
        .from('tags')
        .insert(tag.toInsertMap())
        .select()
        .single();
    return Tag.fromMap(row);
  }

  Future<void> delete(String tagId) async {
    await _client.from('tags').delete().eq('id', tagId);
  }
}

final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return TagRepository(ref.watch(supabaseClientProvider));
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
