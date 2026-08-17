import 'package:home_widget/home_widget.dart';

// =============================================================================
// Widget Service
// Bridge between Flutter and the Android home screen widget.
// Saves the current month's total to SharedPreferences and triggers a widget
// refresh so the OS redraws it with the latest value.
// =============================================================================

class WidgetService {
  static const String _appGroupId = 'com.artha.app.widget';
  static const String _androidWidgetName = 'ArthaWidget';
  static const String _keyMonthTotal = 'month_total';
  static const String _keyMonthLabel = 'month_label';

  /// Updates the home screen widget with the current month's total spend.
  /// Call after every expense insert, update, or delete.
  static Future<void> updateMonthlyTotal({
    required double total,
    required String monthLabel, // e.g. "August 2025"
  }) async {
    try {
      await HomeWidget.saveWidgetData<double>(_keyMonthTotal, total);
      await HomeWidget.saveWidgetData<String>(_keyMonthLabel, monthLabel);
      await HomeWidget.updateWidget(
        androidName: _androidWidgetName,
        qualifiedAndroidName: '$_appGroupId.$_androidWidgetName',
      );
    } catch (_) {
      // Widget update failures are non-critical — swallow silently
    }
  }

  /// Initialize the widget background click handler.
  /// Call once at startup so "Add Expense" taps from the widget are handled.
  static Future<void> init(Function(Uri?) onCallback) async {
    try {
      await HomeWidget.setAppGroupId(_appGroupId);
      HomeWidget.widgetClicked.listen(onCallback);
    } catch (_) {
      // No widget installed — ignore
    }
  }
}
