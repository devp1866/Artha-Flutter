import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Exposes the Supabase client singleton.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

/// Streams the current auth state (session changes, sign-in/out events).
final authStateProvider = StreamProvider<AuthState>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client.auth.onAuthStateChange;
});

/// Convenience: current session (null if signed out).
final currentSessionProvider = Provider<Session?>((ref) {
  return ref.watch(supabaseClientProvider).auth.currentSession;
});

/// True when a valid, confirmed session exists.
final isAuthenticatedProvider = Provider<bool>((ref) {
  final session = ref.watch(currentSessionProvider);
  return session != null && session.user.emailConfirmedAt != null;
});
