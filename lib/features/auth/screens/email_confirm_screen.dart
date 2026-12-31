import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../providers/auth_provider.dart';

class EmailConfirmScreen extends ConsumerStatefulWidget {
  final String email;

  const EmailConfirmScreen({super.key, required this.email});

  @override
  ConsumerState<EmailConfirmScreen> createState() => _EmailConfirmScreenState();
}

class _EmailConfirmScreenState extends ConsumerState<EmailConfirmScreen>
    with WidgetsBindingObserver {
  bool _resendCooldown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// When the user returns to the app (from email link), check session.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkSession();
    }
  }

  Future<void> _checkSession() async {
    final client = ref.read(supabaseClientProvider);
    try {
      await client.auth.refreshSession();
    } catch (_) {
      // No active session yet — user hasn't confirmed email. Stay on this screen.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Email not confirmed yet. Please check your inbox.')),
        );
      }
      return;
    }

    if (!mounted) return;
    final session = client.auth.currentSession;
    if (session != null && session.user.emailConfirmedAt != null) {
      context.go(AppRoutes.home);
    }
  }

  Future<void> _resend() async {
    if (_resendCooldown) return;
    await ref
        .read(authProvider.notifier)
        .resendConfirmation(email: widget.email);

    if (!mounted) return;
    setState(() => _resendCooldown = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Confirmation email resent. Check your inbox.'),
      ),
    );

    // Simple 30-second cooldown to prevent spam
    Future.delayed(const Duration(seconds: 30), () {
      if (mounted) setState(() => _resendCooldown = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Also listen to auth state changes from Supabase deep links
    ref.listen(authStateProvider, (_, next) {
      next.whenData((authState) {
        final user = authState.session?.user;
        if (user != null && user.emailConfirmedAt != null) {
          context.go(AppRoutes.home);
        }
      });
    });

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.containerMobile),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Container(
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerLow,
                  borderRadius: AppRadius.lgAll,
                  border: Border.all(
                    color: context.appColors.outlineVariant.withValues(alpha: 0.30),
                  ),
                  boxShadow: AppTheme.authCardShadowFor(context.appColors),
                ),
                padding: const EdgeInsets.all(AppSpacing.stackGap),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Success icon
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: context.appColors.secondaryContainer.withValues(alpha: 0.20),
                        border: Border.all(
                          color: context.appColors.secondary,
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        Icons.mark_email_read_outlined,
                        color: context.appColors.secondary,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    Text(
                      'Verify your account',
                      style: Theme.of(context).textTheme.headlineLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        style: AppTextStyles.bodySm(
                          color: context.appColors.onSurfaceVariant,
                        ),
                        children: [
                          const TextSpan(
                            text:
                                "We've sent a verification link to\n",
                          ),
                          TextSpan(
                            text: widget.email,
                            style: AppTextStyles.dataMono(
                              color: context.appColors.primary,
                            ),
                          ),
                          const TextSpan(
                            text:
                                '\n\nPlease check your email and click the link to continue. You can return to the app afterwards.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.stackGap),

                    // Check session button (manual refresh)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _checkSession,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(
                          'I\'ve verified — continue',
                          style: AppTextStyles.titleMd(),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    // Resend link
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _resendCooldown ? null : _resend,
                        icon: const Icon(Icons.send_outlined, size: 18),
                        label: Text(
                          _resendCooldown ? 'Resend in 30s...' : 'Resend link',
                          style: AppTextStyles.labelCaps(),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    // Back to login
                    TextButton(
                      onPressed: () => context.go(AppRoutes.login),
                      child: Text(
                        'Back to Login',
                        style: AppTextStyles.labelCaps(
                          color: context.appColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
