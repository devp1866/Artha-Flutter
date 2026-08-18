import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

Future<void> main() async {
  await dotenv.load(fileName: '.env');
  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL'] ?? '',
    // ignore: deprecated_member_use
    anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
  );

  final client = Supabase.instance.client;
  final random = Random().nextInt(1000000);
  final email = 'test_trigger_$random@example.com';
  final password = 'Password123!';

  print('Signing up test user: $email');
  
  try {
    final res = await client.auth.signUp(email: email, password: password);
    final user = res.user;
    
    if (user != null) {
      print('Sign-up successful. User ID: ${user.id}');
      
      // Give the trigger a moment to process (though it should be synchronous in PG)
      await Future.delayed(const Duration(seconds: 1));
      
      print('Checking user_entitlements table...');
      final entitlements = await client
          .from('user_entitlements')
          .select()
          .eq('user_id', user.id);
          
      if (entitlements.isNotEmpty) {
        print('SUCCESS: Trigger fired successfully!');
        print('Entitlement record: ${entitlements.first}');
      } else {
        print('FAILURE: No entitlement record found for the new user.');
      }
    } else {
      print('Sign-up returned null user.');
    }
  } catch (e) {
    print('Error during test: $e');
  }
}
