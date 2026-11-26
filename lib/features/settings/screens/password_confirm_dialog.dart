import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/supabase/supabase_provider.dart';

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
  bool _isLoading = false;
  String? _errorMsg;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final password = _passwordCtrl.text;
    if (password.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      final client = ref.read(supabaseClientProvider);
      final user = client.auth.currentUser;
      if (user?.email == null) {
        throw Exception('User email not found');
      }

      await client.auth.signInWithPassword(
        email: user!.email!,
        password: password,
      );

      if (mounted) {
        context.pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMsg = 'Incorrect password';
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
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => context.pop(false),
          child: Text('Cancel',
              style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
        ),
        ElevatedButton(
          onPressed: _isLoading || _passwordCtrl.text.isEmpty ? null : _verify,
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
