import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../auth/providers/auth_provider.dart';

class PasswordConfirmDialog extends ConsumerStatefulWidget {
  final String description;

  const PasswordConfirmDialog({
    super.key,
    this.description =
        'Please enter your password to disable Two-Factor Authentication.',
  });

  @override
  ConsumerState<PasswordConfirmDialog> createState() =>
      _PasswordConfirmDialogState();
}

class _PasswordConfirmDialogState
    extends ConsumerState<PasswordConfirmDialog> {
  final _passwordCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  bool _isLoading = false;
  bool _requiresTotp = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _checkMfaRequirement();
  }

  Future<void> _checkMfaRequirement() async {
    try {
      final client = ref.read(supabaseClientProvider);
      final factors = await client.auth.mfa.listFactors();
      final hasVerifiedTotp =
          factors.totp.any((f) => f.status == FactorStatus.verified);
      if (mounted && hasVerifiedTotp) {
        setState(() => _requiresTotp = true);
      }
    } catch (_) {
      // Fallback: verify password only if factor check is unavailable offline.
    }
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _totpCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit {
    if (_isLoading || _passwordCtrl.text.isEmpty) return false;
    if (_requiresTotp && _totpCtrl.text.trim().length != 6) return false;
    return true;
  }

  Future<void> _verify() async {
    if (!_canSubmit) return;

    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      // Uses reauthenticateWithPassword so MFA-enrolled users remain at aal2
      // instead of silently downgrading to an aal1 session.
      await ref.read(authProvider.notifier).reauthenticateWithPassword(
            password: _passwordCtrl.text,
            totpCode: _requiresTotp ? _totpCtrl.text.trim() : null,
          );

      if (mounted) {
        context.pop(true);
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMsg = e.message.toLowerCase().contains('totp') ||
                  e.message.toLowerCase().contains('authenticator')
              ? 'Invalid 6-digit authenticator code'
              : 'Incorrect password';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMsg = _requiresTotp
              ? 'Verification failed. Check your password and 2FA code.'
              : 'Incorrect password';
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
      title: Text('Confirm Password',
          style: AppTextStyles.titleMd(color: colors.onSurface)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.description,
            style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _passwordCtrl,
            obscureText: true,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            style: AppTextStyles.bodyLg(color: colors.onSurface),
            decoration: InputDecoration(
              labelText: 'Password',
              filled: true,
              fillColor: colors.surfaceContainerLowest,
              errorText: _errorMsg,
              border: OutlineInputBorder(
                borderRadius: AppRadius.smAll,
                borderSide: BorderSide(color: colors.cardBorder),
              ),
            ),
          ),
          if (_requiresTotp) ...[
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _totpCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              onChanged: (_) => setState(() {}),
              style: AppTextStyles.dataMono(color: colors.onSurface),
              decoration: InputDecoration(
                labelText: '6-digit Authenticator Code',
                filled: true,
                fillColor: colors.surfaceContainerLowest,
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: AppRadius.smAll,
                  borderSide: BorderSide(color: colors.cardBorder),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => context.pop(false),
          child: Text('Cancel',
              style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
        ),
        ElevatedButton(
          onPressed: _canSubmit ? _verify : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.primaryContainer,
            foregroundColor: colors.onPrimaryContainer,
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Confirm'),
        ),
      ],
    );
  }
}
