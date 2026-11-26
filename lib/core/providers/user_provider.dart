import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/theme_provider.dart';

/// Resolves a clean greeting display name prioritizing the user's explicit
/// profile name, falling back to a cleaned email local-part if unset.
String? resolveGreetingName({String? userName, String? email}) {
  final trimmedName = userName?.trim();
  if (trimmedName != null && trimmedName.isNotEmpty) {
    final firstWord = trimmedName.split(RegExp(r'\s+')).first;
    return '${firstWord[0].toUpperCase()}${firstWord.substring(1)}';
  }

  if (email != null && email.isNotEmpty) {
    final localPart = email.split('@').first;
    final cleanName = localPart.replaceAll(RegExp(r'[0-9._-]'), '');
    if (cleanName.isNotEmpty) {
      return '${cleanName[0].toUpperCase()}${cleanName.substring(1).toLowerCase()}';
    }
  }
  return null;
}

/// Resolves the single-character initial for the Profile avatar tab.
String resolveAvatarInitial({String? userName, String? email}) {
  final trimmedName = userName?.trim();
  if (trimmedName != null && trimmedName.isNotEmpty) {
    return trimmedName[0].toUpperCase();
  }
  final trimmedEmail = email?.trim();
  if (trimmedEmail != null && trimmedEmail.isNotEmpty) {
    return trimmedEmail[0].toUpperCase();
  }
  return 'A';
}

/// User's display name stored during onboarding or edited in Settings.
final displayNameProvider = StateProvider<String?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final raw = prefs.getString('user_name')?.trim();
  return (raw == null || raw.isEmpty) ? null : raw;
});

/// Updates the stored display name and notifies watchers immediately.
Future<void> updateUserDisplayName(WidgetRef ref, String name) async {
  final trimmed = name.trim();
  final prefs = ref.read(sharedPreferencesProvider);
  if (trimmed.isEmpty) {
    await prefs.remove('user_name');
    ref.read(displayNameProvider.notifier).state = null;
  } else {
    await prefs.setString('user_name', trimmed);
    ref.read(displayNameProvider.notifier).state = trimmed;
  }
  ref.invalidate(userNameProvider);
}

/// User's display name FutureProvider (retained for async consumers).
final userNameProvider = FutureProvider<String?>((ref) async {
  final syncName = ref.watch(displayNameProvider);
  if (syncName != null) return syncName;
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('user_name')?.trim();
  return (raw == null || raw.isEmpty) ? null : raw;
});

/// Current authenticated user's email.
final userEmailProvider = Provider<String?>((ref) {
  return Supabase.instance.client.auth.currentUser?.email;
});
