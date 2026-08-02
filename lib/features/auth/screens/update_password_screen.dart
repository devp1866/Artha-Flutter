import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/supabase/supabase_provider.dart';

class UpdatePasswordScreen extends ConsumerStatefulWidget {
  const UpdatePasswordScreen({super.key});

  @override
  ConsumerState<UpdatePasswordScreen> createState() => _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends ConsumerState<UpdatePasswordScreen> {
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    final password = _passwordCtrl.text.trim();
    final confirm = _confirmPasswordCtrl.text.trim();

    if (password.isEmpty || password.length < 6) {
      _showSnack('Password must be at least 6 characters.', isError: true);
      return;
    }
    if (password != confirm) {
      _showSnack('Passwords do not match.', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ref.read(supabaseClientProvider).auth.updateUser(
        UserAttributes(password: password),
      );
      if (mounted) {
        _showSnack('Password updated successfully!');
        context.go(AppRoutes.home);
      }
    } catch (e) {
      if (mounted) {
        _showSnack('Error updating password: $e', isError: true);
        setState(() => _isLoading = false);
      }
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? context.appColors.error : context.appColors.primaryContainer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Update Password')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.lock_reset_rounded, size: 64, color: context.appColors.primary),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Reset your password',
                textAlign: TextAlign.center,
                style: AppTextStyles.headlineLg(color: context.appColors.onSurface),
              ),
              const SizedBox(height: AppSpacing.xl),
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                decoration: const InputDecoration(labelText: 'New Password'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _confirmPasswordCtrl,
                obscureText: true,
                style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                decoration: const InputDecoration(labelText: 'Confirm Password'),
              ),
              const SizedBox(height: AppSpacing.xl),
              ElevatedButton(
                onPressed: _isLoading ? null : _updatePassword,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: context.appColors.primaryContainer,
                  foregroundColor: context.appColors.onPrimaryContainer,
                ),
                child: _isLoading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Update Password'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
