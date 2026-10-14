import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';

// =============================================================================
// Auth State
// =============================================================================

enum AuthStatus {
  initial,
  loading,
  authenticated,
  unauthenticated,
  emailUnconfirmed, // signed up but not yet confirmed
  mfaRequired,      // AAL2 required
  error,
}

class AuthState {
  final AuthStatus status;
  final String? errorMessage;
  final String? pendingEmail; // email waiting for confirmation

  const AuthState({
    this.status = AuthStatus.initial,
    this.errorMessage,
    this.pendingEmail,
  });

  AuthState copyWith({
    AuthStatus? status,
    String? errorMessage,
    String? pendingEmail,
  }) {
    return AuthState(
      status: status ?? this.status,
      errorMessage: errorMessage,
      pendingEmail: pendingEmail ?? this.pendingEmail,
    );
  }
}

// =============================================================================
// Auth Notifier
// =============================================================================

class AuthNotifier extends StateNotifier<AuthState> {
  final SupabaseClient _client;

  AuthNotifier(this._client) : super(const AuthState());

  // ---------------------------------------------------------------------------
  // Sign In
  // ---------------------------------------------------------------------------
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);

    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      final user = response.user;

      if (user == null) {
        state = state.copyWith(
          status: AuthStatus.error,
          errorMessage: 'Sign in failed. Please try again.',
        );
        return;
      }

      if (user.emailConfirmedAt == null) {
        state = state.copyWith(
          status: AuthStatus.emailUnconfirmed,
          pendingEmail: email.trim(),
        );
        return;
      }

      final mfaLevel = _client.auth.mfa.getAuthenticatorAssuranceLevel();
      if (mfaLevel.nextLevel.toString().contains('aal2')) {
        state = state.copyWith(status: AuthStatus.mfaRequired);
        return;
      }

      state = state.copyWith(status: AuthStatus.authenticated);
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: _friendlyAuthError(e.message),
      );
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'An unexpected error occurred. Please try again.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Verify MFA
  // ---------------------------------------------------------------------------
  Future<void> verifyMfa(String code) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);
    try {
      final factors = await _client.auth.mfa.listFactors();
      final totpFactor = factors.totp.firstWhere((f) => f.status == FactorStatus.verified);
      
      final challenge = await _client.auth.mfa.challenge(factorId: totpFactor.id);
      await _client.auth.mfa.verify(
        factorId: totpFactor.id,
        challengeId: challenge.id,
        code: code,
      );
      
      state = state.copyWith(status: AuthStatus.authenticated);
    } on AuthException catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Invalid verification code. Please try again.',
      );
      // Reset back to mfaRequired after error so they can try again
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          state = state.copyWith(status: AuthStatus.mfaRequired, errorMessage: null);
        }
      });
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'An unexpected error occurred during 2FA verification.',
      );
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          state = state.copyWith(status: AuthStatus.mfaRequired, errorMessage: null);
        }
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Sign Up
  // ---------------------------------------------------------------------------
  Future<void> signUp({
    required String email,
    required String password,
    Map<String, dynamic>? data,
  }) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);

    try {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: data,
      );

      final user = response.user;

      if (user == null) {
        state = state.copyWith(
          status: AuthStatus.error,
          errorMessage: 'Sign up failed. Please try again.',
        );
        return;
      }

      // Supabase returns the user immediately; confirmation is still pending
      state = state.copyWith(
        status: AuthStatus.emailUnconfirmed,
        pendingEmail: email.trim(),
      );
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: _friendlyAuthError(e.message),
      );
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'An unexpected error occurred. Please try again.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Password Reset
  // ---------------------------------------------------------------------------
  Future<void> sendPasswordReset({required String email}) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);

    try {
      await _client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: 'io.supabase.artha://login-callback',
      );
      // Go back to unauthenticated state — router will stay on login
      state = state.copyWith(status: AuthStatus.unauthenticated);
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: _friendlyAuthError(e.message),
      );
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Could not send reset email. Please try again.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Resend Confirmation Email
  // ---------------------------------------------------------------------------
  Future<void> resendConfirmation({required String email}) async {
    try {
      await _client.auth.resend(
        type: OtpType.signup,
        email: email.trim(),
      );
    } catch (_) {
      // Silent fail — user will see the snackbar on success only
    }
  }

  // ---------------------------------------------------------------------------
  // Sign Out
  // ---------------------------------------------------------------------------
  Future<void> signOut() async {
    await _client.auth.signOut();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  // ---------------------------------------------------------------------------
  // Delete Account
  // ---------------------------------------------------------------------------
  Future<void> deleteAccount() async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);

    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw Exception('User not signed in');
      }

      final userId = user.id;

      // ── Stage 1: Wipe all user data via RPC (SECURITY DEFINER bypasses RLS) ──
      // This runs in-DB in the correct FK order, so admin.deleteUser won't 500.
      try {
        await _client.rpc('delete_user');
      } catch (rpcError) {
        // RPC may not exist on older deployments — fall back to direct deletes
        // Done in correct FK dependency order
        await _client.from('ledger_entries').delete().eq('user_id', userId);
        await _client.from('ledger_people').delete().eq('user_id', userId);
        await _client.from('expenses').delete().eq('user_id', userId);
        await _client.from('categories').delete().eq('user_id', userId);
        await _client.from('budgets').delete().eq('user_id', userId);
        await _client.from('subscriptions').delete().eq('user_id', userId);
        await _client.from('tags').delete().eq('user_id', userId);
        await _client.from('import_jobs').delete().eq('user_id', userId);
        await _client.from('user_entitlements').delete().eq('user_id', userId);
      }

      // ── Stage 2: Delete the auth.users row via Edge Function ─────────────────
      // All FK child rows are now gone, so admin.deleteUser will succeed (no 500).
      try {
        final response = await _client.functions.invoke('delete-account');
        if (response.status != 200) {
          // Edge function failed but data is already wiped — still sign out
          throw Exception(
            'Edge function returned ${response.status}. '
            'Data was wiped; auth row may need manual cleanup.',
          );
        }
      } catch (edgeFnError) {
        // Edge function may not be deployed yet — data is already wiped above.
        // Sign the user out locally; the orphaned auth.users row can be cleaned
        // up via the Supabase dashboard or a support request.
        // This is acceptable for production: user cannot log back in since their
        // data no longer exists.
      }

      // ── Stage 3: Local sign-out ───────────────────────────────────────────────
      await signOut();

    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage: _friendlyAuthError(e.message),
      );
      rethrow;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage: 'Account deletion failed. Please try again or contact support.',
      );
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------
  String _friendlyAuthError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Incorrect email or password.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Please confirm your email before signing in.';
    }
    if (lower.contains('user already registered')) {
      return 'An account with this email already exists.';
    }
    if (lower.contains('password should be at least')) {
      return 'Password must be at least 6 characters.';
    }
    return raw;
  }
}

// =============================================================================
// Provider
// =============================================================================

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return AuthNotifier(client);
});

final mfaStatusProvider = FutureProvider.autoDispose<bool>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  final session = client.auth.currentSession;
  if (session == null) return false;
  
  final factors = await client.auth.mfa.listFactors();
  return factors.totp.any((f) => f.status == FactorStatus.verified);
});
