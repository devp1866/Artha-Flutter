import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/providers/auto_logout_provider.dart';
import '../../../core/providers/biometric_provider.dart';
import '../../../core/providers/app_lock_provider.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/providers/locale_provider.dart';
import '../../../core/providers/user_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/entitlement_service.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../insights/providers/gemini_service.dart';
import '../../ledger/widgets/monogram_avatar.dart';
import 'delete_account_dialog.dart';
import 'password_confirm_dialog.dart';
import 'totp_enroll_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  String _themeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return 'System';
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
    }
  }

  String _lockDelayLabel(int seconds) {
    switch (seconds) {
      case 0:
        return 'Immediately';
      case 60:
        return '1 min';
      case 300:
        return '5 min';
      default:
        return '${seconds}s';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final autoLogoutState = ref.watch(autoLogoutProvider);
    final mfaAsync = ref.watch(mfaStatusProvider);
    final userNameAsync = ref.watch(userNameProvider);
    final isAiOptedIn = ref.watch(aiInsightsOptInProvider);
    final currencyCode = ref.watch(currencyProvider);
    final currencySymbol =
        NumberFormat.simpleCurrency(name: currencyCode).currencySymbol;
    final themeMode = ref.watch(themeProvider);
    final biometricEnabled = ref.watch(biometricEnabledProvider);
    final biometricTimeout = ref.watch(biometricTimeoutProvider);

    final email = Supabase.instance.client.auth.currentUser?.email ?? '';
    final rawName = userNameAsync.value?.trim();
    final displayName =
        (rawName != null && rawName.isNotEmpty) ? rawName : 'Artha User';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          120,
        ),
        children: [
          // ── 1. Compact Profile Header Card ────────────────────────────────
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.surfaceContainer,
              borderRadius: AppRadius.lgAll,
              border: Border.all(color: colors.cardBorder),
            ),
            child: Row(
              children: [
                MonogramAvatar(name: displayName, radius: 24, fontSize: 16),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: AppTextStyles.titleMd(color: colors.onSurface)
                            .copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (email.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          email,
                          style: AppTextStyles.bodySm(
                              color: colors.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    AppHaptics.lightImpact();
                    _showEditNameDialog(
                      context,
                      ref,
                      userNameAsync.value ?? '',
                    );
                  },
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── 2. App Preferences ────────────────────────────────────────────
          const _GroupHeader(title: 'APPEARANCE & ALERTS'),
          _SettingsGroup(
            children: [
              _SettingsRow(
                icon: Icons.currency_exchange_rounded,
                title: 'Currency',
                trailingText: '$currencyCode ($currencySymbol)',
                onTap: () {
                  AppHaptics.lightImpact();
                  showModalBottomSheet(
                    context: context,
                    builder: (ctx) => _CurrencyPickerSheet(
                      current: currencyCode,
                      onSelect: (code) {
                        ref.read(currencyProvider.notifier).setCurrency(code);
                        Navigator.pop(ctx);
                      },
                    ),
                  );
                },
              ),
              _SettingsRow(
                icon: Icons.palette_outlined,
                title: 'Theme',
                trailing: DropdownButton<ThemeMode>(
                  value: themeMode,
                  underline: const SizedBox.shrink(),
                  isDense: true,
                  items: [
                    for (final m in ThemeMode.values)
                      DropdownMenuItem(value: m, child: Text(_themeLabel(m))),
                  ],
                  onChanged: (mode) {
                    if (mode != null) {
                      AppHaptics.selectionClick();
                      ref.read(themeProvider.notifier).setThemeMode(mode);
                    }
                  },
                ),
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.medium),
                curve: AppMotion.curveOf(context, AppMotion.emphasized),
                child: themeMode != ThemeMode.light
                    ? _SettingsSwitchRow(
                        icon: Icons.contrast_rounded,
                        title: 'OLED Pitch Black',
                        subtitle: 'True black background for AMOLED displays',
                        value: ref.watch(oledModeProvider),
                        onChanged: (val) {
                          AppHaptics.selectionClick();
                          ref.read(oledModeProvider.notifier).setOled(val);
                        },
                      )
                    : const SizedBox.shrink(),
              ),
              _SettingsRow(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Accounts & Payment Methods',
                subtitle: 'Cash, UPI, Bank, Cards & monthly spend',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.accounts);
                },
              ),
              _SettingsRow(
                icon: Icons.trending_up_rounded,
                title: 'Income & Cash Flow',
                subtitle: 'Salary, freelance credits & safe daily spend',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.incomes);
                },
              ),
              _SettingsRow(
                icon: Icons.language_rounded,
                title: 'Language',
                trailing: DropdownButton<String>(
                  value: ref.watch(localeProvider)?.languageCode ?? 'system',
                  underline: const SizedBox.shrink(),
                  isDense: true,
                  items: const [
                    DropdownMenuItem(value: 'system', child: Text('System')),
                    DropdownMenuItem(value: 'en', child: Text('English')),
                    DropdownMenuItem(value: 'hi', child: Text('हिन्दी')),
                    DropdownMenuItem(value: 'gu', child: Text('ગુજરાતી')),
                  ],
                  onChanged: (code) {
                    AppHaptics.selectionClick();
                    if (code == null || code == 'system') {
                      ref.read(localeProvider.notifier).setLocale(null);
                    } else {
                      ref.read(localeProvider.notifier).setLocale(Locale(code));
                    }
                  },
                ),
              ),
              _SettingsRow(
                icon: Icons.notifications_active_outlined,
                title: 'Notifications',
                subtitle: 'Alerts, digests & quiet hours',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.notificationSettings);
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── 3. Security & Privacy ─────────────────────────────────────────
          const _GroupHeader(title: 'SECURITY & PRIVACY'),
          _SettingsGroup(
            children: [
              _SettingsSwitchRow(
                icon: Icons.fingerprint_rounded,
                title: 'App Lock',
                subtitle: 'Require biometrics or device PIN on resume',
                value: biometricEnabled,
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
                    } catch (e, st) {
                      reportNonFatal(e, st, 'settings.check_biometrics');
                    }
                  }
                  await ref.read(biometricEnabledProvider.notifier).toggle(val);
                },
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.medium),
                curve: AppMotion.curveOf(context, AppMotion.emphasized),
                child: biometricEnabled
                    ? _SettingsRow(
                        icon: Icons.lock_clock_outlined,
                        title: 'Lock Delay',
                        trailing: DropdownButton<int>(
                          value: biometricTimeout,
                          underline: const SizedBox.shrink(),
                          isDense: true,
                          items: const [0, 60, 300]
                              .map(
                                (s) => DropdownMenuItem(
                                  value: s,
                                  child: Text(_lockDelayLabel(s)),
                                ),
                              )
                              .toList(),
                          onChanged: (seconds) {
                            if (seconds != null) {
                              AppHaptics.selectionClick();
                              ref
                                  .read(biometricTimeoutProvider.notifier)
                                  .setTimeout(seconds);
                            }
                          },
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              _SettingsRow(
                icon: Icons.verified_user_outlined,
                title: 'Two-Factor Auth (2FA)',
                trailing: mfaAsync.when(
                  data: (isMfaEnabled) => Switch(
                    value: isMfaEnabled,
                    activeTrackColor: colors.primary,
                    onChanged: (val) async {
                      if (val) {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const TotpEnrollScreen()),
                        );
                        if (result == true) {
                          ref.invalidate(mfaStatusProvider);
                        }
                      } else {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => const PasswordConfirmDialog(),
                        );
                        if (confirmed == true) {
                          try {
                            final client = ref.read(supabaseClientProvider);
                            final factors = await client.auth.mfa.listFactors();
                            for (final factor in factors.totp) {
                              if (factor.status == FactorStatus.verified) {
                                await client.auth.mfa.unenroll(factor.id);
                              }
                            }
                          } catch (e, st) {
                            reportNonFatal(e, st, 'settings.mfa_unenroll');
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Could not disable 2FA. Please verify your session and try again.',
                                  ),
                                ),
                              );
                            }
                          }
                        }
                        ref.invalidate(mfaStatusProvider);
                      }
                    },
                  ),
                  loading: () => const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  error: (_, __) => Icon(Icons.error, color: colors.error),
                ),
              ),
              _SettingsSwitchRow(
                icon: Icons.timer_outlined,
                title: 'Auto-Logout',
                subtitle: 'Require password after inactivity',
                value: autoLogoutState.isEnabled,
                onChanged: (val) {
                  AppHaptics.selectionClick();
                  ref.read(autoLogoutProvider.notifier).setEnabled(val);
                },
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.medium),
                curve: AppMotion.curveOf(context, AppMotion.emphasized),
                child: autoLogoutState.isEnabled
                    ? _SettingsRow(
                        icon: Icons.hourglass_bottom_rounded,
                        title: 'Inactivity Timeout',
                        trailing: DropdownButton<int>(
                          value: autoLogoutState.durationMinutes,
                          underline: const SizedBox.shrink(),
                          isDense: true,
                          items: const [
                            DropdownMenuItem(value: 5, child: Text('5 min')),
                            DropdownMenuItem(value: 15, child: Text('15 min')),
                            DropdownMenuItem(value: 30, child: Text('30 min')),
                            DropdownMenuItem(value: 60, child: Text('1 hr')),
                          ],
                          onChanged: (minutes) {
                            if (minutes != null) {
                              ref
                                  .read(autoLogoutProvider.notifier)
                                  .setDuration(minutes);
                            }
                          },
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              _SettingsSwitchRow(
                icon: Icons.auto_awesome_outlined,
                title: 'AI Insights (Gemini)',
                subtitle: 'Uses aggregated totals only • No private notes',
                value: isAiOptedIn,
                onChanged: (val) async {
                  AppHaptics.selectionClick();
                  final user =
                      ref.read(supabaseClientProvider).auth.currentUser;
                  await ref
                      .read(geminiServiceProvider)
                      .setOptIn(val, userId: user?.id);
                  ref.read(aiInsightsOptInProvider.notifier).state = val;
                },
              ),
              _SettingsRow(
                icon: Icons.shield_outlined,
                title: 'Session & Account Security',
                subtitle: 'Auth method, 2FA, last sign-in & offline vault',
                onTap: () => _showSecurityOverviewSheet(context, ref),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── 4. Workspace & Planning ───────────────────────────────────────
          const _GroupHeader(title: 'LEDGER & PLANNING'),
          _SettingsGroup(
            children: [
              _SettingsRow(
                icon: Icons.handshake_outlined,
                iconColor: colors.secondaryContainer,
                title: 'Personal Ledger',
                subtitle: 'Split balances & reminders',
                onTap: () {
                  final hasAccess = ref
                      .read(entitlementServiceProvider)
                      .hasAccess(FeatureKey.personalLedger);
                  if (hasAccess) {
                    context.push(AppRoutes.ledger);
                  }
                },
              ),
              _SettingsRow(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Monthly Budgets',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.budgets);
                },
              ),
              _SettingsRow(
                icon: Icons.event_repeat_rounded,
                title: 'Subscriptions',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.subscriptions);
                },
              ),
              _SettingsRow(
                icon: Icons.repeat_rounded,
                title: 'Recurring Expenses',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.recurringExpenses);
                },
              ),
              _SettingsRow(
                icon: Icons.category_outlined,
                title: 'Categories',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.categories);
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── 5. Data & Archive ─────────────────────────────────────────────
          const _GroupHeader(title: 'DATA & ARCHIVE'),
          _SettingsGroup(
            children: [
              _SettingsRow(
                icon: Icons.enhanced_encryption_outlined,
                title: 'Backup, Restore & Imports',
                subtitle: 'Passphrase-encrypted JSON, Excel & CSV',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.manageImports);
                },
              ),
              _SettingsRow(
                icon: Icons.calendar_month_outlined,
                title: 'Year in Review',
                subtitle: 'Annual financial highlight reel',
                onTap: () {
                  AppHaptics.lightImpact();
                  context.push(AppRoutes.yearInReview);
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── 6. Support & Legal ────────────────────────────────────────────
          const _GroupHeader(title: 'ABOUT'),
          _SettingsGroup(
            children: [
              _SettingsRow(
                icon: Icons.support_agent_rounded,
                title: 'Help & Support',
                trailingIcon: Icons.open_in_new_rounded,
                onTap: () => launchUrl(
                  Uri.parse('https://artha-website-devkumar.vercel.app/support'),
                ),
              ),
              _SettingsRow(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy Policy',
                trailingIcon: Icons.open_in_new_rounded,
                onTap: () => launchUrl(
                  Uri.parse('https://artha-website-devkumar.vercel.app/privacy'),
                ),
              ),
              _SettingsRow(
                icon: Icons.description_outlined,
                title: 'Terms of Service',
                trailingIcon: Icons.open_in_new_rounded,
                onTap: () => launchUrl(
                  Uri.parse('https://artha-website-devkumar.vercel.app/terms'),
                ),
              ),
              FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (context, snapshot) {
                  final version =
                      snapshot.hasData ? snapshot.data!.version : '1.0.3';
                  return _SettingsRow(
                    icon: Icons.info_outline_rounded,
                    title: 'App Version',
                    trailingText: 'v$version',
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),

          // ── 7. Account Session Footer ─────────────────────────────────────
          OutlinedButton.icon(
            onPressed: () async {
              AppHaptics.mediumImpact();
              final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
              final pendingCount = userId != null
                  ? ref.read(offlineCacheServiceProvider).getPendingCount(userId)
                  : 0;
              final warning = unsyncedSignOutWarning(pendingCount);
              if (warning != null) {
                final proceed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Unsynced Changes'),
                    content: Text(warning),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(
                          'Sign Out Anyway',
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    ],
                  ),
                );
                if (proceed != true || !context.mounted) return;
              }
              await ref.read(authProvider.notifier).signOut();
              if (context.mounted) {
                context.go(AppRoutes.login);
              }
            },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign Out'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: colors.outlineVariant),
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: TextButton.icon(
              onPressed: () {
                AppHaptics.heavyImpact();
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (context) => const DeleteAccountDialog(),
                );
              },
              icon: Icon(Icons.delete_outline_rounded,
                  size: 16, color: colors.error),
              label: Text(
                'Delete Account',
                style: AppTextStyles.bodySm(color: colors.error)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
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

  Future<void> _showSecurityOverviewSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    AppHaptics.lightImpact();
    final client = ref.read(supabaseClientProvider);
    final user = client.auth.currentUser;
    final cache = ref.read(offlineCacheServiceProvider);
    final syncState = ref.read(offlineSyncServiceProvider);
    final isMfa = ref.read(mfaStatusProvider).valueOrNull ?? false;

    final rawProviders = user?.appMetadata['providers'];
    final providers = rawProviders is List && rawProviders.isNotEmpty
        ? rawProviders.map((e) => e.toString().toUpperCase()).join(', ')
        : 'EMAIL';
    final lastSignInRaw = user?.lastSignInAt;
    final lastSignInDt =
        lastSignInRaw != null ? DateTime.tryParse(lastSignInRaw)?.toLocal() : null;
    final lastSignInLabel = lastSignInDt != null
        ? DateFormat('MMM d, yyyy • h:mm a').format(lastSignInDt)
        : 'Active session';
    final lastSyncedLabel = syncState.lastSyncedAt != null
        ? DateFormat('MMM d, h:mm a').format(syncState.lastSyncedAt!.toLocal())
        : 'Pending sync';

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.appColors.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final c = ctx.appColors;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Session & Account Security',
                  style: AppTextStyles.titleMd(color: c.onSurface),
                ),
                const SizedBox(height: AppSpacing.md),
                _SecurityMetaRow(label: 'Account', value: user?.email ?? '—'),
                _SecurityMetaRow(label: 'Auth Method', value: providers),
                _SecurityMetaRow(
                  label: 'Two-Factor Auth',
                  value: isMfa ? 'Enabled (TOTP)' : 'Not enabled',
                ),
                _SecurityMetaRow(label: 'Last Sign-In', value: lastSignInLabel),
                _SecurityMetaRow(
                  label: 'Local Engine',
                  value: cache.isSqliteBacked
                      ? 'Indexed SQLite (WAL)'
                      : 'Memory Cache',
                ),
                _SecurityMetaRow(
                  label: 'Sync Status',
                  value: syncState.pendingCount > 0
                      ? '${syncState.pendingCount} offline change(s) queued'
                      : 'All synced ($lastSyncedLabel)',
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                  label: Text(
                    syncState.pendingCount > 0
                        ? 'Sync pending items before clearing cache'
                        : 'Clear Offline Cache (Synced Only)',
                  ),
                  onPressed: (user == null || syncState.pendingCount > 0)
                      ? null
                      : () async {
                          await cache.clearUserCache(user.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Local offline cache cleared safely.'),
                              ),
                            );
                          }
                        },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SecurityMetaRow extends StatelessWidget {
  final String label;
  final String value;

  const _SecurityMetaRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: AppTextStyles.bodySm(color: c.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTextStyles.bodySm(color: c.onSurface)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final String title;
  const _GroupHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)
            .copyWith(letterSpacing: 1.0),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const _SettingsGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(color: colors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                indent: 52,
                color: colors.outlineVariant.withValues(alpha: 0.35),
              ),
          ],
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Widget? trailing;
  final IconData trailingIcon;
  final VoidCallback? onTap;

  const _SettingsRow({
    required this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailing,
    this.trailingIcon = Icons.chevron_right_rounded,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final resolvedIconColor = iconColor ?? colors.primary;

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: resolvedIconColor.withValues(alpha: 0.12),
          borderRadius: AppRadius.smAll,
        ),
        child: Icon(icon, size: 18, color: resolvedIconColor),
      ),
      title: Text(
        title,
        style: AppTextStyles.bodyMd(color: colors.onSurface)
            .copyWith(fontWeight: FontWeight.w500),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
            )
          : null,
      trailing: trailing ??
          (trailingText != null
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      trailingText!,
                      style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 4),
                      Icon(trailingIcon,
                          size: 18, color: colors.onSurfaceVariant),
                    ],
                  ],
                )
              : (onTap != null
                  ? Icon(trailingIcon, size: 18, color: colors.onSurfaceVariant)
                  : null)),
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitchRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.12),
          borderRadius: AppRadius.smAll,
        ),
        child: Icon(icon, size: 18, color: colors.primary),
      ),
      title: Text(
        title,
        style: AppTextStyles.bodyMd(color: colors.onSurface)
            .copyWith(fontWeight: FontWeight.w500),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
            )
          : null,
      trailing: Switch(
        value: value,
        activeTrackColor: colors.primary,
        onChanged: onChanged,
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
            title: Text(name,
                style: AppTextStyles.bodyLg(
                    color: context.appColors.onSurface)),
            trailing: current == code
                ? Icon(Icons.check, color: context.appColors.primary)
                : null,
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
