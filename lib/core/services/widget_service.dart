import 'dart:convert';
import 'package:home_widget/home_widget.dart';
import '../utils/currency_formatter.dart';

// =============================================================================
// Widget Service
// Bridge between Flutter and iOS / Android Home Screen Widgets.
// Syncs current month total, label, budget status, category spending, and ledger.
// =============================================================================

class WidgetService {
  static const String _primaryAppGroupId = 'group.com.artha.artha';
  static const String _secondaryAppGroupId = 'group.com.artha.app';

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

  /// Helper to safely save a key-value pair across both App Group containers.
  static Future<void> _saveSharedData(String key, String value) async {
    for (final group in [_primaryAppGroupId, _secondaryAppGroupId]) {
      try {
        await HomeWidget.setAppGroupId(group);
        await HomeWidget.saveWidgetData<String>(key, value);
      } catch (_) {}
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

      await _saveSharedData(_keyLedgerNetFormatted, formattedNet);
      await _saveSharedData(_keyLedgerStatus, status);
      await _saveSharedData(_keyLedgerReceiveFormatted, formattedReceive);
      await _saveSharedData(_keyLedgerPayFormatted, formattedPay);
      await _saveSharedData(_keyLedgerNet, netBalance.toStringAsFixed(2));

      await HomeWidget.updateWidget(
        androidName: 'ArthaLedgerWidget',
        qualifiedAndroidName: 'com.artha.app.ArthaLedgerWidget',
        iOSName: 'ArthaLedgerWidget',
      );
    } catch (_) {
      // Widget update failures are non-critical
    }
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

      await _saveSharedData(_keyMonthTotalFormatted, formattedTotal);
      await _saveSharedData(_keyMonthLabel, monthLabel);
      await _saveSharedData(_keyBudgetRemainingFormatted, formattedRemaining);
      await _saveSharedData(_keyMonthTotal, total.toStringAsFixed(2));
      if (budgetRemaining != null) {
        await _saveSharedData(_keyBudgetRemaining, budgetRemaining.toStringAsFixed(2));
      }

      // Update Spend Widget
      await HomeWidget.updateWidget(
        androidName: 'ArthaWidget',
        qualifiedAndroidName: 'com.artha.app.ArthaWidget',
        iOSName: 'ArthaSpendWidget',
      );

      // Update Quick Actions Widget
      await HomeWidget.updateWidget(
        androidName: 'ArthaQuickAddWidget',
        qualifiedAndroidName: 'com.artha.app.ArthaQuickAddWidget',
        iOSName: 'ArthaQuickAddWidget',
      );

      // Update Budget Pulse Widget
      await HomeWidget.updateWidget(
        androidName: 'ArthaBudgetWidget',
        qualifiedAndroidName: 'com.artha.app.ArthaBudgetWidget',
        iOSName: 'ArthaBudgetWidget',
      );
    } catch (_) {
      // Widget update failures are non-critical
    }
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
        await _saveSharedData(_keyCatTopName, top['name'] as String);
        await _saveSharedData(_keyCatTopAmount, top['amount'] as String);
        final percentNum = (top['percent'] as num).toDouble();
        await _saveSharedData(_keyCatTopPercent, '${(percentNum * 100).toInt()}%');
        await _saveSharedData(_keyCatTopColor, top['color'] as String);
      } else {
        await _saveSharedData(_keyCatTopName, 'No Expenses');
        await _saveSharedData(_keyCatTopAmount, formatCurrency(0, currencyCode));
        await _saveSharedData(_keyCatTopPercent, '0%');
        await _saveSharedData(_keyCatTopColor, '8B5CF6');
      }

      await _saveSharedData(_keyCatItemsJson, jsonEncode(topCategories.take(4).toList()));

      await HomeWidget.updateWidget(
        iOSName: 'ArthaCategoryWidget',
      );
    } catch (_) {
      // Widget update failures are non-critical
    }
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
