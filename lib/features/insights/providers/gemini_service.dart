import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/money.dart';
import '../../demo/demo_mode_service.dart';
import 'insight_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../models/insight_data.dart';

// =============================================================================
// Providers
// =============================================================================

final aiInsightsOptInProvider = StateProvider<bool>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return prefs.getBool('ai_insights_enabled') ?? false;
});

final geminiServiceProvider = Provider<GeminiService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final client = ref.watch(supabaseClientProvider);
  return GeminiService(prefs, client);
});

final geminiTipProvider = FutureProvider.autoDispose.family<List<String>, DateTime>((ref, month) async {
  if (ref.watch(demoModeActiveProvider)) return const [];
  final isOptedIn = ref.watch(aiInsightsOptInProvider);
  if (!isOptedIn) return const [];

  final user = ref.watch(supabaseClientProvider).auth.currentUser;
  if (user == null) return const ["Please sign in to see insights."];

  final insightData = await ref.watch(insightTipFutureProvider(month).future);
  final service = ref.watch(geminiServiceProvider);

  String topCatName = 'General';
  if (insightData.spendingPatterns.mostFrequentCategoryId != null) {
    topCatName = ref.watch(categoryProvider.notifier).byId(insightData.spendingPatterns.mostFrequentCategoryId!).name;
  }
  
  final dowNames = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  final dowName = dowNames[insightData.spendingPatterns.highestSpendingDayOfWeek];

  final budgetAdherence = insightData.healthBreakdown.budgetAdherence;
  final estimatedOver = budgetAdherence < 100 ? 1 : 0; 

  String? aiTip;
  if (isOptedIn) {
    aiTip = await service.getInsightTip(
      userId: user.id,
      month: month,
      healthScore: insightData.healthScore,
      topCategoryName: topCatName,
      overBudgetCategories: estimatedOver, 
      highestSpendDay: dowName,
      totalSpend: insightData.forecast.projectedMonthTotal,
    );
  }

  final localTips = service.getLocalTips(insightData, topCatName);
  
  final combined = <String>[];
  if (aiTip != null && aiTip.isNotEmpty) {
    combined.add(aiTip);
  }
  combined.addAll(localTips);

  return combined.take(3).toList();
});

class GeminiService {
  final SharedPreferences _prefs;
  final SupabaseClient _client;

  GeminiService(this._prefs, this._client);

  bool isOptedIn() => _prefs.getBool('ai_insights_enabled') ?? false;

  Future<void> setOptIn(bool value, {String? userId}) async {
    await _prefs.setBool('ai_insights_enabled', value);
    if (userId != null) {
      try {
        await _client.from('profiles').upsert({'id': userId, 'ai_insights_enabled': value});
      } catch (_) {
        // Non-blocking if table or profile doesn't exist yet
      }
    }
  }

