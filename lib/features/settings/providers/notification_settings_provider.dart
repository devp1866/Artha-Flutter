import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/theme_provider.dart';

class NotificationSettings {
  final bool budgetAlertsEnabled;
  final bool ledgerRemindersEnabled;
  final bool subscriptionRemindersEnabled;
  final bool weeklyDigestEnabled;
  final bool quietHoursEnabled;
  final TimeOfDay quietHoursStart;
  final TimeOfDay quietHoursEnd;
  final int digestDay; // 1 = Monday, 7 = Sunday
  final TimeOfDay digestTime;

  const NotificationSettings({
    this.budgetAlertsEnabled = true,
    this.ledgerRemindersEnabled = true,
    this.subscriptionRemindersEnabled = true,
    this.weeklyDigestEnabled = true,
    this.quietHoursEnabled = true,
    this.quietHoursStart = const TimeOfDay(hour: 22, minute: 0),
    this.quietHoursEnd = const TimeOfDay(hour: 8, minute: 0),
    this.digestDay = 7, // Sunday
    this.digestTime = const TimeOfDay(hour: 19, minute: 0), // 7 PM
  });

  NotificationSettings copyWith({
    bool? budgetAlertsEnabled,
    bool? ledgerRemindersEnabled,
    bool? subscriptionRemindersEnabled,
    bool? weeklyDigestEnabled,
    bool? quietHoursEnabled,
    TimeOfDay? quietHoursStart,
    TimeOfDay? quietHoursEnd,
    int? digestDay,
    TimeOfDay? digestTime,
  }) {
    return NotificationSettings(
      budgetAlertsEnabled: budgetAlertsEnabled ?? this.budgetAlertsEnabled,
      ledgerRemindersEnabled: ledgerRemindersEnabled ?? this.ledgerRemindersEnabled,
      subscriptionRemindersEnabled: subscriptionRemindersEnabled ?? this.subscriptionRemindersEnabled,
      weeklyDigestEnabled: weeklyDigestEnabled ?? this.weeklyDigestEnabled,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStart: quietHoursStart ?? this.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
      digestDay: digestDay ?? this.digestDay,
      digestTime: digestTime ?? this.digestTime,
    );
  }

  static NotificationSettings fromPrefs(SharedPreferences prefs) {
    TimeOfDay parseTime(String? str, TimeOfDay defaultTime) {
      if (str == null) return defaultTime;
      final parts = str.split(':');
      if (parts.length != 2) return defaultTime;
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    }
    return NotificationSettings(
      budgetAlertsEnabled: prefs.getBool('notif_budget_alerts') ?? true,
      ledgerRemindersEnabled: prefs.getBool('notif_ledger_reminders') ?? true,
      subscriptionRemindersEnabled: prefs.getBool('notif_sub_reminders') ?? true,
      weeklyDigestEnabled: prefs.getBool('notif_weekly_digest') ?? true,
      quietHoursEnabled: prefs.getBool('notif_quiet_hours_enabled') ?? true,
      quietHoursStart: parseTime(prefs.getString('notif_quiet_start'), const TimeOfDay(hour: 22, minute: 0)),
      quietHoursEnd: parseTime(prefs.getString('notif_quiet_end'), const TimeOfDay(hour: 8, minute: 0)),
      digestDay: prefs.getInt('notif_digest_day') ?? 7,
      digestTime: parseTime(prefs.getString('notif_digest_time'), const TimeOfDay(hour: 19, minute: 0)),
    );
  }
}

class NotificationSettingsNotifier extends StateNotifier<NotificationSettings> {
  final SharedPreferences _prefs;

  NotificationSettingsNotifier(this._prefs) : super(const NotificationSettings()) {
    _load();
  }

  void _load() {
    state = NotificationSettings(
      budgetAlertsEnabled: _prefs.getBool('notif_budget_alerts') ?? true,
      ledgerRemindersEnabled: _prefs.getBool('notif_ledger_reminders') ?? true,
      subscriptionRemindersEnabled: _prefs.getBool('notif_sub_reminders') ?? true,
      weeklyDigestEnabled: _prefs.getBool('notif_weekly_digest') ?? true,
      quietHoursEnabled: _prefs.getBool('notif_quiet_hours_enabled') ?? true,
      quietHoursStart: _parseTime(_prefs.getString('notif_quiet_start'), const TimeOfDay(hour: 22, minute: 0)),
      quietHoursEnd: _parseTime(_prefs.getString('notif_quiet_end'), const TimeOfDay(hour: 8, minute: 0)),
      digestDay: _prefs.getInt('notif_digest_day') ?? 7,
      digestTime: _parseTime(_prefs.getString('notif_digest_time'), const TimeOfDay(hour: 19, minute: 0)),
    );
  }

  TimeOfDay _parseTime(String? str, TimeOfDay defaultTime) {
    if (str == null) return defaultTime;
    final parts = str.split(':');
    if (parts.length != 2) return defaultTime;
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  String _formatTime(TimeOfDay time) {
    return '${time.hour}:${time.minute}';
  }

  Future<void> updateSettings(NotificationSettings newSettings) async {
    state = newSettings;
    await _prefs.setBool('notif_budget_alerts', newSettings.budgetAlertsEnabled);
    await _prefs.setBool('notif_ledger_reminders', newSettings.ledgerRemindersEnabled);
    await _prefs.setBool('notif_sub_reminders', newSettings.subscriptionRemindersEnabled);
    await _prefs.setBool('notif_weekly_digest', newSettings.weeklyDigestEnabled);
    await _prefs.setBool('notif_quiet_hours_enabled', newSettings.quietHoursEnabled);
    await _prefs.setString('notif_quiet_start', _formatTime(newSettings.quietHoursStart));
    await _prefs.setString('notif_quiet_end', _formatTime(newSettings.quietHoursEnd));
    await _prefs.setInt('notif_digest_day', newSettings.digestDay);
    await _prefs.setString('notif_digest_time', _formatTime(newSettings.digestTime));
  }
}

final notificationSettingsProvider = StateNotifierProvider<NotificationSettingsNotifier, NotificationSettings>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return NotificationSettingsNotifier(prefs);
});
