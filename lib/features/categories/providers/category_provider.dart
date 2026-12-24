import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/categories/app_categories.dart';
import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/services/sentry_service.dart';
import '../models/category.dart';
import 'category_repository.dart';

final categoryProvider = StateNotifierProvider<CategoryNotifier, List<AppCategory>>((ref) {
  final session = ref.watch(currentSessionProvider);
  final repo = ref.watch(categoryRepositoryProvider);
  final cache = ref.watch(offlineCacheServiceProvider);
  return CategoryNotifier(session?.user.id, repo, cache);
});

class CategoryNotifier extends StateNotifier<List<AppCategory>> {
  final String? _userId;
  final ICategoryRepository _repo;
  final OfflineCacheService? _cache;
  List<CustomCategory> _customCategories = [];

  CategoryNotifier(this._userId, this._repo, [this._cache])
      : super(_buildInitialState(_cache, _userId)) {
    if (_userId != null) {
      final cached = _cache?.getCachedCustomCategories(_userId!);
      if (cached != null && cached.isNotEmpty) {
        _customCategories = List.from(cached);
      }
      _loadCustomCategories();
    }
  }

  static List<AppCategory> _buildInitialState(OfflineCacheService? cache, String? userId) {
    if (cache == null || userId == null) return AppCategories.all;
    final cached = cache.getCachedCustomCategories(userId);
    if (cached == null || cached.isEmpty) return AppCategories.all;
    return _buildMergedList(cached);
  }

  Future<void> refresh() => _loadCustomCategories();

  Future<void> _loadCustomCategories() async {
    if (_userId == null) return;
    try {
      _customCategories = await _repo.fetchAll(_userId!);
      _updateState();
    } catch (e, st) {
      SentryService.captureException(e, st);
    }
  }

  /// Exposed for unit testing safe parsing of legacy/remote icon & color values.
  @visibleForTesting
  static List<AppCategory> buildMergedListForTest(
    List<CustomCategory> customList,
  ) =>
      _buildMergedList(customList);

  static IconData? _parseIcon(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final codePoint = int.tryParse(trimmed);
    if (codePoint == null || codePoint <= 0) return null;
    // ignore: non_const_argument_for_const_parameter
    return IconData(codePoint, fontFamily: 'MaterialIcons');
  }

  static Color? _parseColor(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final asInt = int.tryParse(trimmed);
    if (asInt != null) return Color(asInt);

    var hex = trimmed.toUpperCase();
    if (hex.startsWith('#')) hex = hex.substring(1);
    if (hex.startsWith('0X')) hex = hex.substring(2);
    if (hex.length == 6) hex = 'FF$hex';
    if (hex.length != 8) return null;
    final parsed = int.tryParse(hex, radix: 16);
    return parsed != null ? Color(parsed) : null;
  }

  static List<AppCategory> _buildMergedList(List<CustomCategory> customList) {
    List<AppCategory> merged = List.from(AppCategories.all);
    for (final custom in customList) {
      final index = merged.indexWhere((c) =>
          c.id.toLowerCase() == custom.id.toLowerCase() ||
          c.id.toLowerCase() == custom.name.toLowerCase() ||
          c.name.toLowerCase() == custom.name.toLowerCase());

      final customIcon = _parseIcon(custom.icon);
      final customColor = _parseColor(custom.color);

      if (index != -1) {
        final existing = merged[index];
        merged[index] = AppCategory(
          id: existing.id,
          name: existing.name,
          icon: customIcon ?? existing.icon,
          color: customColor ?? existing.color,
          bgColor: existing.bgColor,
        );
      } else {
        merged.add(AppCategory(
          id: custom.id,
          name: custom.name,
          icon: customIcon ?? Icons.category_rounded,
          color: customColor ?? const Color(0xFF918FA1),
          bgColor: const Color(0xFF1F1F28),
        ));
      }
    }
    return merged;
  }

  void _updateState() {
    state = _buildMergedList(_customCategories);
  }

  Future<void> updateCategoryIcon(String categoryName, IconData icon) async {
    if (_userId == null) return;
    
    // Find if we already have this custom category
    final existingCustomIdx = _customCategories.indexWhere((c) => c.name.toLowerCase() == categoryName.toLowerCase());
    
    CustomCategory updated;
    if (existingCustomIdx != -1) {
      updated = CustomCategory(
        id: _customCategories[existingCustomIdx].id,
        userId: _userId!,
        name: _customCategories[existingCustomIdx].name,
        icon: icon.codePoint.toString(),
        color: _customCategories[existingCustomIdx].color,
        createdAt: _customCategories[existingCustomIdx].createdAt,
      );
    } else {
      updated = CustomCategory(
        id: '', // Will be assigned by DB
        userId: _userId!,
        name: categoryName,
        icon: icon.codePoint.toString(),
        createdAt: DateTime.now(),
      );
    }

    try {
      final saved = await _repo.saveCategory(updated);
      if (existingCustomIdx != -1) {
        _customCategories[existingCustomIdx] = saved;
      } else {
        _customCategories.add(saved);
      }
      _updateState();
    } catch (e) {
      rethrow;
    }
  }

  /// Returns true if the given category id is a user-created custom category (has a DB UUID).
  bool isCustomCategory(String id) {
    final uuidRegex = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);
    return uuidRegex.hasMatch(id);
  }

  AppCategory byId(String id) {
    final search = id.trim().toLowerCase();
    return state.firstWhere(
      (c) => c.id.toLowerCase() == search || c.name.toLowerCase() == search,
      orElse: () => AppCategories.customFallback(id),
    );
  }

  Future<void> createCustomCategory(String name, IconData icon, Color color) async {
    if (_userId == null) return;
    
    // Check if it already exists natively or as custom
    final existingNativeIdx = AppCategories.all.indexWhere((c) => c.name.toLowerCase() == name.trim().toLowerCase() || c.id.toLowerCase() == name.trim().toLowerCase());
    final existingCustomIdx = _customCategories.indexWhere((c) => c.name.toLowerCase() == name.trim().toLowerCase());
    
    if (existingNativeIdx != -1 || existingCustomIdx != -1) {
      throw Exception('A category with this name already exists.');
    }

    final newCat = CustomCategory(
      id: '', // DB assigned
      userId: _userId!,
      name: name.trim(),
      icon: icon.codePoint.toString(),
      color: color.toARGB32().toString(),
      createdAt: DateTime.now(),
    );

    try {
      final saved = await _repo.saveCategory(newCat);
      _customCategories.add(saved);
      _updateState();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteCustomCategory(String categoryId) async {
    if (_userId == null) return;
    final idx = _customCategories.indexWhere((c) => c.id == categoryId);
    if (idx == -1) return;

    try {
      await _repo.deleteCategory(categoryId, _userId!);
      _customCategories.removeAt(idx);
      _updateState();
    } catch (e) {
      rethrow;
    }
  }
}
