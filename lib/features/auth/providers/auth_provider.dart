import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/services/widget_service.dart';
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

/// Executes the single server-side account deletion flow:
/// calls [invokeEdgeFunction], and only invokes [clearLocalCache] and
/// [signOutUser] when the server explicitly returns `200 { success: true }`.
Future<void> executeServerAccountDeletion({
  required Future<({int status, dynamic data})> Function() invokeEdgeFunction,
  required Future<void> Function() clearLocalCache,
  required Future<void> Function() signOutUser,
}) async {
  final response = await invokeEdgeFunction();
  final data = response.data;
  final ok =
      response.status == 200 && data is Map && data['success'] == true;

  if (!ok) {
    final code = data is Map ? data['code']?.toString() : null;
    final serverMsg = data is Map ? data['error']?.toString() : null;
    if (response.status == 403 && code == 'REAUTH_REQUIRED') {
      throw Exception(
        'For your security, please sign out, sign back in, and try deleting your account again.',
      );
    }
    throw Exception(
      serverMsg ??
          'Account deletion could not be completed on the server. Your data was kept safe.',
    );
  }

  await clearLocalCache();
  await signOutUser();
}

/// Executes explicit sign-out: clears local cache, blanks home-screen widgets,
/// and signs out the auth session in order.
Future<void> performExplicitSignOut({
  required Future<void> Function() clearLocalCache,
  required Future<void> Function() clearWidgets,
  required Future<void> Function() signOutSession,
}) async {
  await clearLocalCache();
  await clearWidgets();
  await signOutSession();
}

// =============================================================================
// Auth Notifier
// =============================================================================

class AuthNotifier extends StateNotifier<AuthState> {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;

  AuthNotifier(this._client, [this._cache]) : super(const AuthState());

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
  // Sign Out (clears local cache + home-screen widgets + auth session)
  // ---------------------------------------------------------------------------
  Future<void> signOut() async {
    final userId = _client.auth.currentUser?.id;
    await performExplicitSignOut(
      clearLocalCache: () async {
        if (userId != null) {
          await _cache?.clearUserCache(userId);
        }
      },
      clearWidgets: WidgetService.clearAll,
      signOutSession: _client.auth.signOut,
    );
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  // ---------------------------------------------------------------------------
  // Re-authenticate before sensitive actions (account deletion)
  // ---------------------------------------------------------------------------
  Future<void> reauthenticateWithPassword({
    required String password,
    String? totpCode,
  }) async {
    final user = _client.auth.currentUser;
    if (user?.email == null || user!.email!.isEmpty) {
      throw const AuthException('Email address unavailable for verification.');
    }

    await _client.auth.signInWithPassword(
      email: user.email!,
      password: password,
    );

    final factors = await _client.auth.mfa.listFactors();
    final verifiedTotp = factors.totp
        .where((f) => f.status == FactorStatus.verified)
        .toList();
    if (verifiedTotp.isNotEmpty) {
      final code = totpCode?.trim() ?? '';
      if (code.length != 6) {
        throw const AuthException('Enter your 6-digit 2FA authenticator code.');
      }
      final factorId = verifiedTotp.first.id;
      final challenge = await _client.auth.mfa.challenge(factorId: factorId);
      await _client.auth.mfa.verify(
        factorId: factorId,
        challengeId: challenge.id,
        code: code,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Delete Account (single server-side Edge Function path)
  // ---------------------------------------------------------------------------
  Future<void> deleteAccount() async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);

    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw Exception('User not signed in.');
      }

      final userId = user.id;

      // Only wipe local data and sign out AFTER the server confirms deletion.
      await executeServerAccountDeletion(
        invokeEdgeFunction: () async {
          final res = await _client.functions.invoke('delete-account');
          return (status: res.status, data: res.data);
        },
        clearLocalCache: () async => _cache?.clearUserCache(userId),
        signOutUser: signOut,
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['code']?.toString() : null;
      final serverMsg = details is Map ? details['error']?.toString() : null;
      final message = (e.status == 403 && code == 'REAUTH_REQUIRED')
          ? 'For your security, please sign out, sign back in, and try deleting your account again.'
          : (serverMsg ??
              'Account deletion failed on the server. Your data has not been removed.');
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage: message,
      );
      throw Exception(message);
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage: _friendlyAuthError(e.message),
      );
      rethrow;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage: msg.isNotEmpty
            ? msg
            : 'Account deletion failed. Your local data has been kept.',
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
  final cache = ref.watch(offlineCacheServiceProvider);
  return AuthNotifier(client, cache);
});

final mfaStatusProvider = FutureProvider.autoDispose<bool>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  final session = client.auth.currentSession;
  if (session == null) return false;
  
  final factors = await client.auth.mfa.listFactors();
  return factors.totp.any((f) => f.status == FactorStatus.verified);
});
