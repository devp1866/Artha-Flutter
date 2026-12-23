import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/repositories/repository_interfaces.dart';
import '../models/insight_data.dart';

class InsightRepository implements IInsightRepository {
  final SupabaseClient _client;

  InsightRepository(this._client);

  /// Fetch insight data for a given month (YYYY-MM-01 format expected).
  @override
  Future<InsightData?> fetchInsight(String userId, DateTime month) async {
    final monthStr = "${month.year}-${month.month.toString().padLeft(2, '0')}-01";
    try {
      final response = await _client
          .from('insights_cache')
          .select()
          .eq('user_id', userId)
          .eq('month', monthStr)
          .maybeSingle();

      if (response != null) {
        return InsightData.fromMap(response);
      }
      return null;
    } catch (e) {
      // Return null on failure (e.g., table doesn't exist yet, or network issue)
      return null;
    }
  }

  /// Fetch insights for the last [count] months.
  @override
  Future<List<InsightData>> fetchRecentInsights(String userId, int count) async {
    final now = DateTime.now();
    final startMonth = DateTime(now.year, now.month - count + 1, 1);
    final startMonthStr = "${startMonth.year}-${startMonth.month.toString().padLeft(2, '0')}-01";

    try {
      final response = await _client
          .from('insights_cache')
          .select()
          .eq('user_id', userId)
          .gte('month', startMonthStr)
          .order('month', ascending: true);

      return (response as List<dynamic>).map((row) => InsightData.fromMap(row)).toList();
    } catch (e) {
      return [];
    }
  }

  /// Upserts the given [InsightData] to the database.
  @override
  Future<void> upsertInsight(InsightData data) async {
    await _client.from('insights_cache').upsert(
          data.toInsertMap(),
          onConflict: 'user_id,month',
        );
  }
}
