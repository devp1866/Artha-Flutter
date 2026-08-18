import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';

class TotpVerifyScreen extends ConsumerStatefulWidget {
  const TotpVerifyScreen({super.key});

  @override
  ConsumerState<TotpVerifyScreen> createState() => _TotpVerifyScreenState();
}

class _TotpVerifyScreenState extends ConsumerState<TotpVerifyScreen> {
  final _codeCtrl = TextEditingController();

  Future<void> _verify() async {
    final code = _codeCtrl.text.trim();
    if (code.length < 6) return;
    
    await ref.read(authProvider.notifier).verifyMfa(code);
    
    if (mounted) {
      final auth = ref.read(authProvider);
      if (auth.status == AuthStatus.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(auth.errorMessage ?? 'Verification failed.'),
            backgroundColor: context.appColors.errorContainer,
          ),
        );
      } else if (auth.status == AuthStatus.authenticated) {
        context.go(AppRoutes.home);
      }
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isLoading = auth.status == AuthStatus.loading;

    return Scaffold(
      backgroundColor: context.appColors.background,
      appBar: AppBar(
        title: const Text('Two-Factor Authentication'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.lock_clock_rounded, size: 64, color: context.appColors.primary),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Enter Verification Code',
                style: AppTextStyles.headlineLgMobile(color: context.appColors.onSurface),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Open your authenticator app and enter the 6-digit code.',
                style: AppTextStyles.bodyLg(color: context.appColors.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              TextField(
                controller: _codeCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: AppTextStyles.headlineLgMobile(color: context.appColors.onSurface),
                decoration: const InputDecoration(
                  hintText: '000000',
                  border: OutlineInputBorder(),
                ),
                maxLength: 6,
                onChanged: (v) {
                  if (v.length == 6) {
                    _verify();
                  }
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: isLoading ? null : _verify,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        'Verify Code',
                        style: AppTextStyles.titleMd(color: context.appColors.onPrimaryContainer),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
