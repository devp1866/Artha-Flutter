import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/category.dart';

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(ref.watch(supabaseClientProvider));
});

class CategoryRepository {
  final SupabaseClient _client;

  CategoryRepository(this._client);

  Future<List<CustomCategory>> fetchAll(String userId) async {
    final rows = await _client
        .from('categories')
        .select()
        .eq('user_id', userId);
    return (rows as List).map((r) => CustomCategory.fromMap(r)).toList();
  }

  Future<CustomCategory> upsert(CustomCategory category) async {
    final Map<String, dynamic> data = category.toInsertMap();
    if (category.id.isNotEmpty && category.id != 'new') {
      // If we have a real UUID, we can include it in the insert to do an upsert or match by name?
      // The user wants to set a category's icon once and it fixes everywhere.
      // In this DB schema, name is unique per user? Wait, name is NOT marked unique in the SQL schema provided, but logically it is.
      // Let's match by name if we are upserting, or just upsert by ID.
      data['id'] = category.id;
    }

    final row = await _client
        .from('categories')
        .upsert(data, onConflict: 'id') // Wait, if we don't have id but we want to upsert by name? There is no unique constraint on name.
        .select()
        .single();
    return CustomCategory.fromMap(row);
  }

  /// Inserts a new category and returns it. If we need to match by name, we first check if it exists.
  Future<CustomCategory> saveCategory(CustomCategory category) async {
    // Check if category with this name already exists for this user
    final existing = await _client
        .from('categories')
        .select()
        .eq('user_id', category.userId)
        .ilike('name', category.name)
        .limit(1);
    
    try {
      if (existing.isNotEmpty) {
        // Update existing
        final row = await _client
            .from('categories')
            .update({
              'icon': category.icon,
              'color': category.color,
            })
            .eq('id', existing.first['id'])
            .select()
            .single();
        return CustomCategory.fromMap(row);
      } else {
        // Insert new
        final row = await _client
            .from('categories')
            .insert(category.toInsertMap())
            .select()
            .single();
        return CustomCategory.fromMap(row);
      }
    } on PostgrestException catch (e) {
      if (e.code == '42501' || e.message.toLowerCase().contains('rls')) {
        throw Exception('Permission denied: Please ensure Row Level Security (RLS) policies for INSERT/UPDATE are configured for the categories table.');
      }
      rethrow;
    }
  }

  /// Deletes a custom category and reassigns all its expenses to 'other'.
  Future<void> deleteCategory(String categoryId, String userId) async {
    // Step 1: Reassign all expenses with this category_id to 'other'
    await _client
        .from('expenses')
        .update({'category_id': 'other'})
        .eq('user_id', userId)
        .eq('category_id', categoryId);

    // Step 2: Delete the category row
    await _client.from('categories').delete().eq('id', categoryId);
  }
}
