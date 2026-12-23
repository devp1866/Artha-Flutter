import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import '../errors/app_error.dart';
import '../utils/currency_formatter.dart';
import '../utils/money.dart';

// =============================================================================
// Widget Service
// Bridge between Flutter and iOS / Android Home Screen Widgets.
// Syncs monthly total, label, budget status, category spending, and ledger.
// =============================================================================

class WidgetService {
  static const String _primaryAppGroupId = 'group.com.artha.artha';
  static const MethodChannel _nativeChannel =
      MethodChannel('com.artha.app/widget_native_sync');

  static const String _keyMonthTotal = 'month_total';
  static const String _keyMonthTotalFormatted = 'month_total_formatted';
  static const String _keyMonthLabel = 'month_label';
  static const String _keyBudgetRemaining = 'budget_remaining';
  static const String _keyBudgetRemainingFormatted =
      'budget_remaining_formatted';
  static const String _keyBudgetTotal = 'budget_total';
  static const String _keyBudgetPercent = 'budget_percent';
  static const String _keyBudgetStatusLabel = 'budget_status_label';
  static const String _keyBudgetHasBudget = 'budget_has_budget';

  // Personal Ledger widget keys
  static const String _keyLedgerNet = 'ledger_net';
  static const String _keyLedgerNetFormatted = 'ledger_net_formatted';
  static const String _keyLedgerStatus = 'ledger_status';
  static const String _keyLedgerReceiveFormatted = 'ledger_receive_formatted';
  static const String _keyLedgerPayFormatted = 'ledger_pay_formatted';

  // Category Analytics widget keys
  static const String _keyCatTopName = 'cat_top_name';
  static const String _keyCatTopAmount = 'cat_top_amount';
  static const String _keyCatTopPercent = 'cat_top_percent';
  static const String _keyCatTopColor = 'cat_top_color';
  static const String _keyCatItemsJson = 'cat_items_json';

  // Incremental in-memory mirror: starts empty so partial updates NEVER overwrite
  // persisted widget storage keys from other sub-features with static zeros.
  static final Map<String, String> _cachedData = {};

  /// Flushes [delta] keys across native storage containers and reloads widgets.
  static Future<void> _flush(Map<String, String> delta) async {
    if (delta.isEmpty) return;
    _cachedData.addAll(delta);

    try {
      // 1. iOS Native Channel: writes merged map to App Group container & reloads WidgetKit.
      if (!kIsWeb && Platform.isIOS) {
        try {
          await _nativeChannel.invokeMethod('syncAll', {'data': _cachedData});
        } catch (e, st) {
          reportNonFatal(e, st, 'widget_service.ios_sync');
        }
      }

      // 2. Persist ONLY updated keys so existing SharedPreferences keys stay intact
      await HomeWidget.setAppGroupId(_primaryAppGroupId);
      for (final entry in delta.entries) {
        try {
          await HomeWidget.saveWidgetData<String>(entry.key, entry.value);
        } catch (e, st) {
          reportNonFatal(e, st, 'widget_service.save_key');
        }
      }

      // 3. Reload all Android Home Screen Widgets
      if (!kIsWeb && Platform.isAndroid) {
        const receivers = [
          ('ArthaWidget', 'com.artha.app.ArthaWidget'),
          ('ArthaQuickAddWidget', 'com.artha.app.ArthaQuickAddWidget'),
          ('ArthaBudgetWidget', 'com.artha.app.ArthaBudgetWidget'),
          ('ArthaLedgerWidget', 'com.artha.app.ArthaLedgerWidget'),
          ('ArthaCategoryWidget', 'com.artha.app.ArthaCategoryWidget'),
        ];
        for (final (shortName, fqName) in receivers) {
          try {
            await HomeWidget.updateWidget(
              androidName: shortName,
              qualifiedAndroidName: fqName,
            );
          } catch (e, st) {
            reportNonFatal(e, st, 'widget_service.android_update');
          }
        }
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'widget_service.flush');
    }
  }

  /// Updates the home screen widget for the Personal Ledger sub-app.
  static Future<void> updateLedgerWidget({
    required Money netBalance,
    required Money youllGet,
    required Money youOwe,
    String currencyCode = 'INR',
  }) async {
    try {
      final formattedNet = netBalance.isZero
          ? formatCurrency(Money.zero, currencyCode)
          : '${netBalance.isPositive ? '+' : '-'}${formatCurrency(netBalance.abs(), currencyCode)}';
      final formattedReceive = formatCurrency(youllGet, currencyCode);
      final formattedPay = formatCurrency(youOwe, currencyCode);
      final status = netBalance.isPositive
          ? 'People owe you'
          : (netBalance.isNegative ? 'You owe' : 'All settled up');

      await _flush({
        _keyLedgerNetFormatted: formattedNet,
        _keyLedgerStatus: status,
        _keyLedgerReceiveFormatted: formattedReceive,
        _keyLedgerPayFormatted: formattedPay,
        _keyLedgerNet: netBalance.toDecimalString(),
      });
    } catch (e, st) {
      reportNonFatal(e, st, 'widget_service.update_ledger');
    }
  }

