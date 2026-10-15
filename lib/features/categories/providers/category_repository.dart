import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/category.dart';

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(offlineCacheServiceProvider),
  );
});

class CategoryRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;

  CategoryRepository(this._client, [this._cache]);

  Future<List<CustomCategory>> fetchAll(String userId) async {
    final cached = _cache?.getCachedCustomCategories(userId);

    try {
      final rows = await _client
          .from('categories')
          .select()
          .eq('user_id', userId)
          .timeout(const Duration(seconds: 6));

      final remote =
          (rows as List).map((r) => CustomCategory.fromMap(r)).toList();
      final merged = _mergePendingCategories(userId, remote);

      await _cache?.cacheCustomCategories(userId, merged);
      return merged;
    } catch (_) {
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

  Future<CustomCategory> upsert(CustomCategory category) async {
    return saveCategory(category);
  }

  /// Inserts or updates a category and returns it.
  Future<CustomCategory> saveCategory(CustomCategory category) async {
    final effectiveCategory = category.id.isEmpty
        ? category.copyWith(id: const Uuid().v4())
        : category;

    // 1. Optimistic write to local cache immediately (0ms UI latency)
    await _cache?.saveLocalCustomCategory(effectiveCategory);

    try {
      final existing = await _client
          .from('categories')
          .select()
          .eq('user_id', effectiveCategory.userId)
          .ilike('name', effectiveCategory.name)
          .limit(1)
          .timeout(const Duration(seconds: 5));

      if (existing.isNotEmpty) {
        final row = await _client
            .from('categories')
            .update({
              'icon': effectiveCategory.icon,
              'color': effectiveCategory.color,
            })
            .eq('id', existing.first['id'])
            .select()
            .single()
            .timeout(const Duration(seconds: 5));

        final saved = CustomCategory.fromMap(row);
        await _cache?.saveLocalCustomCategory(saved);
        return saved;
      } else {
        final row = await _client
            .from('categories')
            .insert(effectiveCategory.toInsertMap())
            .select()
            .single()
            .timeout(const Duration(seconds: 5));

        final saved = CustomCategory.fromMap(row);
        await _cache?.saveLocalCustomCategory(saved);
        return saved;
      }
    } on PostgrestException catch (e) {
      if (e.code == '42501' || e.message.toLowerCase().contains('rls')) {
        throw Exception(
            'Permission denied: Please ensure Row Level Security (RLS) policies for INSERT/UPDATE are configured for the categories table.');
      }
      // Re-queue offline mutation
      await _enqueueCategoryMutation(effectiveCategory);
      return effectiveCategory;
    } catch (_) {
      // Offline fallback
      await _enqueueCategoryMutation(effectiveCategory);
      return effectiveCategory;
    }
  }

  Future<void> _enqueueCategoryMutation(CustomCategory category) async {
    await _cache?.enqueueMutation(OfflineMutation(
      id: const Uuid().v4(),
      userId: category.userId,
      action: OfflineAction.insertCategory,
      payload: category.toMap(),
      createdAt: DateTime.now(),
    ));
  }

  /// Deletes a custom category and reassigns all its expenses to 'other'.
  Future<void> deleteCategory(String categoryId, String userId) async {
    // 1. Optimistic removal from local cache
    await _cache?.removeLocalCustomCategory(categoryId, userId);

    try {
      await _client
          .from('expenses')
          .update({'category_id': 'other'})
          .eq('user_id', userId)
          .eq('category_id', categoryId)
          .timeout(const Duration(seconds: 5));

      await _client
          .from('categories')
          .delete()
          .eq('id', categoryId)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      await _cache?.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: userId,
        action: OfflineAction.deleteCategory,
        payload: {'id': categoryId, 'userId': userId},
        createdAt: DateTime.now(),
      ));
    }
  }
}
