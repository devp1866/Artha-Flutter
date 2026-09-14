import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:go_router/go_router.dart';
import '../router/app_router.dart';
import '../../features/settings/providers/notification_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../supabase/supabase_provider.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String _remindersChannelId = 'reminders_channel';
  static const String _budgetChannelId = 'budget_channel';
  static const String _digestChannelId = 'digest_channel';

  Future<void> init() async {
    tz.initializeTimeZones();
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
  }

  Future<void> checkColdStartDeepLink(WidgetRef ref) async {
    final details = await _notificationsPlugin.getNotificationAppLaunchDetails();
    if (details != null && details.didNotificationLaunchApp && details.notificationResponse?.payload != null) {
      ref.read(pendingDeepLinkProvider.notifier).state = details.notificationResponse!.payload;
    }
  }

  Future<bool> areNotificationsEnabled() async {
    final androidImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      return (await androidImpl.areNotificationsEnabled()) ?? false;
    }
    // For iOS, the flutter_local_notifications plugin doesn't expose a simple synchronous areNotificationsEnabled without triggering a prompt if not asked.
    // However, it does not throw. 
    return true; // Simplification since iOS prompts are strict.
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
      final subRows = await client
          .from('subscriptions')
          .select()
          .eq('user_id', userId)
          .eq('is_active', true);
      
      for (final row in subRows as List) {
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

    // 2. Reschedule Ledger Reminders
    if (settings.ledgerRemindersEnabled) {
      final ledgerRows = await client
          .from('ledger_entries')
          .select('*, ledger_people(name)')
          .eq('user_id', userId)
          .eq('is_settled', false);
          
      for (final row in ledgerRows as List) {
        final rawDate = row['entry_date'];
        if (rawDate == null) continue; // skip entries with no date
        final date = DateTime.tryParse(rawDate.toString());
        if (date == null) continue; // skip unparseable dates
        final amount = double.parse(row['amount'].toString());
        final directionStr = row['direction'] as String;
        final isOwedToMe = directionStr == 'gave';
        final personId = row['person_id'] as String;
        final personData = row['ledger_people'];
        if (personData == null) continue;
        final personName = personData['name'] as String;
        final idStr = row['id'] as String;

        await scheduleLedgerReminders(
          entryId: idStr,
          entryDate: date,
          personId: personId,
          personName: personName,
          amount: amount,
          isOwedToMe: isOwedToMe,
        );
      }
    }
    
    // 3. New Notification Types
    if (settings.dailyLoggingReminderEnabled) {
      await _scheduleDailyLoggingReminder(settings);
    } else {
      await _notificationsPlugin.cancel(9996);
    }

    if (settings.midMonthBudgetCheckEnabled) {
      // In a real app we'd calculate pace here, but for simplicity we'll just schedule it
      // Let's call the calculation logic if needed, or simply schedule a generic mid-month reminder
      await _scheduleMidMonthBudgetCheck(settings);
    } else {
      await _notificationsPlugin.cancel(9997);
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
    final now = DateTime.now();
    var targetDate = DateTime(now.year, now.month, now.day, settings.dailyLoggingTime.hour, settings.dailyLoggingTime.minute);
    
    if (now.isAfter(targetDate)) {
      targetDate = targetDate.add(const Duration(days: 1));
    }
    
    targetDate = _adjustForQuietHours(targetDate, settings);
    final scheduledDate = tz.TZDateTime.from(targetDate, tz.local);

    final androidDetails = AndroidNotificationDetails(
      _remindersChannelId,
      'Daily Reminders',
      channelDescription: 'Daily logging reminders',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    final details = NotificationDetails(android: androidDetails, iOS: const DarwinNotificationDetails());

    await _notificationsPlugin.zonedSchedule(
      9996,
      'Log Your Expenses',
      'Don\'t forget to log today\'s expenses to stay on track!',
      scheduledDate,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time, // Repeats daily
      payload: '/',
    );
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

    final androidDetails = AndroidNotificationDetails(
      _budgetChannelId,
      'Budget Alerts',
      channelDescription: 'Budget tracking alerts',
      importance: Importance.high,
      priority: Priority.high,
    );
    final details = NotificationDetails(android: androidDetails, iOS: const DarwinNotificationDetails());

    await _notificationsPlugin.zonedSchedule(
      9997,
      'Mid-Month Check-in',
      'We\'re halfway through the month. Check your budget pace!',
      scheduledDate,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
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

    final androidDetails = AndroidNotificationDetails(
      _digestChannelId,
      'Savings Milestones',
      channelDescription: 'Monthly savings achievements',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    final details = NotificationDetails(android: androidDetails, iOS: const DarwinNotificationDetails());

    await _notificationsPlugin.zonedSchedule(
      9998,
      'Monthly Review',
      'A new month has started! Let\'s see how much you saved last month.',
      scheduledDate,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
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
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('has_asked_notif_permission') ?? false) return;

    final dialogContext = context ?? rootNavigatorKey.currentContext;
    if (dialogContext == null || !dialogContext.mounted) return;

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
    required double amount,
    required bool isOwedToMe,
  }) async {
    final settings = await _getSettings();
    if (!settings.ledgerRemindersEnabled) return;

    // We schedule 4 reminders: 30, 90, 180, 365 days after entryDate
    final offsets = [30, 90, 180, 365];
    final amountStr = '₹${amount.toStringAsFixed(0)}';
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

      await _notificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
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
        body = 'Your $name subscription renews today.';
      } else if (daysBefore == 1) {
        body = 'Your $name subscription renews tomorrow.';
      } else {
        body = 'Your $name subscription renews in $daysBefore days.';
      }

      // We need a unique ID for each of the 4 notifications so they don't overwrite
      final uniqueId = id + daysBefore; 

      await _notificationsPlugin.zonedSchedule(
        uniqueId,
        title,
        body,
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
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
      if (context != null) {
        final currentRoute = GoRouter.of(context).routerDelegate.currentConfiguration.last.matchedLocation;
        if (currentRoute == AppRoutes.home || currentRoute == AppRoutes.analytics) {
          // Subtle in-app indicator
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
    );
  }

  Future<void> checkBudgets({
    required dynamic ref,
    required double amount,
    required String categoryId,
    required DateTime date,
    required double? existingAmount,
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
    
    final rows = await client
        .from('expenses')
        .select('amount, category_id')
        .eq('user_id', userId)
        .gte('expense_date', start.toIso8601String().split('T')[0])
        .lt('expense_date', end.toIso8601String().split('T')[0]);

    double currentTotal = 0;
    double currentCategoryTotal = 0;
    
    for (final row in rows as List) {
      final amt = double.parse(row['amount'].toString());
      final catId = row['category_id'] as String;
      currentTotal += amt;
      if (catId == categoryId) currentCategoryTotal += amt;
    }

    final newTotal = currentTotal + (existingAmount != null ? (amount - existingAmount) : amount);
    final newCategoryTotal = currentCategoryTotal + (existingAmount != null ? (amount - existingAmount) : amount);

    final budgetsRows = await client
        .from('budgets')
        .select('amount, category_id')
        .eq('user_id', userId);
        
    double? overallBudgetAmt;
    double? categoryBudgetAmt;
    
    for (final row in budgetsRows as List) {
      final catId = row['category_id'] as String?;
      final amt = double.parse(row['amount'].toString());
      if (catId == null) {
        overallBudgetAmt = amt;
      } else if (catId == categoryId) {
        categoryBudgetAmt = amt;
      }
    }

    final prefs = await SharedPreferences.getInstance();
    // Use manually formatted string instead of DateFormat to avoid importing intl in this file.
    final monthKey = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    
    List<String> alerts = [];
    bool shouldHaptic = false;

    Future<void> evaluate(double next, double limit, String catId, String catName) async {
      if (limit <= 0) return;
      final key80 = 'budget_alert_${monthKey}_${catId}_80';
      final key100 = 'budget_alert_${monthKey}_${catId}_100';

      if (next >= limit) {
        if (!(prefs.getBool(key100) ?? false)) {
          shouldHaptic = true;
          await prefs.setBool(key100, true);
          alerts.add("100% of $catName budget");
        }
      } else if (next >= limit * 0.8) {
        if (!(prefs.getBool(key80) ?? false)) {
          shouldHaptic = true;
          await prefs.setBool(key80, true);
          alerts.add("${(next/limit*100).toStringAsFixed(0)}% of $catName budget");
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
        HapticFeedback.heavyImpact();
      }
      final body = "You've used ${alerts.join(' and ')} this month.";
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
    final rows = await client
        .from('expenses')
        .select('amount, category_id')
        .eq('user_id', userId)
        .gte('expense_date', start.toIso8601String().split('T')[0])
        .lte('expense_date', end.toIso8601String().split('T')[0]);
        
    double totalSpent = 0;
    Map<String, double> categoryTotals = {};
    for (final row in rows as List) {
      final amount = double.parse(row['amount'].toString());
      final catId = row['category_id'] as String;
      totalSpent += amount;
      categoryTotals[catId] = (categoryTotals[catId] ?? 0) + amount;
    }

    // Find top category id
    String? topCatId;
    double maxCatTotal = -1;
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
        } catch (_) {}
      } else {
        topCatName = topCatId![0].toUpperCase() + topCatId!.substring(1);
      }
    }

    // Calculate pace
    // Need overall monthly budget
    final budgetRows = await client.from('budgets').select('amount').eq('user_id', userId).isFilter('category_id', null).maybeSingle();
    double monthlyBudget = 0;
    if (budgetRows != null) {
      monthlyBudget = double.parse(budgetRows['amount'].toString());
    }

    double pace = 0;
    if (monthlyBudget > 0) {
      final targetPace = (monthlyBudget / 30) * 7;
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

  Future<void> scheduleWeeklyDigest({
    required double totalSpent,
    required double pace,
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

    final paceStr = pace >= 0 
        ? 'Under pace by ₹${pace.toStringAsFixed(0)}' 
        : 'Over pace by ₹${(-pace).toStringAsFixed(0)}';
        
    final topCatStr = topCategory != null ? 'Top spend: $topCategory' : 'No spending';

    final bodyStr = 'Total spent: ₹${totalSpent.toStringAsFixed(0)}\n$paceStr\n$topCatStr';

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

    await _notificationsPlugin.zonedSchedule(
      9999, // Constant ID for weekly digest so it overwrites itself
      'Your Weekly Digest',
      bodyStr, // This is the collapsed text (might be truncated on some devices, but BigTextStyle shows full)
      scheduledDate,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      payload: '/insights', // Tap opens insights
    );
  }
}
