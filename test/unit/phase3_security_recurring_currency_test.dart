import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/utils/currency_formatter.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/settings/models/recurring_expense.dart';
import 'package:artha/features/subscriptions/models/subscription.dart';
import 'package:artha/features/subscriptions/providers/subscription_provider.dart';

void main() {
  group('RecurringExpense Lifecycle & Subscription Price Changes', () {
    test('RecurringExpense models isActive default and copyWith cleanly', () {
      final rec = RecurringExpense.fromMap({
        'id': 'rec-1',
        'user_id': 'u1',
        'name': 'Rent',
        'category_id': 'bills',
        'amount': 18000,
        'frequency': 'monthly',
        'next_date': '2026-12-01',
        'is_active': 0,
        'created_at': '2026-11-01T00:00:00Z',
      });
      expect(rec.isActive, isFalse);
      final resumed = rec.copyWith(isActive: true);
      expect(resumed.isActive, isTrue);
      expect(resumed.toInsertMap()['is_active'], isTrue);
    });

    test('detects subscription price increase from cache and expense history', () {
      final subs = [
        Subscription(
          id: 's1',
          userId: 'u1',
          name: 'Spotify',
          amount: Money.fromMajor(149),
          categoryId: 'entertainment',
          billingCycle: 'monthly',
          nextRenewalDate: DateTime(2026, 12, 3),
          isActive: true,
        ),
        Subscription(
          id: 's2',
          userId: 'u1',
          name: 'iCloud',
          amount: Money.fromMajor(219),
          categoryId: 'bills',
          billingCycle: 'monthly',
          nextRenewalDate: DateTime(2026, 12, 10),
          isActive: true,
        ),
      ];

      final historicalExpenses = [
        Expense(
          id: 'e-sub',
          userId: 'u1',
          categoryId: 'bills',
          amount: Money.fromMajor(199),
          date: DateTime(2026, 11, 10),
          note: 'Subscription: iCloud',
          createdAt: DateTime(2026, 11, 10),
        ),
      ];

      final changes = computeSubscriptionPriceChanges(
        subs: subs,
        cachedChanges: {
          's1': (previousAmount: Money.fromMajor(119), changedAt: DateTime(2026, 11, 1)),
        },
        historicalExpenses: historicalExpenses,
      );

      expect(changes['s1']?.previousAmount, Money.fromMajor(119));
      expect(changes['s1']?.isIncrease, isTrue);
      expect(changes['s2']?.previousAmount, Money.fromMajor(199));
      expect(changes['s2']?.delta, Money.fromMajor(20));
    });
  });

  group('Currency Inference & Year-In-Review Formatting', () {
    test('infers default currency accurately from device locale', () {
      expect(inferCurrencyFromLocale(const Locale('en', 'IN')), 'INR');
      expect(inferCurrencyFromLocale(const Locale('en', 'US')), 'USD');
      expect(inferCurrencyFromLocale(const Locale('en', 'GB')), 'GBP');
      expect(inferCurrencyFromLocale(const Locale('de', 'DE')), 'EUR');
      expect(inferCurrencyFromLocale(const Locale('ja', 'JP')), 'JPY');
      expect(inferCurrencyFromLocale(const Locale('hi')), 'INR');
    });

    test('formatCurrencyWhole respects selected currency and privacy masking', () {
      expect(formatCurrencyWhole(Money.fromMajor(125000), 'INR'), '₹1,25,000');
      expect(formatCurrencyWhole(Money.fromMajor(1250), 'USD'), r'$1,250');
      expect(formatCurrencyWhole(Money.fromMajor(500), 'INR', isMasked: true), '₹••••••');
    });
  });

  group('CI & iOS Privacy/AppStore (PA) Preflight Checks', () {
    test('iOS PrivacyInfo.xcprivacy, Podfile >= 15.5, Info.plist & Xcode project stay valid', () {
      final podfile = File('ios/Podfile').readAsStringSync();
      expect(podfile.contains("platform :ios, '15.5'"), isTrue);
      expect(
        podfile.contains("IPHONEOS_DEPLOYMENT_TARGET'] = '15.5'"),
        isTrue,
      );

      final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(infoPlist.contains('NSCameraUsageDescription'), isTrue);
      expect(infoPlist.contains('NSPhotoLibraryUsageDescription'), isTrue);
      expect(infoPlist.contains('NSFaceIDUsageDescription'), isTrue);
      expect(infoPlist.contains('ITSAppUsesNonExemptEncryption'), isTrue);

      final privacyFile = File('ios/Runner/PrivacyInfo.xcprivacy');
      expect(privacyFile.existsSync(), isTrue);
      final privacy = privacyFile.readAsStringSync();
      expect(privacy.contains('NSPrivacyAccessedAPICategoryUserDefaults'), isTrue);
      expect(privacy.contains('NSPrivacyAccessedAPICategoryFileTimestamp'), isTrue);
      expect(privacy.contains('CA92.1'), isTrue);
      expect(privacy.contains('C617.1'), isTrue);

      final pbxproj =
          File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
      expect(pbxproj.contains('PrivacyInfo.xcprivacy in Resources'), isTrue);
      expect(
        pbxproj.contains('ArthaWidgets.appex in Embed Foundation Extensions'),
        isTrue,
      );
      expect(pbxproj.contains('IPHONEOS_DEPLOYMENT_TARGET = 15.5;'), isTrue);
      expect(
        pbxproj.contains('FlutterGeneratedPluginSwiftPackage in Frameworks'),
        isTrue,
      );
      expect(
        pbxproj.contains(
          'XCLocalSwiftPackageReference "Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage"',
        ),
        isTrue,
      );
      expect(
        RegExp(r'IPHONEOS_DEPLOYMENT_TARGET\s*=\s*(?:[1-9]|1[0-4])\.').hasMatch(pbxproj),
        isFalse,
      );

      final appFrameworkInfo =
          File('ios/Flutter/AppFrameworkInfo.plist').readAsStringSync();
      expect(appFrameworkInfo.contains('MinimumOSVersion'), isFalse);

      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle.contains('maxOf(flutter.minSdkVersion, 21)'), isTrue);
      expect(gradle.contains('key.properties'), isTrue);
      expect(gradle.contains('requireReleaseSigning'), isTrue);
      expect(File('android/key.properties.example').existsSync(), isTrue);

      final releaseAndroidWorkflow =
          File('.github/workflows/release_android.yml').readAsStringSync();
      expect(releaseAndroidWorkflow.contains('apksigner'), isTrue);
      expect(releaseAndroidWorkflow.contains('Android Debug'), isTrue);
      expect(releaseAndroidWorkflow.contains('version.json'), isTrue);

      final gradleWrapper =
          File('android/gradle/wrapper/gradle-wrapper.properties')
              .readAsStringSync();
      expect(gradleWrapper.contains('gradle-9.5.0-all.zip'), isTrue);

      final settingsGradle =
          File('android/settings.gradle.kts').readAsStringSync();
      expect(
        settingsGradle.contains('id("com.android.application") version "9.1.1"'),
        isTrue,
      );

      final proguard = File('android/app/proguard-rules.pro').readAsStringSync();
      expect(proguard.contains('com.google.mlkit'), isTrue);

      final ciWorkflow = File('.github/workflows/ci.yml').readAsStringSync();
      expect(ciWorkflow.contains('ios_pa_checks'), isTrue);
      expect(ciWorkflow.contains('android_build_check'), isTrue);
      expect(ciWorkflow.contains('--enable-swift-package-manager'), isTrue);

      final iosWorkflow =
          File('.github/workflows/build_ios.yml').readAsStringSync();
      expect(iosWorkflow.contains('PrivacyInfo.xcprivacy'), isTrue);
      expect(iosWorkflow.contains('--enable-swift-package-manager'), isTrue);
      expect(iosWorkflow.contains('--no-enable-swift-package-manager'), isFalse);
      expect(iosWorkflow.contains('ArthaWidgets.appex/Info.plist'), isTrue);
    });

    test('expense mutation callers bump expenseDataVersionProvider for live History refresh', () {
      for (final filePath in [
        'lib/features/expenses/screens/add_expense_screen.dart',
        'lib/features/history/screens/catch_up_screen.dart',
        'lib/features/expenses/providers/expense_preset_provider.dart',
        'lib/core/services/recurring_processor_service.dart',
        'lib/core/services/backup_service.dart',
        'lib/features/history/providers/history_paginated_provider.dart',
      ]) {
        final content = File(filePath).readAsStringSync();
        expect(
          content.contains('expenseDataVersionProvider'),
          isTrue,
          reason: '$filePath must reference expenseDataVersionProvider',
        );
      }
    });
  });
}
