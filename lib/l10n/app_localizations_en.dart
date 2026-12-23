// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Artha';

  @override
  String get homeTitle => 'Home';

  @override
  String get historyTitle => 'History';

  @override
  String get insightsTitle => 'Insights';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get accountsTitle => 'Accounts';

  @override
  String get incomesTitle => 'Income & Cash Flow';

  @override
  String get addExpense => 'Add Expense';

  @override
  String get quickAdd => 'Quick Add';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get retry => 'Retry';

  @override
  String get safeToSpendToday => 'Safe to spend today';

  @override
  String get incomeLabel => 'Income';

  @override
  String get spentLabel => 'Spent';

  @override
  String get balanceLabel => 'Balance';

  @override
  String get savedLabel => 'Saved';

  @override
  String get repeatLastSalary => 'Repeat last salary';

  @override
  String get tryDemoMode => 'Try with sample data';

  @override
  String get demoBannerText => 'Demo Mode • Sample data stays on device';

  @override
  String get exitDemo => 'Exit Demo';

  @override
  String get languageTitle => 'Language';

  @override
  String get systemDefault => 'System Default';

  @override
  String get offlineNotice =>
      'No internet connection. Your changes stay safely saved on this device.';

  @override
  String get emptyExpenses => 'No expenses yet';

  @override
  String get loadError => 'Unable to load data.';
}
