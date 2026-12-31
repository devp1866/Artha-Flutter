import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/motion/staggered_entrance.dart';
import '../../demo/demo_mode_service.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    await ref.read(authProvider.notifier).signIn(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );

    if (!mounted) return;
    final auth = ref.read(authProvider);

    if (auth.status == AuthStatus.emailUnconfirmed) {
      context.go(
        '${AppRoutes.emailConfirm}?email=${Uri.encodeComponent(auth.pendingEmail ?? _emailCtrl.text)}',
      );
    } else if (auth.status == AuthStatus.mfaRequired) {
      context.push('/totp-verify');
    } else if (auth.status == AuthStatus.error) {
      _showError(auth.errorMessage ?? 'Sign in failed.');
    }
    // If authenticated, go_router redirect handles navigation automatically.
  }

  Future<void> _sendPasswordReset() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _showError('Enter your email address first.');
      return;
    }
    await ref.read(authProvider.notifier).sendPasswordReset(email: email);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Password reset email sent to $email'),
        backgroundColor: context.appColors.surfaceContainerHighest,
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.appColors.errorContainer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isLoading = auth.status == AuthStatus.loading;

    return Scaffold(
      body: Stack(
        children: [
          // Atmospheric background glow (zero-blur RadialGradient)
          Positioned(
            top: -120,
            right: -120,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: Container(
                  width: 340,
                  height: 340,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        context.appColors.primaryContainer
                            .withValues(alpha: 0.14),
                        context.appColors.primaryContainer
                            .withValues(alpha: 0.05),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.5, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ),

          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.containerMobile),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Brand icon
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: context.appColors.surfaceContainerHigh,
                          borderRadius: AppRadius.mdAll,
                          border: Border.all(
                            color: context.appColors.outlineVariant.withValues(alpha: 0.50),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: context.appColors.primaryContainer.withValues(alpha: 0.05),
                              blurRadius: 24,
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.lock_rounded,
                          color: context.appColors.primary,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // Heading
                      Text(
                        'Welcome Back',
                        style: Theme.of(context).textTheme.headlineMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Securely manage your wealth.',
                        style: Theme.of(context).textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.stackGap),

                      // Card
                      StaggeredEntrance(
                        child: Container(
                          decoration: BoxDecoration(
                            color: context.appColors.surfaceContainer,
                            borderRadius: AppRadius.lgAll,
                            border: Border.all(
                              color: context.appColors.surfaceBright,
                            ),
                            boxShadow:
                                AppTheme.authCardShadowFor(context.appColors),
                          ),
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Email
                              const _FieldLabel(label: 'EMAIL ADDRESS'),
                              const SizedBox(height: AppSpacing.xs),
                              TextFormField(
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                style: AppTextStyles.bodyLg(
                                  color: context.appColors.onSurface,
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'name@example.com',
                                  prefixIcon: Icon(Icons.mail_outline_rounded),
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) {
                                    return 'Email is required';
                                  }
                                  if (!v.contains('@')) {
                                    return 'Enter a valid email';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpacing.md),

                              // Password header row
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const _FieldLabel(label: 'PASSWORD'),
                                  GestureDetector(
                                    onTap: _sendPasswordReset,
                                    child: Text(
                                      'Forgot password?',
                                      style: AppTextStyles.labelCaps(
                                        color: context.appColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              TextFormField(
                                controller: _passwordCtrl,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _signIn(),
                                style: AppTextStyles.bodyLg(
                                  color: context.appColors.onSurface,
                                ),
                                decoration: InputDecoration(
                                  hintText: '••••••••',
                                  prefixIcon:
                                      const Icon(Icons.key_rounded),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                    ),
                                    onPressed: () => setState(
                                      () => _obscurePassword = !_obscurePassword,
                                    ),
                                  ),
                                ),
                                validator: (v) {
                                  if (v == null || v.isEmpty) {
                                    return 'Password is required';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpacing.md),

                              // Sign In CTA
                              _GlowButton(
                                label: 'Sign In',
                                icon: Icons.arrow_forward_rounded,
                                isLoading: isLoading,
                                onPressed: _signIn,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              OutlinedButton.icon(
                                onPressed: isLoading
                                    ? null
                                    : () async {
                                        final demoDb =
                                            await DemoModeManager.openAndSeed();
                                        ref
                                            .read(demoLocalDbProvider.notifier)
                                            .state = demoDb;
                                        ref
                                            .read(
                                              demoModeActiveProvider.notifier,
                                            )
                                            .state = true;
                                        if (context.mounted) {
                                          context.go(AppRoutes.home);
                                        }
                                      },
                                icon: const Icon(
                                  Icons.science_outlined,
                                  size: 18,
                                ),
                                label: const Text('Try with sample data'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ),
                      const SizedBox(height: AppSpacing.stackGap),

                      // Sign up link
                      RichText(
                        text: TextSpan(
                          style: AppTextStyles.bodySm(
                            color: context.appColors.onSurfaceVariant,
                          ),
                          children: [
                            const TextSpan(text: 'New to Artha? '),
                            WidgetSpan(
                              child: GestureDetector(
                                onTap: () => context.go(AppRoutes.signUp),
                                child: Text(
                                  'Create an account',
                                  style: AppTextStyles.bodySm(
                                    color: context.appColors.primary,
                                  ).copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Shared small widgets (auth screen scope)
// =============================================================================

class _FieldLabel extends StatelessWidget {
  final String label;
  const _FieldLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
      ),
    );
  }
}

class _GlowButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final VoidCallback onPressed;

  const _GlowButton({
    required this.label,
    required this.icon,
    required this.isLoading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: AppRadius.button,
        boxShadow: AppTheme.indigoGlowFor(context.appColors),
      ),
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        child: isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.appColors.onPrimaryContainer,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(label, style: AppTextStyles.titleMd()),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(icon, size: 20),
                ],
              ),
      ),
    );
  }
}
