import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../analytics/providers/budget_provider.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../subscriptions/providers/subscription_provider.dart';
import 'insight_computation_service.dart';
import 'insight_repository.dart';
import '../models/insight_data.dart';

// Provides the repository to access insights_cache
final insightRepositoryProvider = Provider<IInsightRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return InsightRepository(client);
});

// Provides the computation service
final insightComputationServiceProvider = Provider<InsightComputationService>((ref) {
  final insightRepo = ref.watch(insightRepositoryProvider);
  final expenseRepo = ref.watch(expenseRepositoryProvider);
  final budgetRepo = ref.watch(budgetRepositoryProvider);
  return InsightComputationService(insightRepo, expenseRepo, budgetRepo, ref.watch(subscriptionRepositoryProvider));
});

// Custom future provider to get the insight data and trigger gemini tip
final insightTipFutureProvider = FutureProvider.family.autoDispose<InsightData, DateTime>((ref, month) async {
  final user = ref.watch(supabaseClientProvider).auth.currentUser;
  if (user == null) throw Exception("User not logged in");
  
  final data = await ref.watch(insightComputationServiceProvider).computeInsights(
    userId: user.id,
    month: month,
  );
  return data;
});

// Provides recent insights for the trend chart
final recentInsightsFutureProvider = FutureProvider.family.autoDispose<List<InsightData>, int>((ref, months) async {
  final user = ref.watch(supabaseClientProvider).auth.currentUser;
  if (user == null) return [];
  final repo = ref.watch(insightRepositoryProvider);
  return await repo.fetchRecentInsights(user.id, months);
});

// Add trend duration provider
final trendDurationProvider = StateProvider<int>((ref) => 6);
