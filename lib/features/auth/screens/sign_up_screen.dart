import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/router/app_router.dart';
import '../providers/auth_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _agreedToTerms = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _signUp() async {
    if (!_formKey.currentState!.validate()) return;

    await ref.read(authProvider.notifier).signUp(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
          data: {'consent_timestamp': DateTime.now().toUtc().toIso8601String()},
        );

    if (!mounted) return;
    final auth = ref.read(authProvider);

    if (auth.status == AuthStatus.emailUnconfirmed) {
      context.go(
        '${AppRoutes.emailConfirm}?email=${Uri.encodeComponent(auth.pendingEmail ?? _emailCtrl.text)}',
      );
    } else if (auth.status == AuthStatus.error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Sign up failed.'),
          backgroundColor: context.appColors.errorContainer,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isLoading = auth.status == AuthStatus.loading;

    return Scaffold(
      body: Stack(
        children: [
          // Animated atmospheric background radial glow
          Positioned.fill(
            child: _PulseBg(),
          ),

          // Fixed top bar (brand only — no nav on transactional screen)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(
                  color: context.appColors.surface.withValues(alpha: 0.70),
                  child: SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: 64,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.containerMobile,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_rounded,
                              color: context.appColors.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              'Artha',
                              style: AppTextStyles.headlineLgMobile(
                                color: context.appColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Main content
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.containerMobile,
                  80, // below the fixed header
                  AppSpacing.containerMobile,
                  AppSpacing.containerMobile,
                ),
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Heading
                        Text(
                          'Create Account',
                          style: Theme.of(context).textTheme.headlineLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Join Artha and take control of your wealth.',
                          style: Theme.of(context).textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.stackGap),

                        Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Email
                              _FloatingLabelField(
                                label: 'Email',
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                hintText: 'name@example.com',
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

                              // Password
                              _FloatingLabelField(
                                label: 'Password',
                                controller: _passwordCtrl,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.next,
                                hintText: '••••••••',
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    color: context.appColors.onSurfaceVariant,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                                validator: (v) {
                                  if (v == null || v.isEmpty) {
                                    return 'Password is required';
                                  }
                                  if (v.length < 6) {
                                    return 'Password must be at least 6 characters';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpacing.md),

                              // Confirm Password
                              _FloatingLabelField(
                                label: 'Confirm Password',
                                controller: _confirmCtrl,
                                obscureText: _obscureConfirm,
                                textInputAction: TextInputAction.done,
                                hintText: '••••••••',
                                onFieldSubmitted: (_) => _signUp(),
                                suffixIcon: IconButton(
                                  tooltip: _obscureConfirm ? 'Show password' : 'Hide password',
                                  icon: Icon(
                                    _obscureConfirm
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    color: context.appColors.onSurfaceVariant,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscureConfirm = !_obscureConfirm,
                                  ),
                                ),
                                validator: (v) {
                                  if (v == null || v.isEmpty) {
                                    return 'Please confirm your password';
                                  }
                                  if (v != _passwordCtrl.text) {
                                    return 'Passwords do not match';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpacing.md),

                              // Terms and Privacy Checkbox
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: Checkbox(
                                      value: _agreedToTerms,
                                      onChanged: (val) {
                                        setState(() => _agreedToTerms = val ?? false);
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: RichText(
                                      text: TextSpan(
                                        style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                                        children: [
                                          const TextSpan(text: 'I agree to the '),
                                          WidgetSpan(
                                            alignment: PlaceholderAlignment.baseline,
                                            baseline: TextBaseline.alphabetic,
                                            child: GestureDetector(
                                              onTap: () => launchUrl(Uri.parse('https://artha-website-devkumar.vercel.app/privacy')),
                                              child: Text(
                                                'Privacy Policy',
                                                style: AppTextStyles.bodySm(color: context.appColors.primary)
                                                    .copyWith(decoration: TextDecoration.underline),
                                              ),
                                            ),
                                          ),
                                          const TextSpan(text: ' and '),
                                          WidgetSpan(
                                            alignment: PlaceholderAlignment.baseline,
                                            baseline: TextBaseline.alphabetic,
                                            child: GestureDetector(
                                              onTap: () => launchUrl(Uri.parse('https://artha-website-devkumar.vercel.app/terms')),
                                              child: Text(
                                                'Terms of Service',
                                                style: AppTextStyles.bodySm(color: context.appColors.primary)
                                                    .copyWith(decoration: TextDecoration.underline),
                                              ),
                                            ),
                                          ),
                                          const TextSpan(text: '.'),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),

                              // Sign Up CTA
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: AppRadius.button,
                                  boxShadow: _agreedToTerms
                                      ? AppTheme.indigoGlowFor(context.appColors)
                                      : null,
                                ),
                                child: ElevatedButton(
                                  onPressed: (isLoading || !_agreedToTerms) ? null : _signUp,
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
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              'Sign Up',
                                              style: AppTextStyles.titleMd(),
                                            ),
                                            const SizedBox(width: AppSpacing.xs),
                                            const Icon(
                                              Icons.arrow_forward_rounded,
                                              size: 20,
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: AppSpacing.md),

                        // Login link
                        Center(
                          child: RichText(
                            text: TextSpan(
                              style: AppTextStyles.bodySm(
                                color: context.appColors.onSurfaceVariant,
                              ),
                              children: [
                                const TextSpan(text: 'Already have an account? '),
                                WidgetSpan(
                                  child: GestureDetector(
                                    onTap: () => context.go(AppRoutes.login),
                                    child: Text(
                                      'Login',
                                      style: AppTextStyles.bodySm(
                                        color: context.appColors.primary,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ),
                              ],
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
        ],
      ),
    );
  }
}

// Animated pulsing radial background glow
class _PulseBg extends StatefulWidget {
  @override
  State<_PulseBg> createState() => _PulseBgState();
}

class _PulseBgState extends State<_PulseBg>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<Alignment> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15),
    );
    _anim = AlignmentTween(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      if (_ctrl.isAnimating) _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) {
      return RepaintBoundary(
        child: Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topLeft,
              radius: 1.2,
              colors: [
                context.appColors.primaryContainer.withValues(alpha: 0.10),
                Colors.transparent,
              ],
            ),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _anim,
        builder: (_, __) {
          return Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: _anim.value,
                radius: 1.2,
                colors: [
                  context.appColors.primaryContainer.withValues(alpha: 0.10),
                  Colors.transparent,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// Floating label input field (matches Sign Up Stitch design)
class _FloatingLabelField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final String? hintText;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;
  final void Function(String)? onFieldSubmitted;

  const _FloatingLabelField({
    required this.label,
    required this.controller,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.hintText,
    this.suffixIcon,
    this.validator,
    this.onFieldSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      onFieldSubmitted: onFieldSubmitted,
      style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        suffixIcon: suffixIcon,
      ),
      validator: validator,
    );
  }
}