  Future<String?> getInsightTip({
    required String userId,
    required DateTime month,
    required int healthScore,
    required String? topCategoryName,
    required int overBudgetCategories,
    required String highestSpendDay,
    Money? totalSpend,
    bool forceRefresh = false,
  }) async {
    final cacheKey = 'gemini_tip_${userId}_${month.year}_${month.month}';
    final lastFetchKey = 'gemini_last_fetch_$userId';

    final now = DateTime.now();
    final isFirstHalf = now.hour < 12;
    
    bool shouldFetch = forceRefresh;

    if (!forceRefresh) {
      final cached = _prefs.getString(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        return cached;
      } else {
        shouldFetch = true;
      }
    } else {
      // Force refresh requested, enforce half-day rate limits
      final lastFetchStr = _prefs.getString(lastFetchKey);
      if (lastFetchStr != null) {
        final lastFetch = DateTime.tryParse(lastFetchStr);
        if (lastFetch != null) {
          final wasFirstHalf = lastFetch.hour < 12;
          if (lastFetch.year == now.year && lastFetch.month == now.month && lastFetch.day == now.day) {
            if (isFirstHalf == wasFirstHalf) {
              shouldFetch = false;
              final cached = _prefs.getString(cacheKey);
              if (cached != null && cached.isNotEmpty) return cached;
            }
          }
        }
      }
    }

    if (!shouldFetch) {
      final cached = _prefs.getString(cacheKey);
      if (cached != null && cached.isNotEmpty) return cached;
    }

    // Call Supabase Edge Function: generate-insights
    // Sends aggregated metrics ONLY. API Key is kept server-side in Supabase Secrets.
    try {
      final response = await _client.functions.invoke(
        'generate-insights',
        body: {
          'healthScore': healthScore,
          'topCategoryName': topCategoryName,
          'overBudgetCategories': overBudgetCategories,
          'highestSpendDay': highestSpendDay,
          'totalSpend': totalSpend?.toChartDouble(),
        },
      );

      if (response.status == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final tip = data['tip'] as String?;
        if (tip != null && tip.trim().isNotEmpty) {
          final cleaned = tip.replaceAll('\n', ' ').trim();
          await _prefs.setString(cacheKey, cleaned);
          await _prefs.setString(lastFetchKey, now.toIso8601String());
          return cleaned;
        }
      }
    } catch (_) {
      // Fallback gracefully to cache if available
      final cached = _prefs.getString(cacheKey);
      if (cached != null && cached.isNotEmpty) return cached;
    }

    return null;
  }

  Future<void> clearCache(String userId, DateTime month) async {
    final cacheKey = 'gemini_tip_${userId}_${month.year}_${month.month}';
    await _prefs.remove(cacheKey);
  }

  List<String> getLocalTips(InsightData data, String topCategoryName) {
    final tips = <String>[];

    if (data.healthBreakdown.budgetAdherence < 100) {
      tips.add("You have over-budget categories — reduce next month");
    } else if (topCategoryName != 'General' && data.spendingPatterns.averageExpenseAmount.isPositive) {
      tips.add("$topCategoryName is your top spend — worth reviewing");
    }

    final monthlyProjected = data.forecast.projectedMonthTotal;
    final avgMonthly = data.forecast.trailing3MonthAverageDailyRate.multiplyByInt(30);
    if (avgMonthly.isPositive && monthlyProjected > avgMonthly.multiplyByRatio(1.15)) {
      tips.add("Tracking >15% above your 3-month average — slow down spending");
    } else if (data.spendingPatterns.highestSpendingDayOfWeek > 0 && data.spendingPatterns.highestSpendingDayOfWeek <= 7) {
      final dowNames = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      tips.add("You spend most on ${dowNames[data.spendingPatterns.highestSpendingDayOfWeek]}s — plan smaller expenses for that day");
    }

    if (data.healthScore >= 80) {
      tips.add("Excellent score! Consider moving surplus to a savings goal this month");
    } else if (data.healthScore < 55) {
      tips.add("Set a budget for your top 2 categories to lift your health score");
    } else {
      tips.add("Logging every day boosts your consistency score");
    }

    return tips;
  }

  /// Sends ONLY anonymized aggregate metrics + sanitized question to the
  /// generate-insights Edge Function (`mode: 'ask_artha'`). Returns `null` on
  /// any offline/network/timeout error so callers fall back seamlessly to
  /// deterministic on-device answers.
  Future<String?> askArthaCommentary({
    required String question,
    required String deterministicAnswer,
    required Map<String, dynamic> metrics,
  }) async {
    if (!isOptedIn()) return null;
    if (_client.auth.currentUser == null) return null;

    try {
      final response = await _client.functions
          .invoke(
            'generate-insights',
            body: {
              'mode': 'ask_artha',
              'question': question.trim(),
              'deterministicAnswer': deterministicAnswer,
              'metrics': metrics,
            },
          )
          .timeout(const Duration(seconds: 8));

      if (response.status == 200 && response.data != null) {
        final data = Map<String, dynamic>.from(response.data as Map);
        final answer = (data['answer'] as String?)?.trim();
        if (answer != null && answer.isNotEmpty) {
          return answer;
        }
      }
    } catch (_) {
      // Deterministic on-device answer guarantees uninterrupted fallback.
    }
    return null;
  }
}
