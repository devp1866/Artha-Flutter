import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';

class TotpEnrollScreen extends ConsumerStatefulWidget {
  const TotpEnrollScreen({super.key});

  @override
  ConsumerState<TotpEnrollScreen> createState() => _TotpEnrollScreenState();
}

class _TotpEnrollScreenState extends ConsumerState<TotpEnrollScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;
  AuthMfaEnrollResponse? _enrollResponse;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startEnrollment();
  }

  Future<void> _startEnrollment() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final client = ref.read(supabaseClientProvider);
      final res = await client.auth.mfa.enroll(factorType: FactorType.totp);
      setState(() {
        _enrollResponse = res;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to generate 2FA secret: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _verifyAndEnable() async {
    final code = _codeController.text.trim();
    if (code.length < 6 || _enrollResponse == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final client = ref.read(supabaseClientProvider);
      final challenge = await client.auth.mfa.challenge(factorId: _enrollResponse!.id);
      
      final verifyRes = await client.auth.mfa.verify(
        factorId: _enrollResponse!.id, 
        challengeId: challenge.id, 
        code: code
      );
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Two-Factor Authentication enabled successfully!'),
            backgroundColor: context.appColors.primary,
          ),
        );
        context.pop(true);
      }
    } catch (e) {
      setState(() {
        _error = 'Invalid code. Please try again.';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _copySecret() {
    if (_enrollResponse == null) return;
    
    // Extract the raw secret from the otpauth:// URI provided by Supabase
    // Supabase returns an svg string in totp.qrCode, but also totp.secret (as of latest supabase_flutter)
    // Wait, the API returns totp.secret. Let's see if we can parse it from URI if secret is missing.
    final uriStr = _enrollResponse!.totp.uri;
    final uri = Uri.parse(uriStr);
    final secret = uri.queryParameters['secret'] ?? _enrollResponse!.totp.secret;

    Clipboard.setData(ClipboardData(text: secret));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Setup key copied to clipboard')),
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appColors.background,
      appBar: AppBar(
        title: const Text('Setup 2FA'),
        centerTitle: true,
      ),
      body: _isLoading && _enrollResponse == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null)
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      margin: const EdgeInsets.bottom(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: context.appColors.errorContainer,
                        borderRadius: AppRadius.mdAll,
                      ),
                      child: Text(
                        _error!,
                        style: AppTextStyles.bodySm(color: context.appColors.onErrorContainer),
                      ),
                    ),
                  
                  if (_enrollResponse != null) ...[
                    Text(
                      '1. Scan the QR code',
                      style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Open your authenticator app and scan this QR code.',
                      style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: AppRadius.mdAll,
                        ),
                        child: QrImageView(
                          data: _enrollResponse!.totp.uri,
                          version: QrVersions.auto,
                          size: 200.0,
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: AppSpacing.lg),
                    
                    Text(
                      'Or enter the key manually',
                      style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: _copySecret,
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Copy Setup Key'),
                    ),
                    
                    const SizedBox(height: 32),
                    
                    Text(
                      '2. Enter the verification code',
                      style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _codeController,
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
                          _verifyAndEnable();
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    
                    FilledButton(
                      onPressed: _isLoading ? null : _verifyAndEnable,
                      child: _isLoading 
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Verify & Enable'),
                    ),
                  ]
                ],
              ),
            ),
    );
  }
}
