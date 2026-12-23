import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/rls_test_helpers.dart';

void main() {
  test('RLS anonymous data access is denied', () async {
    final config = await resolveRlsEnvConfig(File('.env'));
    if (config == null) {
      markTestSkipped(
        'Skipping live RLS test: .env with SUPABASE_URL and SUPABASE_ANON_KEY not found',
      );
      return;
    }

    final supabase = SupabaseClient(config.url, config.anonKey);

    try {
      final data = await supabase.from('expenses').select().limit(5);
      expect(
        data.length,
        0,
        reason: 'RLS must prevent unauthenticated users from reading expenses.',
      );
      debugPrint('RLS denied anonymous read (0 rows returned).');
    } on PostgrestException catch (e) {
      if (isRlsDenialException(e)) {
        debugPrint('RLS denied anonymous read with SQLSTATE 42501.');
        return;
      }
      rethrow;
    }
  });
}
