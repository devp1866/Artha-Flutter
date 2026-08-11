import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../analytics/providers/budget_provider.dart';
import '../../expenses/providers/expense_provider.dart';
import 'insight_computation_service.dart';
import 'insight_repository.dart';

// Provides the repository to access insights_cache
final insightRepositoryProvider = Provider<InsightRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return InsightRepository(client);
});

// Provides the computation service
final insightComputationServiceProvider = Provider<InsightComputationService>((ref) {
  final insightRepo = ref.watch(insightRepositoryProvider);
  final expenseRepo = ref.watch(expenseRepositoryProvider);
  final budgetRepo = ref.watch(budgetRepositoryProvider);
  return InsightComputationService(insightRepo, expenseRepo, budgetRepo);
});
