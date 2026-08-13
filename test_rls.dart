import 'package:supabase/supabase.dart';
import 'dart:io';

void main() async {
  // Read .env from C:\PERSONAL\Working\Artha-Flutter\.env
  final envFile = File('C:\\PERSONAL\\Working\\Artha-Flutter\\.env');
  final envContent = await envFile.readAsString();
  final lines = envContent.split('\n');
  String url = '';
  String key = '';
  for (var line in lines) {
    if (line.startsWith('SUPABASE_URL=')) url = line.split('=')[1].trim();
    if (line.startsWith('SUPABASE_ANON_KEY=')) key = line.split('=')[1].trim();
  }

  final supabase = SupabaseClient(url, key);

  try {
    final data = await supabase.from('expenses').select().limit(5);
    print('SUCCESS: $data');
  } catch (e) {
    print('ERROR (Expected if RLS is tight): $e');
  }
}
