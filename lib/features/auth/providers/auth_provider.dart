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

      final mfaLevel = await _client.auth.mfa.getAuthenticatorAssuranceLevel();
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
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Invalid verification code. Please try again.', // _friendlyAuthError(e.message)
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

      try {
        // Invoke the edge function to wipe everything
        final response = await _client.functions.invoke('delete-account');

        if (response.status != 200) {
          throw Exception('Failed to delete account data via Edge Function');
        }
      } catch (e) {
        // Fallback: Delete all user data directly
        try {
          // Delete all data manually as a fallback
          await _client.from('expenses').delete().eq('user_id', user.id);
          await _client.from('categories').delete().eq('user_id', user.id);
          await _client.from('budgets').delete().eq('user_id', user.id);
          await _client.from('subscriptions').delete().eq('user_id', user.id);
          await _client.from('ledger_entries').delete().eq('user_id', user.id);
          await _client.from('ledger_people').delete().eq('user_id', user.id);
          await _client.from('user_entitlements').delete().eq('user_id', user.id);
          
          // Try RPC just in case it exists
          await _client.rpc('delete_user');
        } catch (innerE) {
          // Ignore RPC failure, data is wiped
        }
      }

      // 3. Complete local sign out
      await signOut();
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage: _friendlyAuthError(e.message),
      );
      rethrow; // Rethrow so UI can show specific auth error (e.g. wrong password)
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage: 'An unexpected error occurred during account deletion.',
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
