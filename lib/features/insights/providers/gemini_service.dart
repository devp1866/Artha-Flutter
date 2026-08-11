import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/theme_provider.dart';
import 'insight_computation_service.dart';
import 'insight_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../models/insight_data.dart';

// =============================================================================
// Providers
// =============================================================================

final geminiServiceProvider = Provider<GeminiService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return GeminiService(prefs);
});

final geminiTipProvider = FutureProvider.autoDispose.family<List<String>, DateTime>((ref, month) async {
  final user = ref.watch(supabaseClientProvider).auth.currentUser;
  if (user == null) return ["Please sign in to see insights."];

  final insightData = await ref.watch(insightComputationServiceProvider).computeInsights(
    userId: user.id, 
    month: month,
  );

  final service = ref.watch(geminiServiceProvider);
  final cats = ref.watch(categoryProvider);

  String topCatName = 'General';
  if (insightData.spendingPatterns.mostFrequentCategoryId != null) {
    topCatName = ref.watch(categoryProvider.notifier).byId(insightData.spendingPatterns.mostFrequentCategoryId!).name;
  }
  
  final dowNames = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  final dowName = dowNames[insightData.spendingPatterns.highestSpendingDayOfWeek];

  final budgetAdherence = insightData.healthBreakdown.budgetAdherence;
  final estimatedOver = budgetAdherence < 100 ? 1 : 0; 

  final aiTip = await service.getInsightTip(
    userId: user.id,
    month: month,
    healthScore: insightData.healthScore,
    topCategoryName: topCatName,
    overBudgetCategories: estimatedOver, 
    highestSpendDay: dowName,
  );

  final localTips = service.getLocalTips(insightData, topCatName);
  
  final combined = <String>[];
  if (aiTip != null) {
    combined.add(aiTip);
  }
  combined.addAll(localTips);

  return combined.take(3).toList();
});

class GeminiService {
  final SharedPreferences _prefs;
  final String _apiKey;

  GeminiService(this._prefs) : _apiKey = dotenv.env['GEMINI_API_KEY'] ?? '';

  Future<String?> getInsightTip({
    required String userId,
    required DateTime month,
    required int healthScore,
    required String? topCategoryName,
    required int overBudgetCategories,
    required String highestSpendDay,
    bool forceRefresh = false,
  }) async {
    final cacheKey = 'gemini_tip_${userId}_${month.year}_${month.month}';

    if (!forceRefresh) {
      final cached = _prefs.getString(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        return cached;
      }
    }

    if (_apiKey.isEmpty) return null;

    final prompt = 'Personal finance coach for an Indian user. Give ONE short actionable tip (max 85 chars, plain text only, no emojis): \n'
        'Top spend: $topCategoryName \n'
        'Health score: $healthScore/100 \n'
        'Over budget: ${overBudgetCategories > 0 ? 'yes' : 'none'} \n'
        'High spend day: $highestSpendDay';

    try {
      final client = HttpClient();
      final url = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=$_apiKey');
      
      final request = await client.postUrl(url);
      request.headers.contentType = ContentType.json;
      
      final payload = {
        "contents": [
          {
            "parts": [
              {"text": prompt}
            ]
          }
        ],
        "generationConfig": {
          "maxOutputTokens": 50,
          "temperature": 0.8,
        }
      };

      request.write(jsonEncode(payload));
      final response = await request.close();
      
      if (response.statusCode == 200) {
        final body = await response.transform(utf8.decoder).join();
        final json = jsonDecode(body);
        
        final candidates = json['candidates'] as List?;
        if (candidates != null && candidates.isNotEmpty) {
          final parts = candidates[0]['content']['parts'] as List?;
          if (parts != null && parts.isNotEmpty) {
            var text = parts[0]['text'] as String;
            text = text.replaceAll('\n', ' ').trim();
            if (text.length > 10 && text.length <= 100) {
              await _prefs.setString(cacheKey, text);
              client.close();
              return text;
            }
          }
        }
      }
      
      client.close();
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<void> clearCache(String userId, DateTime month) async {
    final cacheKey = 'gemini_tip_${userId}_${month.year}_${month.month}';
    await _prefs.remove(cacheKey);
  }

  List<String> getLocalTips(InsightData data, String topCategoryName) {
    final tips = <String>[];

    if (data.healthBreakdown.budgetAdherence < 100) {
      tips.add("You have over-budget categories — reduce next month");
    } else if (topCategoryName != 'General' && data.spendingPatterns.averageExpenseAmount > 0) {
      tips.add("$topCategoryName is your top spend — worth reviewing");
    }

    // projectedVsAvgPercent equivalent logic
    final monthlyProjected = data.forecast.projectedMonthTotal;
    final avgMonthly = data.forecast.trailing3MonthAverageDailyRate * 30;
    if (avgMonthly > 0 && monthlyProjected > avgMonthly * 1.15) {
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
}
