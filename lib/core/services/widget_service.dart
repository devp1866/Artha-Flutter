import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import '../utils/currency_formatter.dart';

// =============================================================================
// Widget Service
// Bridge between Flutter and iOS / Android Home Screen Widgets.
// Syncs monthly total, label, budget status, category spending, and ledger.
// =============================================================================

class WidgetService {
  static const String _primaryAppGroupId = 'group.com.artha.artha';
  static const MethodChannel _nativeChannel = MethodChannel('com.artha.app/widget_native_sync');

  static const String _keyMonthTotal = 'month_total';
  static const String _keyMonthTotalFormatted = 'month_total_formatted';
  static const String _keyMonthLabel = 'month_label';
  static const String _keyBudgetRemaining = 'budget_remaining';
  static const String _keyBudgetRemainingFormatted = 'budget_remaining_formatted';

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

  // Central state cache so every update flushes a complete, coherent dataset
  static final Map<String, String> _cachedData = {
    _keyMonthTotal: '0.00',
    _keyMonthTotalFormatted: '₹0',
    _keyMonthLabel: 'Current Month',
    _keyBudgetRemaining: '0.00',
    _keyBudgetRemainingFormatted: 'No Budget',
    _keyLedgerNet: '0.00',
    _keyLedgerNetFormatted: '₹0',
    _keyLedgerStatus: 'All settled up',
    _keyLedgerReceiveFormatted: '₹0',
    _keyLedgerPayFormatted: '₹0',
    _keyCatTopName: 'No Expenses',
    _keyCatTopAmount: '₹0',
    _keyCatTopPercent: '0%',
    _keyCatTopColor: '8B5CF6',
    _keyCatItemsJson: '[]',
  };

  /// Flushes current state across native storage containers and triggers widget reloads.
  static Future<void> _flush() async {
    try {
      // 1. iOS Native Channel: writes atomic JSON file to App Group container,
      // updates UserDefaults with explicit synchronize(), and reloads all WidgetKit timelines.
      if (!kIsWeb && Platform.isIOS) {
        try {
          await _nativeChannel.invokeMethod('syncAll', {'data': _cachedData});
        } catch (_) {}
      }

      // 2. Standard HomeWidget plugin persistence
      await HomeWidget.setAppGroupId(_primaryAppGroupId);
      for (final entry in _cachedData.entries) {
        try {
          await HomeWidget.saveWidgetData<String>(entry.key, entry.value);
        } catch (_) {}
      }

      // 3. Android widget reloads
      if (!kIsWeb && Platform.isAndroid) {
        await HomeWidget.updateWidget(
          androidName: 'ArthaWidget',
          qualifiedAndroidName: 'com.artha.app.ArthaWidget',
        );
        await HomeWidget.updateWidget(
          androidName: 'ArthaQuickAddWidget',
          qualifiedAndroidName: 'com.artha.app.ArthaQuickAddWidget',
        );
        await HomeWidget.updateWidget(
          androidName: 'ArthaBudgetWidget',
          qualifiedAndroidName: 'com.artha.app.ArthaBudgetWidget',
        );
        await HomeWidget.updateWidget(
          androidName: 'ArthaLedgerWidget',
          qualifiedAndroidName: 'com.artha.app.ArthaLedgerWidget',
        );
      }
    } catch (_) {
      // Non-critical background failure
    }
  }

  /// Updates the home screen widget for the Personal Ledger sub-app.
  static Future<void> updateLedgerWidget({
    required double netBalance,
    required double youllGet,
    required double youOwe,
    String currencyCode = 'INR',
  }) async {
    try {
      final formattedNet = (netBalance == 0)
          ? formatCurrency(0, currencyCode)
          : '${netBalance > 0 ? '+' : '-'}${formatCurrency(netBalance.abs(), currencyCode)}';
      final formattedReceive = formatCurrency(youllGet, currencyCode);
      final formattedPay = formatCurrency(youOwe, currencyCode);
      final status = netBalance > 0
          ? 'People owe you'
          : (netBalance < 0 ? 'You owe' : 'All settled up');

      _cachedData[_keyLedgerNetFormatted] = formattedNet;
      _cachedData[_keyLedgerStatus] = status;
      _cachedData[_keyLedgerReceiveFormatted] = formattedReceive;
      _cachedData[_keyLedgerPayFormatted] = formattedPay;
      _cachedData[_keyLedgerNet] = netBalance.toStringAsFixed(2);

      await _flush();
    } catch (_) {}
  }

  /// Updates the home screen widgets with the latest spend and budget figures.
  static Future<void> updateMonthlyTotal({
    required double total,
    required String monthLabel,
    double? budgetRemaining,
    String currencyCode = 'INR',
  }) async {
    try {
      final formattedTotal = formatCurrency(total, currencyCode);
      final formattedRemaining = budgetRemaining != null
          ? '${formatCurrency(budgetRemaining, currencyCode)} left'
          : 'No Budget';

      _cachedData[_keyMonthTotalFormatted] = formattedTotal;
      _cachedData[_keyMonthLabel] = monthLabel;
      _cachedData[_keyBudgetRemainingFormatted] = formattedRemaining;
      _cachedData[_keyMonthTotal] = total.toStringAsFixed(2);
      if (budgetRemaining != null) {
        _cachedData[_keyBudgetRemaining] = budgetRemaining.toStringAsFixed(2);
      }

      await _flush();
    } catch (_) {}
  }

  /// Updates the Spending by Category analytics widget.
  static Future<void> updateCategoryWidget({
    required List<Map<String, dynamic>> topCategories,
    required double totalSpend,
    String currencyCode = 'INR',
  }) async {
    try {
      if (topCategories.isNotEmpty) {
        final top = topCategories.first;
        _cachedData[_keyCatTopName] = top['name'] as String;
        _cachedData[_keyCatTopAmount] = top['amount'] as String;
        final percentNum = (top['percent'] as num).toDouble();
        _cachedData[_keyCatTopPercent] = '${(percentNum * 100).toInt()}%';
        _cachedData[_keyCatTopColor] = top['color'] as String;
      } else {
        _cachedData[_keyCatTopName] = 'No Expenses';
        _cachedData[_keyCatTopAmount] = formatCurrency(0, currencyCode);
        _cachedData[_keyCatTopPercent] = '0%';
        _cachedData[_keyCatTopColor] = '8B5CF6';
      }

      _cachedData[_keyCatItemsJson] = jsonEncode(topCategories.take(4).toList());

      await _flush();
    } catch (_) {}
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
    } catch (_) {
      // Ignore if no widget installed
    }
  }
}
