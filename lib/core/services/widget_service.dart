import 'package:home_widget/home_widget.dart';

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
  static const String _keyMonthLabel = 'month_label';
  static const String _keyBudgetRemaining = 'budget_remaining';

  /// Updates the home screen widgets with the latest spend and budget figures.
  /// Call after expense insert, update, or delete.
  static Future<void> updateMonthlyTotal({
    required double total,
    required String monthLabel,
    double? budgetRemaining,
  }) async {
    try {
      await HomeWidget.saveWidgetData<double>(_keyMonthTotal, total);
      await HomeWidget.saveWidgetData<String>(_keyMonthLabel, monthLabel);
      if (budgetRemaining != null) {
        await HomeWidget.saveWidgetData<double>(
            _keyBudgetRemaining, budgetRemaining);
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
      HomeWidget.widgetClicked.listen(onCallback);
    } catch (_) {
      // Ignore if no widget installed
    }
  }
}
