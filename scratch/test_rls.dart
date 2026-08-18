import 'package:supabase/supabase.dart';
import 'dart:io';

// Add the Supabase URL and Anon Key from the .env file
const supabaseUrl = 'https://jlppdesrwqljrytggifp.supabase.co';
const supabaseKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpscHBkZXNyd3FsanJ5dGdnaWZwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODM0MzMyNDgsImV4cCI6MjA5OTAwOTI0OH0.opyCbiP01phRwSWwfSSyIh0wQqDX26qUT8LgNA9x2iA';

void main() async {
  print('--- Supabase RLS Isolation Test ---');
  final client = SupabaseClient(
    supabaseUrl, 
    supabaseKey,
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  );

  // 1. Create User A
  print('Creating User A...');
  final authA = await client.auth.signUp(
    email: 'test_a_${DateTime.now().millisecondsSinceEpoch}@gmail.com',
    password: 'password123',
  );
  final userA = authA.user;
  if (userA == null) throw Exception('Failed to create User A');

  // 2. Create User B
  print('Creating User B...');
  final clientB = SupabaseClient(
    supabaseUrl, 
    supabaseKey,
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  );
  final authB = await clientB.auth.signUp(
    email: 'test_b_${DateTime.now().millisecondsSinceEpoch}@gmail.com',
    password: 'password123',
  );
  final userB = authB.user;
  if (userB == null) throw Exception('Failed to create User B');

  try {
    print('User A ID: ${userA.id}');
    print('User B ID: ${userB.id}');

    // 3. Insert Expense as User A (client is signed in as User A)
    print('Inserting expense as User A...');
    final insertRes = await client.from('expenses').insert({
      'user_id': userA.id,
      'amount': 100,
      'date': DateTime.now().toIso8601String(),
      'category_id': '00000000-0000-0000-0000-000000000000', // dummy uuid
    }).select().single();
    
    final expenseId = insertRes['id'];
    print('Expense inserted successfully with ID: $expenseId');

    // 4. Attempt to read Expense as User B
    print('Attempting to read all expenses as User B...');
    final bExpenses = await clientB.from('expenses').select();
    
    final found = bExpenses.any((e) => e['id'] == expenseId);
    if (found) {
      print('❌ RLS FAILURE: User B can see User A\'s expense!');
    } else {
      print('✅ RLS SUCCESS: User B cannot see User A\'s expense.');
    }

  } catch (e) {
    print('Test Error: $e');
  } finally {
    print('Cleaning up (NOTE: test users cannot delete themselves without service_role key)...');
    exit(0);
  }
}
