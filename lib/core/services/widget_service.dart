import 'package:home_widget/home_widget.dart';
import '../utils/currency_formatter.dart';

// =============================================================================
// Widget Service
// Bridge between Flutter and Android Home Screen Widgets.
// Syncs current month total, label, and budget status across all widget sizes:
// - ArthaWidget (3x2 Medium)
// - ArthaQuickAddWidget (2x1 Compact)
// - ArthaBudgetWidget (4x2 Expanded)
// =============================================================================

class WidgetService {
  static const String _appGroupId = 'com.artha.app.widget';
  static const String _keyMonthTotal = 'month_total';
  static const String _keyMonthTotalFormatted = 'month_total_formatted';
  static const String _keyMonthLabel = 'month_label';
  static const String _keyBudgetRemaining = 'budget_remaining';
  static const String _keyBudgetRemainingFormatted = 'budget_remaining_formatted';

  /// Updates the home screen widgets with the latest spend and budget figures.
  /// Call after expense insert, update, or delete.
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

      await HomeWidget.saveWidgetData<String>(_keyMonthTotalFormatted, formattedTotal);
      await HomeWidget.saveWidgetData<String>(_keyMonthLabel, monthLabel);
      await HomeWidget.saveWidgetData<String>(_keyBudgetRemainingFormatted, formattedRemaining);

      // Legacy fallback keys
      await HomeWidget.saveWidgetData<String>(_keyMonthTotal, total.toStringAsFixed(2));
      if (budgetRemaining != null) {
        await HomeWidget.saveWidgetData<String>(_keyBudgetRemaining, budgetRemaining.toStringAsFixed(2));
      }

      // Update Medium 3x2 Widget
      await HomeWidget.updateWidget(
        androidName: 'ArthaWidget',
        qualifiedAndroidName: 'com.artha.app.ArthaWidget',
      );

      // Update Compact 2x1 Quick Add Widget
      await HomeWidget.updateWidget(
        androidName: 'ArthaQuickAddWidget',
        qualifiedAndroidName: 'com.artha.app.ArthaQuickAddWidget',
      );

      // Update Expanded 4x2 Budget Pulse Widget
      await HomeWidget.updateWidget(
        androidName: 'ArthaBudgetWidget',
        qualifiedAndroidName: 'com.artha.app.ArthaBudgetWidget',
      );
    } catch (_) {
      // Widget update failures are non-critical
    }
  }

  /// Initialize widget background click listener and app group ID.
  static Future<void> init(Function(Uri?) onCallback) async {
    try {
      await HomeWidget.setAppGroupId(_appGroupId);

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
