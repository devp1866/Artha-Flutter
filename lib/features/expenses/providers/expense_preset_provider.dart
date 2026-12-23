import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../core/categories/app_categories.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/utils/money.dart';
import '../../categories/providers/category_provider.dart';
import '../../tags/providers/tag_provider.dart';
import '../models/expense.dart';
import '../models/expense_preset.dart';
import 'expense_provider.dart';

final expensePresetsProvider =
    StateNotifierProvider<ExpensePresetsNotifier, List<ExpensePreset>>((ref) {
  return ExpensePresetsNotifier(ref);
});

class ExpensePresetsNotifier extends StateNotifier<List<ExpensePreset>> {
  final Ref _ref;
  List<ExpensePreset> _customPresets = [];

  ExpensePresetsNotifier(this._ref) : super([]) {
    _loadAndCompute();
    // Recompute when allExpensesProvider changes
    _ref.listen(allExpensesProvider, (_, __) {
      _loadAndCompute();
    });
  }

  String? get _userId => _ref.read(supabaseClientProvider).auth.currentUser?.id;
  String get _prefsKey => 'custom_expense_presets_${_userId ?? 'anon'}';

  Future<void> _loadAndCompute() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as List;
        _customPresets = decoded
            .map((item) => ExpensePreset.fromMap(Map<String, dynamic>.from(item)))
            .toList();
      }
    } catch (_) {
      _customPresets = [];
    }

    _computeMergedList();
  }

  void _computeMergedList() {
    final expenses = _ref.read(allExpensesProvider).value ?? [];
    final sixtyDaysAgo = DateTime.now().subtract(const Duration(days: 60));

    // Filter to past 60 days
    final recent = expenses.where((e) => e.date.isAfter(sixtyDaysAgo)).toList();

    // Grouping: categoryId + rounded amount + note
    final Map<String, ({Expense sample, int count})> clusters = {};

    for (final e in recent) {
      final noteClean = (e.note ?? '').trim().toLowerCase();
      // Group by rounded 10-paisa bucket to keep near-identical presets together
      final bucket = e.amount.minorUnits ~/ 10;
      final key = '${e.categoryId}|$bucket|$noteClean';

      if (clusters.containsKey(key)) {
        clusters[key] = (sample: clusters[key]!.sample, count: clusters[key]!.count + 1);
      } else {
        clusters[key] = (sample: e, count: 1);
      }
    }

    // Sort clusters by frequency
    final sortedClusters = clusters.values.toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    final categories = _ref.read(categoryProvider);

    final List<ExpensePreset> analyticalSuggestions = [];
    for (final cluster in sortedClusters) {
      // Must appear at least 2 times to qualify as an analytical preset
      if (cluster.count < 2) continue;
      if (analyticalSuggestions.length >= 5) break;

      final sample = cluster.sample;
      final cat = categories.firstWhere(
        (c) => c.id == sample.categoryId,
        orElse: () => AppCategories.customFallback(sample.categoryId),
      );

      final title = (sample.note != null && sample.note!.trim().isNotEmpty)
          ? sample.note!.trim()
          : cat.name;

      // Ensure not duplicate of an existing custom preset
      final isDup = _customPresets.any((p) =>
          p.title.toLowerCase() == title.toLowerCase() &&
          (p.amount - sample.amount).abs() < const Money.fromMinorUnits(10));

      if (!isDup) {
        analyticalSuggestions.add(ExpensePreset(
          id: 'analytical_${sample.categoryId}_${sample.amount.minorUnits}',
          title: title,
          amount: sample.amount,
          categoryId: sample.categoryId,
          tags: sample.tags.map((t) => t.name).toList(),
          isCustom: false,
          usageCount: cluster.count,
        ));
      }
    }

    // Merged: Custom pinned presets first, then analytical suggestions
    state = [..._customPresets, ...analyticalSuggestions];
  }

  Future<void> addCustomPreset({
    required String title,
    required Money amount,
    required String categoryId,
    List<String> tags = const [],
  }) async {
    final newPreset = ExpensePreset(
      id: const Uuid().v4(),
      title: title.trim(),
      amount: amount,
      categoryId: categoryId,
      tags: tags,
      isCustom: true,
      usageCount: 0,
    );

    _customPresets.insert(0, newPreset);
    await _persistCustomPresets();
    _computeMergedList();
  }

  Future<void> removeCustomPreset(String presetId) async {
    _customPresets.removeWhere((p) => p.id == presetId);
    await _persistCustomPresets();
    _computeMergedList();
  }

  Future<void> _persistCustomPresets() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_customPresets.map((p) => p.toMap()).toList());
      await prefs.setString(_prefsKey, encoded);
    } catch (e, st) {
      reportNonFatal(e, st, 'expense_presets.persist');
    }
  }

  /// Instant 1-tap logging of an expense from a preset
  Future<void> quickLogPreset(ExpensePreset preset) async {
    final userId = _userId;
    if (userId == null) return;

    final allTags = _ref.read(tagsProvider).valueOrNull ?? [];
    final matchingTags = allTags.where((t) => preset.tags.contains(t.name)).toList();

    final expense = Expense(
      id: const Uuid().v4(),
      userId: userId,
      categoryId: preset.categoryId,
      amount: preset.amount,
      date: DateTime.now(),
      note: preset.title,
      tags: matchingTags,
      createdAt: DateTime.now(),
    );

    // Save optimistically via repository
    await _ref.read(expenseRepositoryProvider).insert(expense);
    _ref.read(expenseDataVersionProvider.notifier).state++;
    _ref.invalidate(monthlyExpensesProvider);
    _ref.invalidate(allExpensesProvider);
  }
}
