import 'dart:io';

import 'package:artha/core/repositories/repository_interfaces.dart';
import 'package:artha/core/supabase/supabase_provider.dart';
import 'package:artha/core/theme/app_theme.dart';
import 'package:artha/core/theme/theme_provider.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/accounts/models/account.dart';
import 'package:artha/features/accounts/repositories/account_repository.dart';
import 'package:artha/features/demo/demo_mode_service.dart';
import 'package:artha/features/incomes/models/income.dart';
import 'package:artha/features/incomes/repositories/income_repository.dart';
import 'package:artha/features/incomes/screens/incomes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyAccountRepo implements IAccountRepository {
  @override
  Future<List<Account>> fetchAll(String userId) async => const [];
  @override
  Future<List<Account>> ensureDefaultAccounts(String userId) async => const [];
  @override
  Future<Account> insert(Account account) async => account;
  @override
  Future<Account> update(Account account) async => account;
  @override
  Future<void> setArchived(String id, {required String userId, required bool isArchived}) async {}
}

class _SeededIncomeRepo implements IIncomeRepository {
  final List<Income> items;
  _SeededIncomeRepo(this.items);
  @override
  Future<List<Income>> fetchAll({required String userId}) async => items;
  @override
  Future<List<Income>> fetchMonth({required String userId, required DateTime month}) async => items;
  @override
  Future<Income> insert(Income income) async => income;
  @override
  Future<Income> update(Income income) async => income;
  @override
  Future<void> delete(String id, {String? userId}) async {}
}

void main() {
  group('Phase 2 regression & static guardrails', () {
    test('LedgerShell removes dead _navAnim and uses onSecondaryContainer FAB foreground', () {
      final src = File('lib/features/ledger/screens/ledger_shell.dart').readAsStringSync();
      expect(src.contains('_navAnim'), isFalse);
      expect(src.contains('foregroundColor: colors.onSecondaryContainer'), isTrue);
      expect(src.contains('RepaintBoundary('), isTrue);
      expect(src.contains('AppMotion.of('), isTrue);
    });

    test('PeopleScreen & AddEntryScreen use dynamic currency and no sync in build() (Q3/Q4)', () {
      final people = File('lib/features/ledger/screens/people_screen.dart').readAsStringSync();
      expect(people.contains("'INR'"), isFalse);
      expect(people.contains('AnimatedMoneyText('), isTrue);
      expect(people.contains('if (peopleAsync.hasValue)'), isFalse);

      final addEntry = File('lib/features/ledger/screens/add_entry_screen.dart').readAsStringSync();
      expect(addEntry.contains("prefixText: '₹ '"), isFalse);
      expect(addEntry.contains("Text('+₹\$amt')"), isFalse);
      expect(addEntry.contains('onAccentColor: colors.onError'), isTrue);
    });

    test('Zero hardcoded ColorScheme.dark or legacy AppTheme.*Shadow calls remain outside app_theme.dart', () {
      final libDir = Directory('lib');
      final badMatches = <String>[];
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (normalized.endsWith('lib/core/theme/app_theme.dart')) continue;
        final src = entity.readAsStringSync();
        for (final needle in [
          'ColorScheme.dark(',
          'AppTheme.indigoGlowShadow',
          'AppTheme.cardShadow',
          'AppTheme.authCardShadow',
          'AppTheme.chartPointShadow',
          'AppTheme.bottomNavShadow',
        ]) {
          if (src.contains(needle) && !src.contains('${needle}For(')) {
            badMatches.add('$normalized -> $needle');
          }
        }
      }
      expect(badMatches, isEmpty);
    });

    test('LoginScreen removes BackdropFilter sigma 60 and SignUpScreen guards _PulseBg', () {
      final login = File('lib/features/auth/screens/login_screen.dart').readAsStringSync();
      expect(login.contains('BackdropFilter'), isFalse);
      expect(login.contains('RadialGradient'), isTrue);

      final signUp = File('lib/features/auth/screens/sign_up_screen.dart').readAsStringSync();
      expect(signUp.contains('AppMotion.reduced(context)'), isTrue);
      expect(signUp.contains('RepaintBoundary('), isTrue);
    });

    test('SyncIntegritySheet guards spin animation with reduced motion', () {
      final src = File('lib/core/widgets/sync_integrity_sheet.dart').readAsStringSync();
      expect(src.contains('AppMotion.reduced(context)'), isTrue);
    });

    test('BiometricLockOverlay uses AnimatedSwitcher fade without touching lock flags', () {
      final src = File('lib/features/auth/widgets/biometric_lock_overlay.dart').readAsStringSync();
      expect(src.contains('AnimatedSwitcher('), isTrue);
      expect(src.contains("ValueKey('lock_visible')"), isTrue);
      expect(src.contains('AppMotion.of(context, AppMotion.fast)'), isTrue);
    });

    test('YearInReviewScreen uses canPop safety and capped AppMotion.counter duration', () {
      final src = File('lib/features/analytics/screens/year_in_review_screen.dart').readAsStringSync();
      expect(src.contains('canPop()'), isTrue);
      expect(src.contains('AppMotion.counter'), isTrue);
      expect(src.contains('Duration(seconds: 1)'), isFalse);
    });

    test('SettingsScreen & NotificationSettingsScreen animate conditional rows smoothly', () {
      final settings = File('lib/features/settings/screens/settings_screen.dart').readAsStringSync();
      expect(settings.contains('AnimatedSize('), isTrue);
      final notif = File('lib/features/settings/screens/notification_settings_screen.dart').readAsStringSync();
      expect(notif.contains('AnimatedSize('), isTrue);
    });

    testWidgets('IncomesScreen gives list bottom clearance above FAB (96px)', (tester) async {
      SharedPreferences.setMockInitialValues({'app_currency_code': 'INR'});
      final prefs = await SharedPreferences.getInstance();
      final income = Income(
        id: 'inc-1',
        userId: demoUserId,
        amount: const Money.fromMinorUnits(5000000),
        source: 'Salary',
        date: DateTime(2026, 12, 1),
        createdAt: DateTime(2026, 12, 1),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            demoModeActiveProvider.overrideWith((ref) => true),
            currentSessionProvider.overrideWithValue(null),
            accountRepositoryProvider.overrideWithValue(_EmptyAccountRepo()),
            incomeRepositoryProvider.overrideWithValue(_SeededIncomeRepo([income])),
          ],
          child: MaterialApp(
            theme: AppTheme.buildTheme(brightness: Brightness.dark),
            home: const IncomesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final list = tester.widget<ListView>(find.byType(ListView));
      final padding = list.padding as EdgeInsets;
      expect(padding.bottom, greaterThanOrEqualTo(96));
    });
  });
}
