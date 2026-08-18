import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum FeatureKey {
  pdfReport,
  geminiInsights,
  personalLedger,
}

class EntitlementService {
  static final EntitlementService _instance = EntitlementService._internal();
  factory EntitlementService() => _instance;
  EntitlementService._internal();

  bool _monetizationEnabled = false;

  Future<void> init(SupabaseClient client) async {
    try {
      final rows = await client.from('app_config').select('monetization_enabled').limit(1);
      if (rows.isNotEmpty) {
        _monetizationEnabled = rows.first['monetization_enabled'] as bool;
      }
    } catch (e) {
      // In case the table isn't created yet or network fails, default to false (open access)
      _monetizationEnabled = false;
    }
  }

  bool hasAccess(FeatureKey key) {
    // Scaffold: if monetization is off, everyone has access
    if (!_monetizationEnabled) return true;

    // Future: Check user_entitlements tier logic here
    return true;
  }
}

final entitlementServiceProvider = Provider<EntitlementService>((ref) {
  return EntitlementService();
});
