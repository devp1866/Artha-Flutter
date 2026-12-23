import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Parsed `.env` credentials for live RLS verification.
class RlsEnvConfig {
  final String url;
  final String anonKey;

  const RlsEnvConfig({
    required this.url,
    required this.anonKey,
  });
}

/// Loads Supabase credentials from [envFile] or returns `null` when missing,
/// incomplete, or populated only with `.env.example` placeholder values.
Future<RlsEnvConfig?> resolveRlsEnvConfig(File envFile) async {
  if (!envFile.existsSync()) return null;

  final lines = await envFile.readAsLines();
  String url = '';
  String key = '';
  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final idx = line.indexOf('=');
    if (idx <= 0) continue;
    final k = line.substring(0, idx).trim();
    final v = line.substring(idx + 1).trim();
    if (k == 'SUPABASE_URL') url = v;
    if (k == 'SUPABASE_ANON_KEY') key = v;
  }

  if (url.isEmpty || key.isEmpty) return null;
  final lowerUrl = url.toLowerCase();
  final lowerKey = key.toLowerCase();
  if (lowerUrl.contains('your-project') ||
      lowerUrl.contains('example.com') ||
      lowerKey.contains('your-anon-key') ||
      lowerKey.contains('placeholder')) {
    return null;
  }

  return RlsEnvConfig(url: url, anonKey: key);
}

/// Returns `true` only when [error] is an explicit Postgres RLS / privilege
/// denial (`42501`). Network, DNS, auth misconfiguration, and 5xx errors must
/// fail the test rather than silently passing.
bool isRlsDenialException(Object error) {
  return error is PostgrestException && error.code == '42501';
}
