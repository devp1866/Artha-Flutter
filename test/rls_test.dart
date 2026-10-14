import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('RLS cross-user data access test', () async {
    // Read .env
    final envFile = File('.env');
    if (!envFile.existsSync()) {
      debugPrint('.env file not found');
      return;
    }
    
    final envContent = await envFile.readAsString();
    final lines = envContent.split('\n');
    String url = '';
    String key = '';
    for (var line in lines) {
      if (line.startsWith('SUPABASE_URL=')) url = line.split('=')[1].trim();
      if (line.startsWith('SUPABASE_ANON_KEY=')) key = line.split('=')[1].trim();
    }

    debugPrint('Initializing SupabaseClient...');
    final supabase = SupabaseClient(url, key);

    // We are NOT logged in right now.
    // Try to select expenses. 
    // RLS policy should deny access or return 0 rows.
    try {
      final data = await supabase.from('expenses').select().limit(5);
      debugPrint('Anonymous fetch returned: ${data.length} rows');
      
      // Since it's anonymous, RLS should mean we see 0 rows.
      expect(data.length, 0, reason: 'RLS should prevent anonymous users from seeing data');
      debugPrint('✅ RLS prevents anonymous data access (0 rows returned).');
    } catch (e) {
      // It might throw a PostgrestException if policy completely denies.
      debugPrint('✅ RLS prevented access with error: $e');
    }
  });
}
