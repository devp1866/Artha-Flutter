import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import '../../../core/services/app_haptics.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/providers/biometric_provider.dart';
import '../../../core/services/entitlement_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/supabase/supabase_provider.dart';

import 'delete_account_dialog.dart';
import 'totp_enroll_screen.dart';
import 'password_confirm_dialog.dart';

import '../../../core/providers/auto_logout_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/currency_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/providers/user_provider.dart';
import '../../insights/providers/gemini_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final autoLogoutState = ref.watch(autoLogoutProvider);
    final mfaAsync = ref.watch(mfaStatusProvider);
    final userNameAsync = ref.watch(userNameProvider);
    final isAiOptedIn = ref.watch(aiInsightsOptInProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: 120, // Fix for bottom navigation overlap
        ),
        children: [
          _SectionCard(
            title: 'Account',
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.person_outline, color: context.appColors.primary),
                  title: Text(
                    userNameAsync.value ?? 'Unknown User',
                    style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                  ),
                  subtitle: Text(
                    Supabase.instance.client.auth.currentUser?.email ?? '',
                    style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                  ),
                  trailing: Icon(Icons.edit_outlined, size: 18, color: context.appColors.onSurfaceVariant),
                  onTap: () {
                    AppHaptics.lightImpact();
                    _showEditNameDialog(context, ref, userNameAsync.value ?? '');
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.security_rounded, color: context.appColors.primary),
                  title: Text('Two-Factor Auth (2FA)', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: mfaAsync.when(
                    data: (isMfaEnabled) => Switch(
                      value: isMfaEnabled,
                      activeTrackColor: context.appColors.primary,
                      onChanged: (val) async {
                        if (val) {
                          // Enable MFA
                          final result = await Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const TotpEnrollScreen()),
                          );
                          if (result == true) {
                            ref.invalidate(mfaStatusProvider);
                          }
                        } else {
                          // Disable MFA
                          final confirmed = await showDialog<bool>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => const PasswordConfirmDialog(),
                          );
                          
                          if (confirmed == true) {
                            final client = ref.read(supabaseClientProvider);
                            final factors = await client.auth.mfa.listFactors();
                            for (final factor in factors.totp) {
                              if (factor.status == FactorStatus.verified) {
                                await client.auth.mfa.unenroll(factor.id);
                              }
                            }
                            ref.invalidate(mfaStatusProvider);
                          } else {
                            // Reset switch if not confirmed by just invalidating
                            ref.invalidate(mfaStatusProvider);
                          }
                        }
                      },
                    ),
                    loading: () => const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    error: (_, __) => const Icon(Icons.error, color: Colors.red),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.logout, color: context.appColors.onSurfaceVariant),
                  title: Text('Sign Out', style: AppTextStyles.bodyLg(color: context.appColors.onSurfaceVariant)),
                  onTap: () {
                    AppHaptics.mediumImpact();
                    ref.read(authProvider.notifier).signOut();
                    context.go(AppRoutes.login);
                  },
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_forever_rounded, color: context.appColors.error),
                  title: Text('Delete Account', style: AppTextStyles.bodyLg(color: context.appColors.error)),
                  onTap: () {
                    AppHaptics.heavyImpact();
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (context) => const DeleteAccountDialog(),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionCard(
            title: 'Preferences',
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: context.appColors.primary.withValues(alpha: 0.12),
                    child: Text(
                      NumberFormat.simpleCurrency(name: ref.watch(currencyProvider)).currencySymbol,
                      style: AppTextStyles.bodyLg(color: context.appColors.primary),
                    ),
                  ),
                  title: Text('Currency', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  subtitle: Text(
                    'Currently: ${ref.watch(currencyProvider)} (${NumberFormat.simpleCurrency(name: ref.watch(currencyProvider)).currencySymbol})',
                    style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () {
                    AppHaptics.lightImpact();
                    showModalBottomSheet(
                      context: context,
                      builder: (ctx) => _CurrencyPickerSheet(
                        current: ref.watch(currencyProvider),
                        onSelect: (code) {
                          ref.read(currencyProvider.notifier).setCurrency(code);
                          Navigator.pop(ctx);
                        },
                      ),
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.dark_mode_outlined, color: context.appColors.primary),
                  title: Text('Theme', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: DropdownButton<ThemeMode>(
                    value: ref.watch(themeProvider),
                    items: const [
                      DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                      DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                      DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                    ],
                    onChanged: (mode) {
                      if (mode != null) {
                        AppHaptics.selectionClick();
                        ref.read(themeProvider.notifier).setThemeMode(mode);
                      }
                    },
                  ),
                ),
                if (ref.watch(themeProvider) != ThemeMode.light)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.contrast_rounded, color: context.appColors.primary),
                    title: Text('OLED Pitch Black', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    subtitle: Text('True deep blacks to save battery on Super Retina & AMOLED displays', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                    trailing: Switch(
                      value: ref.watch(oledModeProvider),
                      onChanged: (val) {
                        AppHaptics.selectionClick();
                        ref.read(oledModeProvider.notifier).setOled(val);
                      },
                      activeTrackColor: context.appColors.primary,
                    ),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.fingerprint_rounded, color: context.appColors.primary),
                  title: Text('App Lock', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  subtitle: Text('Require biometrics or device PIN to access Artha', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  trailing: Switch(
                    value: ref.watch(biometricEnabledProvider),
                    onChanged: (val) async {
                      AppHaptics.selectionClick();
                      if (val) {
                        try {
                          final auth = LocalAuthentication();
                          final supported = await auth.isDeviceSupported();
                          final canCheck = await auth.canCheckBiometrics;
                          if (!supported && !canCheck && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'No device PIN or biometrics found. App Lock will use your Artha password as fallback.',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        } catch (_) {}
                      }
                      await ref.read(biometricEnabledProvider.notifier).toggle(val);
                    },
                    activeTrackColor: context.appColors.primary,
                  ),
                ),
                if (ref.watch(biometricEnabledProvider))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Require Lock', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    subtitle: Text('How quickly Artha locks when leaving the app', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                    trailing: DropdownButton<int>(
                      value: ref.watch(biometricTimeoutProvider),
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('Immediately')),
                        DropdownMenuItem(value: 60, child: Text('1 minute')),
                        DropdownMenuItem(value: 300, child: Text('5 minutes')),
                      ],
                      onChanged: (seconds) {
                        if (seconds != null) {
                          AppHaptics.selectionClick();
                          ref.read(biometricTimeoutProvider.notifier).setTimeout(seconds);
                        }
                      },
                    ),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.timer_outlined, color: context.appColors.primary),
                  title: Text('Auto-Logout', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  subtitle: Text('Require password after inactivity', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  trailing: Switch(
                    value: autoLogoutState.isEnabled,
                    onChanged: (val) {
                      AppHaptics.selectionClick();
                      ref.read(autoLogoutProvider.notifier).setEnabled(val);
                    },
                    activeTrackColor: context.appColors.primary,
                  ),
                ),
                if (autoLogoutState.isEnabled)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Timeout Duration', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    trailing: DropdownButton<int>(
                      value: autoLogoutState.durationMinutes,
                      items: const [
                        DropdownMenuItem(value: 5, child: Text('5 minutes')),
                        DropdownMenuItem(value: 15, child: Text('15 minutes')),
                        DropdownMenuItem(value: 30, child: Text('30 minutes')),
                        DropdownMenuItem(value: 60, child: Text('1 hour')),
                      ],
                      onChanged: (minutes) {
                        if (minutes != null) {
                          ref.read(autoLogoutProvider.notifier).setDuration(minutes);
                        }
                      },
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.notifications_active_outlined, color: context.appColors.primary),
                  title: Text('Notifications', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.notificationSettings),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_awesome_outlined, color: context.appColors.primary),
                  title: Text('AI Insights (Gemini)', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  subtitle: Text('Aggregated statistics only. No raw notes.', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  trailing: Switch(
                    value: isAiOptedIn,
                    onChanged: (val) async {
                      AppHaptics.selectionClick();
                      final user = ref.read(supabaseClientProvider).auth.currentUser;
                      await ref.read(geminiServiceProvider).setOptIn(val, userId: user?.id);
                      ref.read(aiInsightsOptInProvider.notifier).state = val;
                    },
                    activeTrackColor: context.appColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionCard(
            title: 'Personal',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.handshake_outlined,
                  color: context.appColors.secondaryContainer),
              title: Text('Personal Ledger',
                  style: AppTextStyles.bodyLg(
                      color: context.appColors.onSurface)),
              subtitle: Text('Track who owes whom',
                  style: AppTextStyles.bodySm(
                      color: context.appColors.onSurfaceVariant)),
              trailing: Icon(Icons.chevron_right_rounded,
                  color: context.appColors.onSurfaceVariant),
              onTap: () {
                final hasAccess = ref.read(entitlementServiceProvider).hasAccess(FeatureKey.personalLedger);
                if (hasAccess) {
                  context.push(AppRoutes.ledger);
                }
              },
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionCard(
            title: 'Finance & Tools',
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.account_balance_wallet_rounded, color: context.appColors.primary),
                  title: Text('Monthly Budgets', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.budgets);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.event_repeat_rounded, color: context.appColors.primary),
                  title: Text('Subscriptions', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.subscriptions);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.category_rounded, color: context.appColors.primary),
                  title: Text('Categories', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.categories);
                  },
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.repeat_rounded, color: context.appColors.primary),
                  title: Text('Recurring Expenses', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.recurringExpenses);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.calendar_month_rounded, color: context.appColors.primary),
                  title: Text('Year in Review', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.yearInReview);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.settings_backup_restore_rounded, color: context.appColors.primary),
                  title: Text('Data, Backup & Imports', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  subtitle: Text('Full JSON backups, Excel & CSV imports', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.manageImports);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionCard(
            title: 'About',
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.support_agent_rounded, color: context.appColors.primary),
                  title: Text('Contact / Support', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  subtitle: Text('https://artha-website-devkumar.vercel.app/support', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  onTap: () => launchUrl(Uri.parse('https://artha-website-devkumar.vercel.app/support')),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.description_outlined, color: context.appColors.primary),
                  title: Text('Terms of Service', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.open_in_new_rounded, size: 20, color: context.appColors.onSurfaceVariant),
                  onTap: () => launchUrl(Uri.parse('https://artha-website-devkumar.vercel.app/terms')),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.privacy_tip_outlined, color: context.appColors.primary),
                  title: Text('Privacy Policy', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.open_in_new_rounded, size: 20, color: context.appColors.onSurfaceVariant),
                  onTap: () => launchUrl(Uri.parse('https://artha-website-devkumar.vercel.app/privacy')),
                ),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (context, snapshot) {
                    final version = snapshot.hasData ? snapshot.data!.version : '1.0.3';
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.info_outline_rounded, color: context.appColors.primary),
                      title: Text('App Version', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                      subtitle: Text(version, style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                    );
                  }
                ),
              ],
            ),
          ),
          const SizedBox(height: 100),

        ],
      ),
    );
  }

  Future<void> _showEditNameDialog(
    BuildContext context,
    WidgetRef ref,
    String currentName,
  ) async {
    final ctrl = TextEditingController(
      text: currentName == 'Unknown User' ? '' : currentName,
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: Text('Display Name',
            style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Your Name',
            hintText: 'e.g. Dev',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await updateUserDisplayName(ref, ctrl.text);
    }
    ctrl.dispose();
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.appColors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(color: context.appColors.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}

class _CurrencyPickerSheet extends StatelessWidget {
  final String current;
  final ValueChanged<String> onSelect;

  const _CurrencyPickerSheet({required this.current, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final currencies = {
      'USD': 'US Dollar (\$)',
      'EUR': 'Euro (€)',
      'GBP': 'British Pound (£)',
      'INR': 'Indian Rupee (₹)',
      'JPY': 'Japanese Yen (¥)',
      'AUD': 'Australian Dollar (A\$)',
      'CAD': 'Canadian Dollar (C\$)',
      'CHF': 'Swiss Franc (CHF)',
      'CNY': 'Chinese Yuan (CN¥)',
      'SGD': 'Singapore Dollar (S\$)',
      'AED': 'UAE Dirham (AED)',
    };

    return Container(
      color: context.appColors.surfaceContainer,
      child: ListView.builder(
        itemCount: currencies.length,
        itemBuilder: (context, index) {
          final code = currencies.keys.elementAt(index);
          final name = currencies.values.elementAt(index);
          return ListTile(
            title: Text(name, style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
            trailing: current == code ? Icon(Icons.check, color: context.appColors.primary) : null,
            onTap: () {
              AppHaptics.lightImpact();
              onSelect(code);
            },
          );
        },
      ),
    );
  }
}
