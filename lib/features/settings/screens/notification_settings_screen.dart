import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/notification_service.dart';
import '../providers/notification_settings_provider.dart';

import 'package:app_settings/app_settings.dart';

class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends ConsumerState<NotificationSettingsScreen> {
  bool _osEnabled = true;

  @override
  void initState() {
    super.initState();
    _checkOsPermissions();
  }

  Future<void> _checkOsPermissions() async {
    await NotificationService().requestNotificationPermissions();
    final enabled = await NotificationService().areNotificationsEnabled();
    if (mounted) {
      setState(() => _osEnabled = enabled);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(notificationSettingsProvider);
    final notifier = ref.read(notificationSettingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          if (!_osEnabled)
            Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.lg),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.appColors.errorContainer.withValues(alpha: 0.1),
                border: Border.all(color: context.appColors.error.withValues(alpha: 0.5)),
                borderRadius: AppRadius.lgAll,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: context.appColors.error),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          'Notifications are disabled in your system settings. Turn them on to receive updates and alerts.',
                          style: AppTextStyles.bodySm(color: context.appColors.onSurface),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      await AppSettings.openAppSettings(type: AppSettingsType.notification);
                      Future.delayed(const Duration(seconds: 1), _checkOsPermissions);
                    },
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: const Text('Open System Notification Settings'),
                  ),
                ],
              ),
            ),
          
          Text('Alert Types', style: AppTextStyles.titleMd(color: context.appColors.primary)),
          const SizedBox(height: AppSpacing.sm),
          _buildToggle(
            title: 'Budget Alerts',
            subtitle: 'Immediate alerts when you cross 80% or 100% of a budget',
            value: settings.budgetAlertsEnabled,
            onChanged: (val) => notifier.updateSettings(settings.copyWith(budgetAlertsEnabled: val)),
            context: context,
          ),
          _buildToggle(
            title: 'Subscription Reminders',
            subtitle: 'Reminders 2 days before a subscription renews',
            value: settings.subscriptionRemindersEnabled,
            onChanged: (val) => notifier.updateSettings(settings.copyWith(subscriptionRemindersEnabled: val)),
            context: context,
          ),
          _buildToggle(
            title: 'Ledger Reminders',
            subtitle: 'Scheduled reminders for unsettled debts',
            value: settings.ledgerRemindersEnabled,
            onChanged: (val) => notifier.updateSettings(settings.copyWith(ledgerRemindersEnabled: val)),
            context: context,
          ),
          _buildToggle(
            title: 'Weekly Digest',
            subtitle: 'A weekly summary of your spending and pace',
            value: settings.weeklyDigestEnabled,
            onChanged: (val) => notifier.updateSettings(settings.copyWith(weeklyDigestEnabled: val)),
            context: context,
          ),
          _buildToggle(
            title: 'Daily Logging Reminder',
            subtitle: 'Don\'t forget to log your daily expenses',
            value: settings.dailyLoggingReminderEnabled,
            onChanged: (val) => notifier.updateSettings(settings.copyWith(dailyLoggingReminderEnabled: val)),
            context: context,
          ),
          if (settings.dailyLoggingReminderEnabled)
            ListTile(
              title: const Text('Reminder Time'),
              trailing: Text(settings.dailyLoggingTime.format(context), style: AppTextStyles.bodyLg(color: context.appColors.primary)),
              onTap: () async {
                final time = await showTimePicker(context: context, initialTime: settings.dailyLoggingTime);
                if (time != null) notifier.updateSettings(settings.copyWith(dailyLoggingTime: time));
              },
            ),
          _buildToggle(
            title: 'Mid-Month Budget Check',
            subtitle: 'Get notified if spending pace exceeds 60% mid-month',
            value: settings.midMonthBudgetCheckEnabled,
            onChanged: (val) => notifier.updateSettings(settings.copyWith(midMonthBudgetCheckEnabled: val)),
            context: context,
          ),
          _buildToggle(
            title: 'Savings Milestone',
            subtitle: 'Celebrate when you spend less than last month',
            value: settings.savingsMilestoneEnabled,
            onChanged: (val) => notifier.updateSettings(settings.copyWith(savingsMilestoneEnabled: val)),
            context: context,
          ),
          
          const SizedBox(height: AppSpacing.xxl),
          Text('Quiet Hours', style: AppTextStyles.titleMd(color: context.appColors.primary)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Defers non-urgent notifications (subscriptions, ledger, digest) until quiet hours are over.',
            style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.md),
          _buildToggle(
            title: 'Enable Quiet Hours',
            subtitle: null,
            value: settings.quietHoursEnabled,
            onChanged: (val) => notifier.updateSettings(settings.copyWith(quietHoursEnabled: val)),
            context: context,
          ),
          if (settings.quietHoursEnabled) ...[
            ListTile(
              title: const Text('Start Time'),
              trailing: Text(settings.quietHoursStart.format(context), style: AppTextStyles.bodyLg(color: context.appColors.primary)),
              onTap: () async {
                final time = await showTimePicker(context: context, initialTime: settings.quietHoursStart);
                if (time != null) notifier.updateSettings(settings.copyWith(quietHoursStart: time));
              },
            ),
            ListTile(
              title: const Text('End Time'),
              trailing: Text(settings.quietHoursEnd.format(context), style: AppTextStyles.bodyLg(color: context.appColors.primary)),
              onTap: () async {
                final time = await showTimePicker(context: context, initialTime: settings.quietHoursEnd);
                if (time != null) notifier.updateSettings(settings.copyWith(quietHoursEnd: time));
              },
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildToggle({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required BuildContext context,
  }) {
    return SwitchListTile(
      title: Text(title, style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
      subtitle: subtitle != null ? Text(subtitle, style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)) : null,
      value: value,
      onChanged: (newVal) {
        AppHaptics.selectionClick();
        onChanged(newVal);
      },
      activeTrackColor: context.appColors.primary,
      contentPadding: EdgeInsets.zero,
    );
  }
}
