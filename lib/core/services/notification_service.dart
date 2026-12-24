import 'package:flutter/material.dart';
import 'app_haptics.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:go_router/go_router.dart';
import '../router/app_router.dart';
import '../../features/settings/providers/notification_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../errors/app_error.dart';
import '../supabase/supabase_paging.dart';
import '../supabase/supabase_provider.dart';
import '../utils/currency_formatter.dart';
import '../utils/money.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String _remindersChannelId = 'reminders_channel';
  static const String _budgetChannelId = 'budget_channel';
  static const String _digestChannelId = 'digest_channel';
  bool _permissionPromptInFlight = false;
  bool _permissionCheckedThisSession = false;

  Future<void> init() async {
    tz.initializeTimeZones();
    _configureLocalTimezone();
    const androidInit = AndroidInitializationSettings('@drawable/ic_notification');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(android: androidInit, iOS: iosInit);
    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    final androidImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _remindersChannelId,
          'Reminders & Bills',
          description: 'Daily logging reminders, subscriptions, and ledger settlements',
          importance: Importance.high,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _budgetChannelId,
          'Budget Alerts',
          description: 'Threshold and pace alerts for monthly budgets',
          importance: Importance.high,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _digestChannelId,
          'Digests & Milestones',
          description: 'Weekly spending digest and monthly savings reviews',
          importance: Importance.defaultImportance,
        ),
      );
    }
  }

  /// Aligns `tz.local` with the device's active UTC offset so recurring calendar
  /// schedules (`time`, `dayOfWeekAndTime`, `dayOfMonthAndTime`) trigger on local time.
  void _configureLocalTimezone() {
    try {
      final offsetMs = DateTime.now().timeZoneOffset.inMilliseconds;
      if (tz.local.currentTimeZone.offset == offsetMs) return;

      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.currentTimeZone.offset == offsetMs) {
          tz.setLocalLocation(loc);
          return;
        }
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'notifications.configure_timezone');
    }
  }

  Future<void> _zonedScheduleSafe(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) async {
    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      scheduledDate,
      notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: matchDateTimeComponents,
      payload: payload,
    );
  }

  Future<void> sendTestNotification() async {
    const androidDetails = AndroidNotificationDetails(
      _remindersChannelId,
      'Reminders & Bills',
      channelDescription: 'Daily logging reminders, subscriptions, and ledger settlements',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFF00C853),
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );
    await _notificationsPlugin.show(
      9991,
      'Artha Notifications Active',
      'Budget threshold alerts, bill reminders, and digests are ready.',
      details,
      payload: AppRoutes.home,
    );
  }

  Future<void> checkColdStartDeepLink(WidgetRef ref) async {
    final details = await _notificationsPlugin.getNotificationAppLaunchDetails();
    if (details != null && details.didNotificationLaunchApp && details.notificationResponse?.payload != null) {
      ref.read(pendingDeepLinkProvider.notifier).state = details.notificationResponse!.payload;
    }
  }

  Future<bool> requestNotificationPermissions() async {
    try {
      final iosImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iosImpl != null) {
        final granted = await iosImpl.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
      final androidImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final granted = await androidImpl.requestNotificationsPermission();
        return granted ?? false;
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'notifications.request_permissions');
    }
    return true;
  }

  Future<bool> areNotificationsEnabled() async {
    try {
      final androidImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        return (await androidImpl.areNotificationsEnabled()) ?? false;
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'notifications.check_enabled');
    }
    return true;
  }

  Future<NotificationSettings> _getSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return NotificationSettings.fromPrefs(prefs);
  }

  Future<void> rescheduleAll(WidgetRef ref) async {
    try {
      final client = ref.read(supabaseClientProvider);
      final userId = client.auth.currentUser?.id;
      if (userId == null) return;

    final settings = await _getSettings();

    // 1. Reschedule Subscriptions
    if (settings.subscriptionRemindersEnabled) {
      final subRows = await fetchAllPaged<Map<String, dynamic>>(
        idOf: (r) => r['id'] as String,
        fetchPage: (from, to) async {
          final rows = await client
              .from('subscriptions')
              .select()
              .eq('user_id', userId)
              .eq('is_active', true)
              .order('next_renewal_date', ascending: true)
              .order('id', ascending: true)
              .range(from, to);
          return (rows as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList();
        },
      );

      for (final row in subRows) {
        // Build minimal data for scheduling
        final name = row['name'] as String;
        final nextRenewal = DateTime.parse(row['next_renewal_date'].toString());
        final idStr = row['id'] as String;
        final intId = idStr.hashCode & 0x7FFFFFFF;
        
        await scheduleRenewalReminder(
          id: intId,
          title: 'Subscription Renewal',
          name: name,
          renewalDate: nextRenewal,
        );
      }
    }

    // 2. Ledger: single daily summary instead of per-entry reminders
    if (settings.ledgerRemindersEnabled) {
      await _scheduleLedgerSummary(client, userId, settings);
    } else {
      await _notificationsPlugin.cancel(9994);
    }

    // Snapshot of spending used by the smart notifications below
    await _loadSnapshot(client, userId);

    // 3. New Notification Types
    if (settings.dailyLoggingReminderEnabled) {
      await _scheduleDailyLoggingReminder(settings);
    } else {
      await _notificationsPlugin.cancel(9996);
    }

    if (settings.midMonthBudgetCheckEnabled) {
      await _scheduleMidMonthBudgetCheck(settings);
      await _scheduleEndOfMonthEncouragement(settings);
    } else {
      await _notificationsPlugin.cancel(9997);
      await _notificationsPlugin.cancel(9995);
    }

    if (settings.savingsMilestoneEnabled) {
      await _scheduleSavingsMilestone(settings);
    } else {
      await _notificationsPlugin.cancel(9998);
    }
    } catch (e) {
      // Ignore network errors on startup
      debugPrint('Failed to reschedule notifications: $e');
    }
  }

  Future<void> _scheduleDailyLoggingReminder(NotificationSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    var targetDate = DateTime(now.year, now.month, now.day, settings.dailyLoggingTime.hour, settings.dailyLoggingTime.minute);
    // Already logged today → start the daily repeat from tomorrow
    if (prefs.getString('last_logged_date') == _dateKey(now)) {
      targetDate = targetDate.add(const Duration(days: 1));
    }
    
    if (now.isAfter(targetDate)) {
      targetDate = targetDate.add(const Duration(days: 1));
    }
    
    targetDate = _adjustForQuietHours(targetDate, settings);
    final scheduledDate = tz.TZDateTime.from(targetDate, tz.local);

    const androidDetails = AndroidNotificationDetails(
      _remindersChannelId,
      'Daily Reminders',
      channelDescription: 'Daily logging reminders',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const details = NotificationDetails(android: androidDetails, iOS: DarwinNotificationDetails());

    final message = _getDynamicDailyMessage(targetDate);

    await _zonedScheduleSafe(
      9996,
      message.title,
      message.body,
      scheduledDate,
      details,
      matchDateTimeComponents: DateTimeComponents.time, // Repeats daily
      payload: '/',
    );
  }

  static ({String title, String body}) _getDynamicDailyMessage(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return (
          title: '✨ Fresh Week, Clear Finances',
          body: 'Take 10 seconds to log today\'s expenses and start the week mindful.'
        );
      case DateTime.tuesday:
        return (
          title: '☕ Daily Spending Check-In',
          body: 'Log your coffee, commute, or lunch to keep your financial score high.'
        );
      case DateTime.wednesday:
        return (
          title: '📊 Mid-Week Momentum',
          body: 'How are your expenses tracking this week? A quick log keeps surprises away.'
        );
      case DateTime.thursday:
        return (
          title: '⚡ 10-Second Evening Wrap',
          body: 'Got any receipts from today? Log them now to keep your streak alive.'
        );
      case DateTime.friday:
        return (
          title: '🎉 Friday Spending Wrap',
          body: 'Heading out for the weekend? Log today\'s expenses before you unplug.'
        );
      case DateTime.saturday:
        return (
          title: '🛍️ Weekend Spending Pulse',
          body: 'Keep your streak alive! Log today\'s shopping or dining in 1 tap.'
        );
      case DateTime.sunday:
      default:
        return (
          title: '🌙 Sunday Financial Reset',
          body: 'Wrap up your weekend expenses and get an effortless start to next week.'
        );
    }
  }

  Future<void> _scheduleMidMonthBudgetCheck(NotificationSettings settings) async {
    final now = DateTime.now();
    // Schedule for the 15th of the month at 10 AM
    var targetDate = DateTime(now.year, now.month, 15, 10, 0);
    
    if (now.isAfter(targetDate)) {
      targetDate = DateTime(now.year, now.month + 1, 15, 10, 0);
    }
    
    targetDate = _adjustForQuietHours(targetDate, settings);
    final scheduledDate = tz.TZDateTime.from(targetDate, tz.local);

    const androidDetails = AndroidNotificationDetails(
      _budgetChannelId,
      'Budget Alerts',
      channelDescription: 'Budget tracking alerts',
      importance: Importance.high,
      priority: Priority.high,
    );
    const details = NotificationDetails(android: androidDetails, iOS: DarwinNotificationDetails());

    await _zonedScheduleSafe(
      9997,
      'Mid-Month Check-in',
      _midMonthBody(),
      scheduledDate,
      details,
      matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime, // Repeats monthly
      payload: '/insights',
    );
  }

  Future<void> _scheduleSavingsMilestone(NotificationSettings settings) async {
    final now = DateTime.now();
    // Schedule for the 1st of the month at 9 AM to review last month
    var targetDate = DateTime(now.year, now.month, 1, 9, 0);
    
    if (now.isAfter(targetDate)) {
      targetDate = DateTime(now.year, now.month + 1, 1, 9, 0);
    }
    
    targetDate = _adjustForQuietHours(targetDate, settings);
    final scheduledDate = tz.TZDateTime.from(targetDate, tz.local);

    const androidDetails = AndroidNotificationDetails(
      _digestChannelId,
      'Savings Milestones',
      channelDescription: 'Monthly savings achievements',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const details = NotificationDetails(android: androidDetails, iOS: DarwinNotificationDetails());

    await _zonedScheduleSafe(
      9998,
      'Monthly Review',
      _monthlyReviewBody(targetDate),
      scheduledDate,
      details,
      matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime, // Repeats monthly
      payload: '/insights',
    );
  }

  DateTime _adjustForQuietHours(DateTime target, NotificationSettings settings) {
    if (!settings.quietHoursEnabled) return target;

    // Check if target is between quietHoursStart and quietHoursEnd
    // Note: This logic assumes start > end (e.g., 22:00 to 08:00) which crosses midnight
    bool isQuiet = false;
    
    final startMin = settings.quietHoursStart.hour * 60 + settings.quietHoursStart.minute;
    final endMin = settings.quietHoursEnd.hour * 60 + settings.quietHoursEnd.minute;
    final targetMin = target.hour * 60 + target.minute;

    if (startMin > endMin) {
      // Crosses midnight (e.g. 22:00 to 08:00)
      if (targetMin >= startMin || targetMin < endMin) {
        isQuiet = true;
      }
    } else {
      // Normal range (e.g. 08:00 to 18:00)
      if (targetMin >= startMin && targetMin < endMin) {
        isQuiet = true;
      }
    }

    if (isQuiet) {
      // Move to end time. If target crossed midnight but is before endMin, it's today. If it's after startMin, it's tomorrow.
      var nextDay = target;
      if (startMin > endMin && targetMin >= startMin) {
        nextDay = target.add(const Duration(days: 1));
      }
      return DateTime(nextDay.year, nextDay.month, nextDay.day, settings.quietHoursEnd.hour, settings.quietHoursEnd.minute);
    }

    return target;
  }

  static void _onNotificationTapped(NotificationResponse response) {
    if (response.payload != null && response.payload!.isNotEmpty) {
      final context = rootNavigatorKey.currentContext;
      if (context != null) {
        context.push(response.payload!);
      }
    }
  }

  Future<void> requestPermissionIfNeeded([BuildContext? context]) async {
    if (_permissionPromptInFlight || _permissionCheckedThisSession) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('has_asked_notif_permission') ?? false) {
      _permissionCheckedThisSession = true;
      return;
    }

    final dialogContext = context ?? rootNavigatorKey.currentContext;
    if (dialogContext == null || !dialogContext.mounted) return;

    _permissionPromptInFlight = true;
    try {
      // Show custom explanation bottom sheet first
      final bool? agreed = await showModalBottomSheet<bool>(
        context: dialogContext,
        isScrollControlled: true,
        backgroundColor: Theme.of(dialogContext).colorScheme.surfaceContainerLow,
        builder: (ctx) {
          final colors = Theme.of(ctx).colorScheme;
          return Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.notifications_active_rounded, size: 48, color: colors.primary),
                const SizedBox(height: 16),
                Text('Stay on top of your finances', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: colors.onSurface), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Text(
                  'Artha can send you reminders for upcoming subscriptions and budget alerts. '
                  'Would you like to enable notifications? You can manage them in settings later.',
                  style: TextStyle(fontSize: 16, color: colors.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Continue'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Not Now'),
                ),
                SizedBox(height: MediaQuery.of(ctx).padding.bottom),
              ],
            ),
          );
        },
      );

      if (agreed == true) {
        final androidImplementation = _notificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidImplementation?.requestNotificationsPermission();

        final iosImplementation = _notificationsPlugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        await iosImplementation?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      // Mark as asked regardless of choice so we don't spam the user
      await prefs.setBool('has_asked_notif_permission', true);
    } catch (e, st) {
      reportNonFatal(e, st, 'notifications.request_permission_sheet');
    } finally {
      _permissionPromptInFlight = false;
      _permissionCheckedThisSession = true;
    }
  }


  // Generates a deterministic ID from an entry string ID and day offset
  static int _getLedgerNotificationId(String entryId, int dayOffset) {
    return Object.hash(entryId, dayOffset) & 0x7FFFFFFF;
  }

  Future<void> scheduleLedgerReminders({
    required String entryId,
    required DateTime entryDate,
    required String personId,
    required String personName,
    required Money amount,
    required bool isOwedToMe,
  }) async {
    final settings = await _getSettings();
    if (!settings.ledgerRemindersEnabled || !_perEntryLedgerReminders) return;

    // We schedule 4 reminders: 30, 90, 180, 365 days after entryDate
    final offsets = [30, 90, 180, 365];
    final prefs = await SharedPreferences.getInstance();
    final curCode = prefs.getString('app_currency_code') ?? 'INR';
    final amountStr = formatCurrency(amount, curCode);
    final payload = '/ledger/person?personId=$personId';

    for (final days in offsets) {
      final id = _getLedgerNotificationId(entryId, days);
      var remindDate = entryDate.add(Duration(days: days));
      
      // Schedule at 10 AM
      remindDate = DateTime(
        remindDate.year,
        remindDate.month,
        remindDate.day,
        10,
        0,
      );
      
      remindDate = _adjustForQuietHours(remindDate, settings);

      if (remindDate.isBefore(DateTime.now())) continue;

      final tz.TZDateTime scheduledDate = tz.TZDateTime.from(remindDate, tz.local);

      final title = isOwedToMe ? 'Unsettled Ledger' : 'Payment Reminder';
      final body = isOwedToMe
          ? '$personName still owes you $amountStr — pending $days days.'
          : 'You still owe $personName $amountStr — pending $days days.';

      const androidDetails = AndroidNotificationDetails(
        _remindersChannelId,
        'Reminders',
        channelDescription: 'Reminders for subscriptions and ledger dues',
        importance: Importance.high,
        priority: Priority.high,
        color: Color(0xFF00C853),
      );
      const iosDetails = DarwinNotificationDetails();
      const details = NotificationDetails(android: androidDetails, iOS: iosDetails);

      await _zonedScheduleSafe(
        id,
        title,
        body,
        scheduledDate,
        details,
        payload: payload,
      );
    }
  }

  Future<void> cancelLedgerReminders(String entryId) async {
    final offsets = [30, 90, 180, 365];
    for (final days in offsets) {
      final id = _getLedgerNotificationId(entryId, days);
      await _notificationsPlugin.cancel(id);
    }
  }

  Future<void> scheduleRenewalReminder({
    required int id,
    required String title,
    required String name,
    required DateTime renewalDate,
    String? payload,
  }) async {
    final settings = await _getSettings();
    if (!settings.subscriptionRemindersEnabled) return;

    for (int daysBefore = 3; daysBefore >= 0; daysBefore--) {
      var reminderDate = renewalDate.subtract(Duration(days: daysBefore));
      reminderDate = DateTime(
        reminderDate.year,
        reminderDate.month,
        reminderDate.day,
        10, // 10 AM
        0,
      );
      reminderDate = _adjustForQuietHours(reminderDate, settings);

      if (reminderDate.isBefore(DateTime.now())) continue;

      final tz.TZDateTime scheduledDate = tz.TZDateTime.from(reminderDate, tz.local);

      const androidDetails = AndroidNotificationDetails(
        _remindersChannelId,
        'Reminders',
        channelDescription: 'Reminders for subscriptions and ledger dues',
        importance: Importance.high,
        priority: Priority.high,
        color: Color(0xFF00C853), // Material green A700 to match primary concept
      );
      const iosDetails = DarwinNotificationDetails();
      const details = NotificationDetails(android: androidDetails, iOS: iosDetails);

      String body;
      if (daysBefore == 0) {
        body = '⚡ $name renews today! Tap to review your budget or log the payment.';
      } else if (daysBefore == 1) {
        body = '📅 Tomorrow: $name will renew. Keep your balance prepared.';
      } else {
        body = '🔔 Upcoming bill: $name renews in $daysBefore days.';
      }

      // We need a unique ID for each of the 4 notifications so they don't overwrite
      final uniqueId = id + daysBefore; 

      await _zonedScheduleSafe(
        uniqueId,
        title,
        body,
        scheduledDate,
        details,
        payload: payload ?? '/subscriptions',
      );
    }
  }

  Future<void> cancelReminder(int id) async {
    await _notificationsPlugin.cancel(id);
  }

  Future<void> showBudgetAlert({
    required String title,
    required String body,
  }) async {
    final settings = await _getSettings();
    if (!settings.budgetAlertsEnabled) return;

    // Check if app is in foreground and on HomeScreen or InsightsScreen
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    if (lifecycleState == AppLifecycleState.resumed) {
      final context = rootNavigatorKey.currentContext;
      if (context != null && context.mounted) {
        final currentRoute = GoRouter.of(context).routerDelegate.currentConfiguration.last.matchedLocation;
        if (currentRoute == AppRoutes.home || currentRoute == AppRoutes.analytics) {
          // Subtle in-app indicator
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('$title: $body'),
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }
        }
      }
    }

    const androidDetails = AndroidNotificationDetails(
      _budgetChannelId,
      'Budget Alerts',
      channelDescription: 'Alerts when category or overall budgets exceed thresholds',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFFE53935), // Red
    );
    const iosDetails = DarwinNotificationDetails();
    const details = NotificationDetails(android: androidDetails, iOS: iosDetails);

    await _notificationsPlugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
      payload: AppRoutes.analytics,
    );
  }

  Future<void> checkBudgets({
    required dynamic ref,
    required Money amount,
    required String categoryId,
    required DateTime date,
    required Money? existingAmount,
  }) async {
    final settings = await _getSettings();
    if (!settings.budgetAlertsEnabled) return;

    // We can't rely on `monthlyExpensesProvider` inside a background process accurately since it may not be initialized.
    // Instead, query the db directly.
    final client = ref.read(supabaseClientProvider);
    final userId = client.auth.currentUser?.id;
    if (userId == null) return;

    final start = DateTime(date.year, date.month, 1);
    final end = DateTime(date.year, date.month + 1, 1);
    
    final rows = await fetchAllPaged<Map<String, dynamic>>(
      idOf: (r) => r['id'] as String,
      fetchPage: (from, to) async {
        final page = await client
            .from('expenses')
            .select('id, amount, category_id')
            .eq('user_id', userId)
            .gte('expense_date', start.toIso8601String().split('T')[0])
            .lt('expense_date', end.toIso8601String().split('T')[0])
            .order('expense_date', ascending: false)
            .order('id', ascending: false)
            .range(from, to);
        return (page as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
      },
    );

    Money currentTotal = Money.zero;
    Money currentCategoryTotal = Money.zero;
    
    for (final row in rows) {
      final amt = Money.fromSupabase(row['amount']);
      final catId = row['category_id'] as String;
      currentTotal += amt;
      if (catId == categoryId) currentCategoryTotal += amt;
    }

    final delta = existingAmount != null ? (amount - existingAmount) : amount;
    final newTotal = currentTotal + delta;
    final newCategoryTotal = currentCategoryTotal + delta;

    final budgetsRows = await client
        .from('budgets')
        .select('amount, category_id')
        .eq('user_id', userId)
        .eq('year', date.year)
        .eq('month', date.month);
        
    Money? overallBudgetAmt;
    Money? categoryBudgetAmt;
    
    for (final row in budgetsRows as List) {
      final catId = row['category_id'] as String?;
      final amt = Money.fromSupabase(row['amount']);
      if (catId == null) {
        overallBudgetAmt = amt;
      } else if (catId == categoryId) {
        categoryBudgetAmt = amt;
      }
    }

    final prefs = await SharedPreferences.getInstance();
    final curCode = prefs.getString('app_currency_code') ?? 'INR';
    // Use manually formatted string instead of DateFormat to avoid importing intl in this file.
    final monthKey = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    
    List<String> alerts = [];
    final daysLeft = DateTime(date.year, date.month + 1, 0).day - date.day;
    bool shouldHaptic = false;

    Future<void> evaluate(Money next, Money limit, String catId, String catName) async {
      if (!limit.isPositive) return;
      final key80 = 'budget_alert_${monthKey}_${catId}_80';
      final key100 = 'budget_alert_${monthKey}_${catId}_100';

      if (next >= limit) {
        if (!(prefs.getBool(key100) ?? false)) {
          shouldHaptic = true;
          await prefs.setBool(key100, true);
          alerts.add('🚨 $catName budget exceeded — ${formatCurrency(next - limit, curCode)} over.');
        }
      } else if (next >= limit.multiplyByRatio(0.8)) {
        if (!(prefs.getBool(key80) ?? false)) {
          shouldHaptic = true;
          await prefs.setBool(key80, true);
          alerts.add('⚠️ $catName budget is ${(next.ratioTo(limit) * 100).toStringAsFixed(0)}% used. ${formatCurrency(limit - next, curCode)} remaining for $daysLeft days.');
        }
      }
    }

    if (overallBudgetAmt != null) {
      await evaluate(newTotal, overallBudgetAmt, 'overall', 'Overall');
    }
    
    if (categoryBudgetAmt != null) {
      // get category name
      String catName = 'Category';
      final catRows = await client.from('categories').select('name').eq('id', categoryId).maybeSingle();
      if (catRows != null) {
        catName = catRows['name'] as String;
      }
      await evaluate(newCategoryTotal, categoryBudgetAmt, categoryId, catName);
    }

    if (alerts.isNotEmpty) {
      if (shouldHaptic) {
        AppHaptics.heavyImpact();
      }
      final body = alerts.join('\n');
      await showBudgetAlert(
        title: 'Budget Alert',
        body: body,
      );
    }
  }


  Future<void> calculateAndScheduleWeeklyDigest(WidgetRef ref) async {
    try {
      final settings = await _getSettings();
      if (!settings.weeklyDigestEnabled) {
        await _notificationsPlugin.cancel(9999);
        return;
      }

    // 1. Get user ID
    final client = ref.read(supabaseClientProvider);
    final userId = client.auth.currentUser?.id;
    if (userId == null) return;

    // 2. Fetch expenses from past 7 days (including today)
    final now = DateTime.now();
    final start = now.subtract(const Duration(days: 7));
    final end = now; // up to now
    
    // Instead of querying Supabase directly, let's use the repository to get the month, since fetchAll or custom query isn't exposed directly for range.
    // Wait, fetchMonth gets the whole month.
    // Better to query Supabase directly for the last 7 days to be efficient.
    final rows = await fetchAllPaged<Map<String, dynamic>>(
      idOf: (r) => r['id'] as String,
      fetchPage: (from, to) async {
        final page = await client
            .from('expenses')
            .select('id, amount, category_id')
            .eq('user_id', userId)
            .gte('expense_date', start.toIso8601String().split('T')[0])
            .lte('expense_date', end.toIso8601String().split('T')[0])
            .order('expense_date', ascending: false)
            .order('id', ascending: false)
            .range(from, to);
        return (page as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
      },
    );

    Money totalSpent = Money.zero;
    Map<String, Money> categoryTotals = {};
    for (final row in rows) {
      final amount = Money.fromSupabase(row['amount']);
      final catId = row['category_id'] as String;
      totalSpent += amount;
      categoryTotals[catId] = (categoryTotals[catId] ?? Money.zero) + amount;
    }

    // Find top category id
    String? topCatId;
    Money maxCatTotal = const Money.fromMinorUnits(-1);
    categoryTotals.forEach((key, val) {
      if (val > maxCatTotal) {
        maxCatTotal = val;
        topCatId = key;
      }
    });

    String? topCatName;
    if (topCatId != null) {
      final isUuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false).hasMatch(topCatId!);
      if (isUuid) {
        try {
          final catRows = await client.from('categories').select('name').eq('id', topCatId!).maybeSingle();
          if (catRows != null) {
            topCatName = catRows['name'] as String;
          }
        } catch (e, st) {
          reportNonFatal(e, st, 'notifications.weekly_digest_category');
        }
      } else {
        topCatName = topCatId![0].toUpperCase() + topCatId!.substring(1);
      }
    }

    // Calculate pace
    // Need overall monthly budget for current month
    final budgetRows = await client
        .from('budgets')
        .select('amount')
        .eq('user_id', userId)
        .eq('year', now.year)
        .eq('month', now.month)
        .isFilter('category_id', null)
        .maybeSingle();
    Money monthlyBudget = Money.zero;
    if (budgetRows != null) {
      monthlyBudget = Money.fromSupabase(budgetRows['amount']);
    }

    Money pace = Money.zero;
    if (monthlyBudget.isPositive) {
      final targetPace = monthlyBudget.multiplyByFraction(7, 30);
      pace = targetPace - totalSpent; // Positive = under pace, Negative = over pace
    }

      await scheduleWeeklyDigest(
        totalSpent: totalSpent,
        pace: pace,
        topCategory: topCatName,
      );
    } catch (e) {
      debugPrint('Failed to schedule weekly digest: $e');
    }
  }

  /// Instant notification shown when a recurring expense is auto-logged today.
  Future<void> showAutoLogged({required String name, required Money amount}) async {
    final prefs = await SharedPreferences.getInstance();
    final curCode = prefs.getString('app_currency_code') ?? 'INR';
    const androidDetails = AndroidNotificationDetails(
      _remindersChannelId,
      'Reminders',
      channelDescription: 'Reminders for subscriptions and ledger dues',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      color: Color(0xFF00C853),
    );
    await _notificationsPlugin.show(
      DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF,
      'Expense auto-logged',
      '${formatCurrency(amount, curCode)} $name was auto-logged today',
      const NotificationDetails(android: androidDetails, iOS: DarwinNotificationDetails()),
      payload: '/history',
    );
  }

  // ---------------------------------------------------------------------------
  // Smart notification helpers
  // ---------------------------------------------------------------------------

  static const bool _perEntryLedgerReminders = false;
  static const List<String> _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  final Map<String, Money> _monthTotals = {};
  Money? _overallBudget;
  String _currencySymbol = '₹';

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String _monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  /// Call after the user logs an expense so today's reminder is skipped.
  Future<void> markLoggedToday() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_logged_date', _dateKey(DateTime.now()));
    final settings = NotificationSettings.fromPrefs(prefs);
    if (settings.dailyLoggingReminderEnabled) {
      await _scheduleDailyLoggingReminder(settings);
    }
  }

  Future<void> _loadSnapshot(dynamic client, String userId) async {
    _monthTotals.clear();
    _overallBudget = null;
    final prefs = await SharedPreferences.getInstance();
    final curCode = prefs.getString('app_currency_code') ?? 'INR';
    _currencySymbol = getCurrencySymbol(curCode);

    final now = DateTime.now();
    final start = DateTime(now.year, now.month - 2, 1);
    final rows = await fetchAllPaged<Map<String, dynamic>>(
      idOf: (r) => r['id'] as String,
      fetchPage: (from, to) async {
        final page = await client
            .from('expenses')
            .select('id, amount, expense_date')
            .eq('user_id', userId)
            .gte('expense_date', _dateKey(start))
            .order('expense_date', ascending: false)
            .order('id', ascending: false)
            .range(from, to);
        return (page as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
      },
    );
    for (final row in rows) {
      final d = DateTime.tryParse(row['expense_date'].toString());
      if (d == null) continue;
      final k = _monthKey(d);
      _monthTotals[k] = (_monthTotals[k] ?? Money.zero) + Money.fromSupabase(row['amount']);
    }
    final b = await client
        .from('budgets')
        .select('amount')
        .eq('user_id', userId)
        .eq('year', now.year)
        .eq('month', now.month)
        .isFilter('category_id', null)
        .maybeSingle();
    if (b != null) _overallBudget = Money.fromSupabase(b['amount']);
  }

  String _midMonthBody() {
    final now = DateTime.now();
    final spent = _monthTotals[_monthKey(now)] ?? Money.zero;
    final dim = DateTime(now.year, now.month + 1, 0).day;
    final monthPct = now.day / dim * 100;
    final budget = _overallBudget;
    if (budget != null && budget.isPositive) {
      final usedPct = spent.ratioTo(budget) * 100;
      final projected = spent.multiplyByFraction(dim, now.day);
      if (projected <= budget) {
        return "You've spent ${usedPct.round()}% of your budget in ${monthPct.round()}% of the month. You're pacing well! ✅";
      }
      return "Pace alert: At this spend rate, you may exceed your budget by $_currencySymbol${(projected - budget).toRoundedWholeUnits()}.";
    }
    return "You've spent $_currencySymbol${spent.toRoundedWholeUnits()} so far this month. Check Insights for your breakdown!";
  }

  String _monthlyReviewBody(DateTime target) {
    final prev = DateTime(target.year, target.month - 1, 1);
    final prev2 = DateTime(target.year, target.month - 2, 1);
    final p = _monthTotals[_monthKey(prev)] ?? Money.zero;
    final p2 = _monthTotals[_monthKey(prev2)] ?? Money.zero;
    final name = _monthNames[prev.month - 1];
    if (p.isZero) return 'A new month has started! Log your expenses to build financial clarity.';
    if (p2.isZero) return "$name wrap-up: You spent $_currencySymbol${p.toRoundedWholeUnits()}. Let's make this month count! 💪";
    final other = _monthNames[prev2.month - 1];
    final diff = (p - p2).abs().toRoundedWholeUnits();
    if (p <= p2) {
      return '$name wrap-up: You spent $_currencySymbol${p.toRoundedWholeUnits()} — $_currencySymbol$diff less than $other. Great discipline! 📉';
    }
    return "$name wrap-up: $_currencySymbol${p.toRoundedWholeUnits()} spent — $_currencySymbol$diff more than $other. Let's optimize this month!";
  }

  Future<void> _scheduleEndOfMonthEncouragement(NotificationSettings settings) async {
    final now = DateTime.now();
    final dim = DateTime(now.year, now.month + 1, 0).day;
    var target = DateTime(now.year, now.month, dim - 3, 10, 0);
    final spent = _monthTotals[_monthKey(now)] ?? Money.zero;
    final budget = _overallBudget;
    if (budget == null || !budget.isPositive || spent > budget || !target.isAfter(now)) {
      await _notificationsPlugin.cancel(9995);
      return;
    }
    target = _adjustForQuietHours(target, settings);
    const androidDetails = AndroidNotificationDetails(
      _budgetChannelId,
      'Budget Alerts',
      channelDescription: 'Budget tracking alerts',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    await _zonedScheduleSafe(
      9995,
      "You're on track! 🎉",
      "3 days left in ${_monthNames[now.month - 1]} and you're still under budget! Keep it up 🎉",
      tz.TZDateTime.from(target, tz.local),
      const NotificationDetails(android: androidDetails, iOS: DarwinNotificationDetails()),
      payload: '/insights',
    );
  }

  Future<void> _scheduleLedgerSummary(dynamic client, String userId, NotificationSettings settings) async {
    final rows = await fetchAllPaged<Map<String, dynamic>>(
      idOf: (r) => r['id'] as String,
      fetchPage: (from, to) async {
        final page = await client
            .from('ledger_entries')
            .select('id, amount, direction')
            .eq('user_id', userId)
            .eq('is_settled', false)
            .order('entry_date', ascending: false)
            .order('id', ascending: false)
            .range(from, to);
        return (page as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
      },
    );
    int count = 0;
    Money total = Money.zero;
    for (final row in rows) {
      if (row['direction'] == 'settlement') continue;
      count++;
      total += Money.fromSupabase(row['amount']);
    }
    if (count == 0) {
      await _notificationsPlugin.cancel(9994);
      return;
    }
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, 10, 0);
    if (now.isAfter(target)) target = target.add(const Duration(days: 1));
    target = _adjustForQuietHours(target, settings);
    const androidDetails = AndroidNotificationDetails(
      _remindersChannelId,
      'Reminders',
      channelDescription: 'Reminders for subscriptions and ledger dues',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFF00C853),
    );
    await _zonedScheduleSafe(
      9994,
      '🤝 Pending Settlements',
      'You have $count pending settlement${count == 1 ? '' : 's'} totaling $_currencySymbol${total.toRoundedWholeUnits()}.',
      tz.TZDateTime.from(target, tz.local),
      const NotificationDetails(android: androidDetails, iOS: DarwinNotificationDetails()),
      matchDateTimeComponents: DateTimeComponents.time,
      payload: AppRoutes.ledger,
    );
  }

  Future<void> scheduleWeeklyDigest({
    required Money totalSpent,
    required Money pace,
    required String? topCategory,
  }) async {
    final settings = await _getSettings();
    if (!settings.weeklyDigestEnabled) {
      await _notificationsPlugin.cancel(9999); // 9999 is our digest ID
      return;
    }

    // Find the next target day
    DateTime now = DateTime.now();
    int currentDay = now.weekday; // 1 = Mon, 7 = Sun
    int targetDay = settings.digestDay;
    
    int daysToAdd = targetDay - currentDay;
    if (daysToAdd < 0) {
      daysToAdd += 7;
    } else if (daysToAdd == 0) {
      final todayTarget = DateTime(now.year, now.month, now.day, settings.digestTime.hour, settings.digestTime.minute);
      if (now.isAfter(todayTarget)) {
        daysToAdd += 7;
      }
    }

    var targetDate = now.add(Duration(days: daysToAdd));
    targetDate = DateTime(targetDate.year, targetDate.month, targetDate.day, settings.digestTime.hour, settings.digestTime.minute);
    
    targetDate = _adjustForQuietHours(targetDate, settings);
    final tz.TZDateTime scheduledDate = tz.TZDateTime.from(targetDate, tz.local);

    final prefs = await SharedPreferences.getInstance();
    final curCode = prefs.getString('app_currency_code') ?? 'INR';
    final paceStr = !pace.isNegative
        ? 'Under pace by ${formatCurrency(pace, curCode)}'
        : 'Over pace by ${formatCurrency(-pace, curCode)}';

    final topCatStr = topCategory != null ? 'Top spend: $topCategory' : 'No spending';

    final bodyStr = 'Total spent: ${formatCurrency(totalSpent, curCode)}\n$paceStr\n$topCatStr';

    final androidDetails = AndroidNotificationDetails(
      _digestChannelId,
      'Weekly Digest',
      channelDescription: 'Weekly summary of your spending',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      color: const Color(0xFF00C853),
      styleInformation: BigTextStyleInformation(
        bodyStr,
        contentTitle: 'Your Weekly Digest',
        summaryText: 'Spending Summary',
      ),
    );
    const iosDetails = DarwinNotificationDetails();
    final details = NotificationDetails(android: androidDetails, iOS: iosDetails);

    await _zonedScheduleSafe(
      9999, // Constant ID for weekly digest so it overwrites itself
      'Your Weekly Digest',
      bodyStr,
      scheduledDate,
      details,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      payload: '/insights',
    );
  }
}
