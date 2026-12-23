import 'dart:io';

import 'package:artha/core/bootstrap/startup_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CI and Android/iOS startup regression checks', () {
    test('pgTAP suite avoids non-existent row_level_security_is() and keeps plan(21)', () {
      final sql = File('supabase/tests/database/rls_tenancy.test.sql')
          .readAsStringSync();
      expect(sql.contains('row_level_security_is('), isFalse);
      expect(sql.contains('SELECT plan(21);'), isTrue);
      for (final table in [
        'expenses',
        'tags',
        'expense_tags',
        'ledger_entries',
        'budgets',
        'accounts',
        'incomes',
      ]) {
        expect(
          sql.contains("c.relname = '$table'"),
          isTrue,
          reason: 'Expected pg_class.relrowsecurity check for $table',
        );
      }
    });

    test('build_ios.yml runs on macos-26 for Xcode 26 / iOS 26 SDK (connectivity_plus 7.3+)', () {
      final yml = File('.github/workflows/build_ios.yml').readAsStringSync();
      expect(yml.contains('runs-on: macos-15'), isFalse);
      expect(yml.contains('runs-on: macos-26'), isTrue);
    });

    test('Android ProGuard keeps SQLCipher 4 (net.zetetic) and sqflite_sqlcipher classes', () {
      final proguard =
          File('android/app/proguard-rules.pro').readAsStringSync();
      expect(proguard.contains('net.zetetic.database.sqlcipher.**'), isTrue);
      expect(proguard.contains('com.davidmartos96.sqflite_sqlcipher.**'), isTrue);
    });

    test('Android minSdk matches flutter_secure_storage 10.3.4 requirement (API 23+)', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle.contains('maxOf(flutter.minSdkVersion, 23)'), isTrue);
      expect(gradle.contains('maxOf(flutter.minSdkVersion, 21)'), isFalse);
    });

    test('SecureStorage removes deprecated encryptedSharedPreferences option', () {
      final src = File('lib/core/security/secure_storage_service.dart')
          .readAsStringSync();
      expect(src.contains('encryptedSharedPreferences'), isFalse);
    });

    test('main.dart guards startup with runStartupSequence and StartupErrorApp', () {
      final mainSrc = File('lib/main.dart').readAsStringSync();
      expect(mainSrc.contains('runStartupSequence'), isTrue);
      expect(mainSrc.contains('StartupErrorApp'), isTrue);
    });
  });

  group('Startup guard behavior', () {
    test('rejects empty or invalid Supabase config without echoing values', () {
      expect(
        () => validateSupabaseConfig(url: '', anonKey: 'secret-key-value'),
        throwsA(
          isA<StartupFailure>()
              .having((f) => f.stage, 'stage', 'config')
              .having(
                (f) => f.message.contains('secret-key-value'),
                'echoes key',
                isFalse,
              ),
        ),
      );
      expect(
        () => validateSupabaseConfig(
          url: 'not-a-url',
          anonKey: 'secret-key-value',
        ),
        throwsA(isA<StartupFailure>().having((f) => f.stage, 'stage', 'config')),
      );
      expect(
        () => validateSupabaseConfig(
          url: 'https://example.supabase.co',
          anonKey: '   ',
        ),
        throwsA(
          isA<StartupFailure>()
              .having((f) => f.stage, 'stage', 'config')
              .having(
                (f) => f.message.contains('example.supabase.co'),
                'echoes url',
                isFalse,
              ),
        ),
      );
    });

    test('degrades gracefully when notifications or entitlements throw', () async {
      final reported = <String>[];
      final result = await runStartupSequence<String>(
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'anon-test',
        initializeSupabase: () async {},
        initializeNotifications: () async => throw StateError('notif boom'),
        initializeEntitlements: () async => throw StateError('entitlement boom'),
        openLocalStore: () async => 'db-ready',
        onNonFatal: (_, __, ctx) => reported.add(ctx),
      );
      expect(result, 'db-ready');
      expect(reported, ['startup.notifications', 'startup.entitlements']);
    });

    test('maps Supabase and local store errors into safe StartupFailure', () async {
      await expectLater(
        () => runStartupSequence<String>(
          supabaseUrl: 'https://example.supabase.co',
          supabaseAnonKey: 'anon-test',
          initializeSupabase: () async => throw StateError('raw-token-123'),
          initializeNotifications: () async {},
          initializeEntitlements: () async {},
          openLocalStore: () async => 'unused',
          onNonFatal: (_, __, ___) {},
        ),
        throwsA(
          isA<StartupFailure>()
              .having((f) => f.stage, 'stage', 'supabase')
              .having((f) => f.message.contains('raw-token-123'), 'leaks', isFalse),
        ),
      );

      await expectLater(
        () => runStartupSequence<String>(
          supabaseUrl: 'https://example.supabase.co',
          supabaseAnonKey: 'anon-test',
          initializeSupabase: () async {},
          initializeNotifications: () async {},
          initializeEntitlements: () async {},
          openLocalStore: () async => throw StateError('cipher-key-secret'),
          onNonFatal: (_, __, ___) {},
        ),
        throwsA(
          isA<StartupFailure>()
              .having((f) => f.stage, 'stage', 'local_store')
              .having(
                (f) => f.message.contains('cipher-key-secret'),
                'leaks',
                isFalse,
              ),
        ),
      );
    });

    testWidgets('StartupErrorApp renders message and calls onRetry on tap', (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        StartupErrorApp(
          failure: const StartupFailure(
            stage: 'local_store',
            title: 'Unable to Open Local Storage',
            message: 'Your saved data has not been deleted. Please tap Retry.',
          ),
          onRetry: () async {
            retries++;
          },
        ),
      );
      expect(find.text('Unable to Open Local Storage'), findsOneWidget);
      expect(
        find.text('Your saved data has not been deleted. Please tap Retry.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(retries, 1);
    });
  });

  group('Supabase aal2 RLS privilege regression checks', () {
    test('aal2 migrations use SECURITY DEFINER public.user_satisfies_aal2() instead of querying auth.mfa_factors directly in policies', () {
      for (final path in [
        'supabase/migrations/20261223000004_aal2_step1_expenses.sql',
        'supabase/migrations/20261223000005_aal2_step2_remaining_tables.sql',
        'supabase/migrations/20261223000006_phase5_accounts_and_incomes.sql',
      ]) {
        final sql = File(path).readAsStringSync().toLowerCase();
        expect(
          sql.contains('security definer'),
          isTrue,
          reason: '$path must define SECURITY DEFINER helper',
        );
        expect(
          sql.contains("set search_path = ''"),
          isTrue,
          reason: '$path helper must lock search_path',
        );
        expect(
          sql.contains('revoke all on function public.user_satisfies_aal2() from public, anon;'),
          isTrue,
          reason: '$path must revoke default execute grants',
        );
        expect(
          sql.contains('grant execute on function public.user_satisfies_aal2() to authenticated;'),
          isTrue,
          reason: '$path must grant execute to authenticated',
        );
        expect(
          sql.contains('(select public.user_satisfies_aal2())'),
          isTrue,
          reason: '$path policy must call (select public.user_satisfies_aal2())',
        );
        // Only the helper body itself may mention auth.mfa_factors; policies must not.
        final policySection = sql.substring(sql.indexOf('create policy'));
        expect(
          policySection.contains('mfa_factors'),
          isFalse,
          reason: '$path policy must not query auth.mfa_factors directly',
        );
      }
    });
  });
}
