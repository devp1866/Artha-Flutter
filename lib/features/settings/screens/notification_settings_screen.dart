import 'dart:async';
import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/app_haptics.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/notification_settings_provider.dart';

class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  bool _osEnabled = true;

  static const Map<int, String> _weekdayNames = {
    1: 'Monday',
    2: 'Tuesday',
    3: 'Wednesday',
    4: 'Thursday',
    5: 'Friday',
    6: 'Saturday',
    7: 'Sunday',
  };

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

  Future<void> _updateAndReschedule(NotificationSettings updated) async {
    await ref.read(notificationSettingsProvider.notifier).updateSettings(updated);
    unawaited(NotificationService().rescheduleAll(ref));
    unawaited(NotificationService().calculateAndScheduleWeeklyDigest(ref));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final settings = ref.watch(notificationSettingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, AppSpacing.md, AppSpacing.md, 100,
        ),
        children: [
          if (!_osEnabled)
            Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.lg),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.errorContainer.withValues(alpha: 0.12),
                border: Border.all(color: colors.error.withValues(alpha: 0.5)),
                borderRadius: AppRadius.lgAll,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: colors.error),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          'System notifications are turned off. Enable them to receive budget alerts and bill reminders.',
                          style: AppTextStyles.bodySm(color: colors.onSurface),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      await AppSettings.openAppSettings(
                        type: AppSettingsType.notification,
                      );
                      Future.delayed(
                        const Duration(seconds: 1),
                        _checkOsPermissions,
                      );
                    },
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: const Text('Open System Notification Settings'),
                  ),
                ],
              ),
            ),

          Text(
            'REAL-TIME ALERTS',
            style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xs),
          _NotificationCard(
            children: [
              _buildToggle(
                title: 'Budget Alerts',
                subtitle: 'Warn when a monthly budget hits 80% or 100%',
                value: settings.budgetAlertsEnabled,
                onChanged: (val) => _updateAndReschedule(
                  settings.copyWith(budgetAlertsEnabled: val),
                ),
                context: context,
              ),
              _buildToggle(
                title: 'Subscription Renewals',
                subtitle: 'Notify 3 days ahead and on renewal morning',
                value: settings.subscriptionRemindersEnabled,
                onChanged: (val) => _updateAndReschedule(
                  settings.copyWith(subscriptionRemindersEnabled: val),
                ),
                context: context,
              ),
              _buildToggle(
                title: 'Ledger Settlements',
                subtitle: 'Daily summary when friends owe you or you owe',
                value: settings.ledgerRemindersEnabled,
                onChanged: (val) => _updateAndReschedule(
                  settings.copyWith(ledgerRemindersEnabled: val),
                ),
                context: context,
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.lg),
          Text(
            'CHECK-INS & DIGESTS',
            style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xs),
          _NotificationCard(
            children: [
              _buildToggle(
                title: 'Daily Logging Reminder',
                subtitle: 'Skipped automatically if you already logged today',
                value: settings.dailyLoggingReminderEnabled,
                onChanged: (val) => _updateAndReschedule(
                  settings.copyWith(dailyLoggingReminderEnabled: val),
                ),
                context: context,
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.medium),
                curve: AppMotion.curveOf(context, AppMotion.emphasized),
                child: settings.dailyLoggingReminderEnabled
                    ? ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 14),
                        title: const Text('Daily Reminder Time'),
                        trailing: Text(
                          settings.dailyLoggingTime.format(context),
                          style: AppTextStyles.bodyMd(color: colors.primary)
                              .copyWith(fontWeight: FontWeight.w600),
                        ),
                        onTap: () async {
                          final time = await showTimePicker(
                            context: context,
                            initialTime: settings.dailyLoggingTime,
                          );
                          if (time != null) {
                            await _updateAndReschedule(
                              settings.copyWith(dailyLoggingTime: time),
                            );
                          }
                        },
                      )
                    : const SizedBox.shrink(),
              ),
              _buildToggle(
                title: 'Weekly Digest',
                subtitle: 'Weekly spending total, budget pace & top category',
                value: settings.weeklyDigestEnabled,
                onChanged: (val) => _updateAndReschedule(
                  settings.copyWith(weeklyDigestEnabled: val),
                ),
                context: context,
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.medium),
                curve: AppMotion.curveOf(context, AppMotion.emphasized),
                child: settings.weeklyDigestEnabled
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 14),
                            title: const Text('Digest Day'),
                            trailing: DropdownButton<int>(
                              value: settings.digestDay,
                              underline: const SizedBox.shrink(),
                              isDense: true,
                              items: _weekdayNames.entries
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(e.value),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (day) {
                                if (day != null) {
                                  AppHaptics.selectionClick();
                                  _updateAndReschedule(
                                    settings.copyWith(digestDay: day),
                                  );
                                }
                              },
                            ),
                          ),
                          ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 14),
                            title: const Text('Digest Time'),
                            trailing: Text(
                              settings.digestTime.format(context),
                              style: AppTextStyles.bodyMd(color: colors.primary)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                            onTap: () async {
                              final time = await showTimePicker(
                                context: context,
                                initialTime: settings.digestTime,
                              );
                              if (time != null) {
                                await _updateAndReschedule(
                                  settings.copyWith(digestTime: time),
                                );
                              }
                            },
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              _buildToggle(
                title: 'Mid-Month Pace Check',
                subtitle: '15th-of-month pace evaluation & month-end check',
                value: settings.midMonthBudgetCheckEnabled,
                onChanged: (val) => _updateAndReschedule(
                  settings.copyWith(midMonthBudgetCheckEnabled: val),
                ),
                context: context,
              ),
              _buildToggle(
                title: 'Monthly Savings Review',
                subtitle: '1st-of-month comparison against prior month spend',
                value: settings.savingsMilestoneEnabled,
                onChanged: (val) => _updateAndReschedule(
                  settings.copyWith(savingsMilestoneEnabled: val),
                ),
                context: context,
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.lg),
          Text(
            'QUIET HOURS',
            style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xs),
          _NotificationCard(
            children: [
              _buildToggle(
                title: 'Enable Quiet Hours',
                subtitle:
                    'Defer scheduled reminders until quiet hours end',
                value: settings.quietHoursEnabled,
                onChanged: (val) => _updateAndReschedule(
                  settings.copyWith(quietHoursEnabled: val),
                ),
                context: context,
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.medium),
                curve: AppMotion.curveOf(context, AppMotion.emphasized),
                child: settings.quietHoursEnabled
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 14),
                            title: const Text('Start Time'),
                            trailing: Text(
                              settings.quietHoursStart.format(context),
                              style: AppTextStyles.bodyMd(color: colors.primary)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                            onTap: () async {
                              final time = await showTimePicker(
                                context: context,
                                initialTime: settings.quietHoursStart,
                              );
                              if (time != null) {
                                await _updateAndReschedule(
                                  settings.copyWith(quietHoursStart: time),
                                );
                              }
                            },
                          ),
                          ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 14),
                            title: const Text('End Time'),
                            trailing: Text(
                              settings.quietHoursEnd.format(context),
                              style: AppTextStyles.bodyMd(color: colors.primary)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                            onTap: () async {
                              final time = await showTimePicker(
                                context: context,
                                initialTime: settings.quietHoursEnd,
                              );
                              if (time != null) {
                                await _updateAndReschedule(
                                  settings.copyWith(quietHoursEnd: time),
                                );
                              }
                            },
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.lg),
          OutlinedButton.icon(
            onPressed: () async {
              AppHaptics.lightImpact();
              await NotificationService().requestNotificationPermissions();
              await NotificationService().sendTestNotification();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Test notification sent!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            icon: const Icon(Icons.notifications_none_rounded, size: 18),
            label: const Text('Send Test Notification'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: colors.outlineVariant),
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
            ),
          ),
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
    final colors = context.appColors;
    return SwitchListTile(
      title: Text(
        title,
        style: AppTextStyles.bodyMd(color: colors.onSurface)
            .copyWith(fontWeight: FontWeight.w500),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
            )
          : null,
      value: value,
      onChanged: (newVal) {
        AppHaptics.selectionClick();
        onChanged(newVal);
      },
      activeTrackColor: colors.primary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final List<Widget> children;
  const _NotificationCard({required this.children});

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
                indent: 14,
                color: colors.outlineVariant.withValues(alpha: 0.3),
              ),
          ],
        ],
      ),
    );
  }
}
