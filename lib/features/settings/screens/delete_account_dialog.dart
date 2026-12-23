import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';

class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _passwordCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  final _oauthConfirmCtrl = TextEditingController();

  bool _isDeleting = false;
  bool _confirmedIrreversible = false;
  bool _obscurePassword = true;
  bool _hasPasswordIdentity = true;
  bool _hasVerifiedTotp = false;
  String? _userEmail;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _detectAuthRequirements();
  }

  Future<void> _detectAuthRequirements() async {
    final client = ref.read(supabaseClientProvider);
    final user = client.auth.currentUser;
    _userEmail = user?.email;

    final rawProviders = user?.appMetadata['providers'];
    final providers = rawProviders is List
        ? rawProviders.map((e) => e.toString().toLowerCase()).toSet()
        : <String>{};
    final identityProviders = (user?.identities ?? const [])
        .map((id) => id.provider.toLowerCase())
        .toSet();
    final allProviders = {...providers, ...identityProviders};

    final hasEmail =
        allProviders.isEmpty || allProviders.contains('email');

    bool hasTotp = false;
    try {
      final factors = await client.auth.mfa.listFactors();
      hasTotp = factors.totp.any((f) => f.status.name == 'verified');
    } catch (e, st) {
      reportNonFatal(e, st, 'delete_account.list_mfa_factors');
    }

    if (mounted) {
      setState(() {
        _hasPasswordIdentity = hasEmail;
        _hasVerifiedTotp = hasTotp;
      });
    }
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _totpCtrl.dispose();
    _oauthConfirmCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit {
    if (!_confirmedIrreversible || _isDeleting) return false;
    if (_hasPasswordIdentity) {
      if (_passwordCtrl.text.isEmpty) return false;
      if (_hasVerifiedTotp && _totpCtrl.text.trim().length != 6) return false;
      return true;
    }
    return _oauthConfirmCtrl.text.trim().toUpperCase() == 'DELETE';
  }

  Future<void> _handleDelete() async {
    if (!_canSubmit) return;

    setState(() {
      _isDeleting = true;
      _errorMsg = null;
    });

    try {
      final authNotifier = ref.read(authProvider.notifier);

      if (_hasPasswordIdentity) {
        // Real password (+ TOTP if enrolled) re-authentication check
        await authNotifier.reauthenticateWithPassword(
          password: _passwordCtrl.text,
          totpCode: _hasVerifiedTotp ? _totpCtrl.text.trim() : null,
        );
      } else {
        // OAuth-only user: enforce local biometric/device PIN verification if supported
        try {
          final localAuth = LocalAuthentication();
          final supported = await localAuth.isDeviceSupported();
          if (supported) {
            final verified = await localAuth.authenticate(
              localizedReason:
                  'Verify your device identity before permanently deleting your Artha account',
              options: const AuthenticationOptions(biometricOnly: false),
            );
            if (!verified) {
              throw Exception('Device verification cancelled.');
            }
          }
        } catch (e) {
          if (e.toString().contains('cancelled')) {
            rethrow;
          }
        }
      }

      await authNotifier.deleteAccount();

      if (mounted) {
        context.pop();
        context.go(AppRoutes.login);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Account permanently deleted.'),
            backgroundColor: context.appColors.primaryContainer,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          final raw = e.toString().replaceFirst('AuthException(message: ', '');
          if (raw.toLowerCase().contains('invalid login credentials')) {
            _errorMsg = 'Incorrect password. Please try again.';
          } else {
            _errorMsg = ref.read(authProvider).errorMessage ??
                e.toString().replaceFirst('Exception: ', '');
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return AlertDialog(
      backgroundColor: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      scrollable: true,
      title: Text(
        'Delete Account',
        style: AppTextStyles.titleMd(color: colors.error),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This action is permanent and cannot be undone.',
            style: AppTextStyles.bodyLg(color: colors.onSurface)
                .copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'All cloud records, recurring schedules, subscriptions, ledger entries, and local offline caches will be permanently wiped.',
            style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.sm),
          GestureDetector(
            onTap: () => launchUrl(
              Uri.parse('https://artha-website-devkumar.vercel.app/support'),
            ),
            child: Text(
              'Need help instead? Contact Support.',
              style: AppTextStyles.bodySm(color: colors.primary).copyWith(
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_hasPasswordIdentity) ...[
            Text(
              _userEmail != null
                  ? 'Verify password for $_userEmail'
                  : 'Verify your account password:',
              style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              autofocus: true,
              onChanged: (_) => setState(() => _errorMsg = null),
              style: AppTextStyles.bodyLg(color: colors.onSurface),
              decoration: InputDecoration(
                labelText: 'Account Password',
                filled: true,
                fillColor: colors.surfaceContainerLowest,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
                border: OutlineInputBorder(
                  borderRadius: AppRadius.smAll,
                  borderSide: BorderSide(color: colors.cardBorder),
                ),
              ),
            ),
            if (_hasVerifiedTotp) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _totpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                onChanged: (_) => setState(() => _errorMsg = null),
                style: AppTextStyles.bodyLg(color: colors.onSurface),
                decoration: InputDecoration(
                  labelText: '6-digit 2FA Code',
                  counterText: '',
                  filled: true,
                  fillColor: colors.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.smAll,
                    borderSide: BorderSide(color: colors.cardBorder),
                  ),
                ),
              ),
            ],
          ] else ...[
            Text(
              'Signed in via social provider (${_userEmail ?? 'OAuth'}). Type DELETE and verify your device lock to confirm:',
              style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _oauthConfirmCtrl,
              autofocus: true,
              onChanged: (_) => setState(() => _errorMsg = null),
              style: AppTextStyles.bodyLg(color: colors.onSurface),
              decoration: InputDecoration(
                hintText: 'Type DELETE',
                filled: true,
                fillColor: colors.surfaceContainerLowest,
                border: OutlineInputBorder(
                  borderRadius: AppRadius.smAll,
                  borderSide: BorderSide(color: colors.cardBorder),
                ),
              ),
            ),
          ],
          if (_errorMsg != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _errorMsg!,
              style: AppTextStyles.bodySm(color: colors.error),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          CheckboxListTile(
            value: _confirmedIrreversible,
            onChanged: _isDeleting
                ? null
                : (val) =>
                    setState(() => _confirmedIrreversible = val ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: Text(
              'I understand this permanently deletes all my financial data.',
              style: AppTextStyles.bodySm(color: colors.onSurface),
            ),
          ),
        ],
      ),
      actions: [
        if (_isDeleting)
          const Padding(
            padding: EdgeInsets.only(right: AppSpacing.md),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: _canSubmit ? _handleDelete : null,
            child: Text(
              'Delete Permanently',
              style: AppTextStyles.bodyLg(
                color: _canSubmit
                    ? colors.error
                    : colors.onSurfaceVariant.withValues(alpha: 0.45),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
