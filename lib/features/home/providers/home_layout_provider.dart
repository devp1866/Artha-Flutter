import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum HomeSectionId {
  heroSummary,
  cashFlow,
  alerts,
  topCategories,
  quickPresets,
  recentActivity;

  String get title {
    switch (this) {
      case HomeSectionId.heroSummary:
        return 'Monthly Overview Card';
      case HomeSectionId.cashFlow:
        return 'Cash Flow & Safe to Spend';
      case HomeSectionId.alerts:
        return 'Due Bills & Reminders';
      case HomeSectionId.topCategories:
        return 'Top Spending Categories';
      case HomeSectionId.quickPresets:
        return 'Quick Presets';
      case HomeSectionId.recentActivity:
        return 'Recent Activity';
    }
  }

  String get subtitle {
    switch (this) {
      case HomeSectionId.heroSummary:
        return 'Rotating monthly spend, budget & burn-rate card';
      case HomeSectionId.cashFlow:
        return 'Monthly income, balance, savings rate & safe daily spend';
      case HomeSectionId.alerts:
        return 'Upcoming recurring bills & missed-day nudges';
      case HomeSectionId.topCategories:
        return 'Highest spend categories for the active month';
      case HomeSectionId.quickPresets:
        return '1-tap frequent expense templates';
      case HomeSectionId.recentActivity:
        return 'Latest transactions logged this month';
    }
  }
}

class HomeSectionConfig {
  final HomeSectionId id;
  final bool enabled;

  const HomeSectionConfig({
    required this.id,
    this.enabled = true,
  });

  HomeSectionConfig copyWith({bool? enabled}) =>
      HomeSectionConfig(id: id, enabled: enabled ?? this.enabled);

  Map<String, dynamic> toJson() => {
        'id': id.name,
        'enabled': enabled,
      };

  static HomeSectionConfig? fromJson(Map<String, dynamic> map) {
    final name = map['id'] as String?;
    final id = HomeSectionId.values.where((v) => v.name == name).firstOrNull;
    if (id == null) return null;
    return HomeSectionConfig(
      id: id,
      enabled: map['enabled'] as bool? ?? true,
    );
  }
}

class HomeLayoutConfig {
  final List<HomeSectionConfig> sections;

  const HomeLayoutConfig({required this.sections});

  /// Simpler default Home for new users: core cash flow, monthly overview, and
  /// recent activity on; advanced cards opt-in via Customize Home.
  factory HomeLayoutConfig.defaults() => const HomeLayoutConfig(
        sections: [
          HomeSectionConfig(id: HomeSectionId.heroSummary, enabled: true),
          HomeSectionConfig(id: HomeSectionId.cashFlow, enabled: true),
          HomeSectionConfig(id: HomeSectionId.recentActivity, enabled: true),
          HomeSectionConfig(id: HomeSectionId.alerts, enabled: false),
          HomeSectionConfig(id: HomeSectionId.topCategories, enabled: false),
          HomeSectionConfig(id: HomeSectionId.quickPresets, enabled: false),
        ],
      );

  bool isEnabled(HomeSectionId id) =>
      sections.where((s) => s.id == id).firstOrNull?.enabled ?? true;

  HomeLayoutConfig toggle(HomeSectionId id, bool enabled) {
    return HomeLayoutConfig(
      sections: [
        for (final s in sections)
          if (s.id == id) s.copyWith(enabled: enabled) else s,
      ],
    );
  }

  HomeLayoutConfig reorder(int oldIndex, int newIndex) {
    final updated = List<HomeSectionConfig>.from(sections);
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    if (oldIndex < 0 ||
        oldIndex >= updated.length ||
        newIndex < 0 ||
        newIndex >= updated.length) {
      return this;
    }
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);
    return HomeLayoutConfig(sections: updated);
  }

  String encodeJson() => jsonEncode(sections.map((s) => s.toJson()).toList());

  static HomeLayoutConfig decodeJson(String? raw) {
    if (raw == null || raw.isEmpty) return HomeLayoutConfig.defaults();
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final parsed = <HomeSectionConfig>[];
      final seen = <HomeSectionId>{};
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          final cfg = HomeSectionConfig.fromJson(item);
          if (cfg != null && seen.add(cfg.id)) {
            parsed.add(cfg);
          }
        }
      }
      // Append any new section IDs not present in old persisted config
      for (final id in HomeSectionId.values) {
        if (seen.add(id)) {
          parsed.add(HomeSectionConfig(id: id, enabled: true));
        }
      }
      return HomeLayoutConfig(sections: parsed);
    } catch (_) {
      return HomeLayoutConfig.defaults();
    }
  }
}

const _homeLayoutPrefKey = 'home_layout_config_v1';

class HomeLayoutNotifier extends StateNotifier<HomeLayoutConfig> {
  HomeLayoutNotifier() : super(HomeLayoutConfig.defaults()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_homeLayoutPrefKey);
    if (raw != null && mounted) {
      state = HomeLayoutConfig.decodeJson(raw);
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_homeLayoutPrefKey, state.encodeJson());
  }

  Future<void> toggleSection(HomeSectionId id, bool enabled) async {
    state = state.toggle(id, enabled);
    await _save();
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    state = state.reorder(oldIndex, newIndex);
    await _save();
  }

  Future<void> resetDefault() async {
    state = HomeLayoutConfig.defaults();
    await _save();
  }
}

final homeLayoutProvider =
    StateNotifierProvider<HomeLayoutNotifier, HomeLayoutConfig>((ref) {
  return HomeLayoutNotifier();
});