  /// Updates the home screen widgets with the latest spend and budget figures.
  static Future<void> updateMonthlyTotal({
    required Money total,
    required String monthLabel,
    Money? budgetRemaining,
    Money? budgetTotal,
    String currencyCode = 'INR',
  }) async {
    try {
      final formattedTotal = formatCurrency(total, currencyCode);
      final effectiveBudget = budgetTotal ??
          (budgetRemaining != null ? (total + budgetRemaining) : Money.zero);
      final hasBudget = effectiveBudget.isPositive;

      final String formattedRemaining;
      final int usedPct;
      final String statusLabel;

      if (!hasBudget) {
        formattedRemaining = 'No Budget';
        usedPct = 0;
        statusLabel = 'Set a Budget';
      } else {
        final rawRemaining = effectiveBudget - total;
        formattedRemaining = !rawRemaining.isNegative
            ? '${formatCurrency(rawRemaining, currencyCode)} left'
            : '${formatCurrency(rawRemaining.abs(), currencyCode)} over';
        usedPct = (total.ratioTo(effectiveBudget) * 100).round().clamp(0, 100);
        if (usedPct > 90) {
          statusLabel = 'Approaching Limit';
        } else if (usedPct > 75) {
          statusLabel = 'Moderate Pace';
        } else {
          statusLabel = 'Optimal Pace';
        }
      }

      final delta = <String, String>{
        _keyMonthTotalFormatted: formattedTotal,
        _keyMonthLabel: monthLabel,
        _keyBudgetRemainingFormatted: formattedRemaining,
        _keyMonthTotal: total.toDecimalString(),
        _keyBudgetTotal: effectiveBudget.toDecimalString(),
        _keyBudgetPercent: usedPct.toString(),
        _keyBudgetStatusLabel: statusLabel,
        _keyBudgetHasBudget: hasBudget ? 'true' : 'false',
      };
      if (budgetRemaining != null) {
        delta[_keyBudgetRemaining] = budgetRemaining.toDecimalString();
      } else if (hasBudget) {
        final rem = effectiveBudget - total;
        delta[_keyBudgetRemaining] =
            (rem.isNegative ? Money.zero : rem).toDecimalString();
      } else {
        delta[_keyBudgetRemaining] = '0.00';
      }

      await _flush(delta);
    } catch (e, st) {
      reportNonFatal(e, st, 'widget_service.update_monthly_total');
    }
  }

  /// Updates the Spending by Category analytics widget.
  static Future<void> updateCategoryWidget({
    required List<Map<String, dynamic>> topCategories,
    required Money totalSpend,
    String currencyCode = 'INR',
  }) async {
    try {
      final delta = <String, String>{};
      if (topCategories.isNotEmpty) {
        final top = topCategories.first;
        delta[_keyCatTopName] = top['name'] as String;
        delta[_keyCatTopAmount] = top['amount'] as String;
        final percentNum = (top['percent'] as num).toDouble();
        delta[_keyCatTopPercent] = '${(percentNum * 100).round()}%';
        delta[_keyCatTopColor] = top['color'] as String;
      } else {
        delta[_keyCatTopName] = 'No Expenses';
        delta[_keyCatTopAmount] = formatCurrency(Money.zero, currencyCode);
        delta[_keyCatTopPercent] = '0%';
        delta[_keyCatTopColor] = '8B5CF6';
      }

      delta[_keyCatItemsJson] = jsonEncode(topCategories.take(4).toList());

      await _flush(delta);
    } catch (e, st) {
      reportNonFatal(e, st, 'widget_service.update_category');
    }
  }

  /// Clears all persisted home-screen widget data on explicit sign-out so no
  /// financial figures remain visible on the launcher after logout.
  static Future<void> clearAll() async {
    _cachedData.clear();
    const blank = <String, String>{
      _keyMonthTotal: '0.00',
      _keyMonthTotalFormatted: 'Signed out',
      _keyMonthLabel: 'Artha',
      _keyBudgetRemaining: '0.00',
      _keyBudgetRemainingFormatted: '',
      _keyBudgetTotal: '0.00',
      _keyBudgetPercent: '0',
      _keyBudgetStatusLabel: 'Sign in to view',
      _keyBudgetHasBudget: 'false',
      _keyLedgerNet: '0.00',
      _keyLedgerNetFormatted: 'Signed out',
      _keyLedgerStatus: '',
      _keyLedgerReceiveFormatted: '',
      _keyLedgerPayFormatted: '',
      _keyCatTopName: 'Signed out',
      _keyCatTopAmount: '',
      _keyCatTopPercent: '0%',
      _keyCatTopColor: '8B5CF6',
      _keyCatItemsJson: '[]',
    };
    await _flush(blank);
  }

  /// Initialize widget background click listener and primary app group ID.
  static Future<void> init(Function(Uri?) onCallback) async {
    try {
      await HomeWidget.setAppGroupId(_primaryAppGroupId);

      // Check cold-start launch from home screen widget
      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (initialUri != null) {
        onCallback(initialUri);
      }

      // Listen to runtime widget clicks while app is in background/foreground
      HomeWidget.widgetClicked.listen(onCallback);
    } catch (e, st) {
      reportNonFatal(e, st, 'widget_service.init');
    }
  }
}
