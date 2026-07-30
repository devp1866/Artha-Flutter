import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/providers/biometric_provider.dart';
import '../../auth/providers/auth_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                  title: Text(Supabase.instance.client.auth.currentUser?.email ?? 'Unknown User', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.logout, color: context.appColors.error),
                  title: Text('Sign Out', style: AppTextStyles.bodyLg(color: context.appColors.error)),
                  onTap: () {
                    ref.read(authProvider.notifier).signOut();
                    context.go(AppRoutes.login);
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
                        ref.read(themeProvider.notifier).setThemeMode(mode);
                      }
                    },
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.fingerprint_rounded, color: context.appColors.primary),
                  title: Text('App Lock', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Switch(
                    value: ref.watch(biometricEnabledProvider),
                    onChanged: (val) {
                      ref.read(biometricEnabledProvider.notifier).toggle(val);
                    },
                    activeTrackColor: context.appColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionCard(
            title: 'Finance & Tools',
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.event_repeat_rounded, color: context.appColors.primary),
                  title: Text('Subscriptions', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () => context.push(AppRoutes.subscriptions),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.repeat_rounded, color: context.appColors.primary),
                  title: Text('Recurring Expenses', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () => context.push(AppRoutes.recurringExpenses),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.calendar_month_rounded, color: context.appColors.primary),
                  title: Text('Year in Review', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () => context.push(AppRoutes.yearInReview),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.import_export_rounded, color: context.appColors.primary),
                  title: Text('Manage Imports', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                  trailing: Icon(Icons.chevron_right_rounded, color: context.appColors.onSurfaceVariant),
                  onTap: () => context.push(AppRoutes.manageImports),
                ),
              ],
            ),
          ),
        ],
      ),
    );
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
