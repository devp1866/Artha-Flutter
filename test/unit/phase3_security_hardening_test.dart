import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:artha/core/database/encrypted_db_opener.dart';
import 'package:artha/core/providers/app_lock_provider.dart';
import 'package:artha/core/security/secure_storage_service.dart';
import 'package:artha/core/utils/backup_crypto.dart';
import 'package:artha/features/auth/providers/auth_provider.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<void> delete(String key) async {
    data.remove(key);
  }

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Secure storage & session migration', () {
    test('SecureDatabaseKeyStore creates a 256-bit random key once and reuses it', () async {
      final store = _InMemorySecureStore();
      final keyStore = SecureDatabaseKeyStore(store);

      final first = await keyStore.getOrCreateKey();
      final second = await keyStore.getOrCreateKey();

      expect(first, equals(second));
      expect(base64Decode(first).length, equals(32));
    });

    test('SecureSupabaseLocalStorage migrates legacy SharedPreferences session without logout', () async {
      const sessionKey = 'sb-example-auth-token';
      const sessionJson = '{"access_token":"tok-abc","refresh_token":"ref-xyz"}';
      SharedPreferences.setMockInitialValues({sessionKey: sessionJson});
      final prefs = await SharedPreferences.getInstance();
      final secure = _InMemorySecureStore();

      final storage = SecureSupabaseLocalStorage(
        persistSessionKey: sessionKey,
        legacyPrefs: prefs,
        secureStore: secure,
      );

      await storage.initialize();
      expect(await storage.hasAccessToken(), isTrue);
      expect(await storage.accessToken(), equals(sessionJson));
      expect(secure.data[sessionKey], equals(sessionJson));
      expect(prefs.getString(sessionKey), isNull);

      await storage.removePersistedSession();
      expect(await storage.hasAccessToken(), isFalse);
      expect(secure.data.containsKey(sessionKey), isFalse);
    });
  });

  group('Sign-out warning & cleanup contract', () {
    test('unsyncedSignOutWarning returns null when synced and clear warning otherwise', () {
      expect(unsyncedSignOutWarning(0), isNull);
      expect(unsyncedSignOutWarning(1), contains('1 unsynced change'));
      expect(unsyncedSignOutWarning(3), contains('3 unsynced changes'));
    });

    test('performExplicitSignOut clears cache, clears widgets, then signs out session', () async {
      final order = <String>[];
      await performExplicitSignOut(
        clearLocalCache: () async => order.add('cache'),
        clearWidgets: () async => order.add('widgets'),
        signOutSession: () async => order.add('auth'),
      );
      expect(order, equals(['cache', 'widgets', 'auth']));
    });
  });

  group('Backup crypto v2 guardrails & plaintext SQLite detection', () {
    test('encryptBackupJsonAsync refuses iterations below 600,000', () async {
      await expectLater(
        () => encryptBackupJsonAsync('{"ok":true}', 'pass', iterations: 10000),
        throwsArgumentError,
      );
    });

    test('isPlaintextSqliteFile distinguishes SQLite header from random bytes', () async {
      final dir = Directory.systemTemp.createTempSync('artha_sqlcipher_hdr_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      final plain = File('${dir.path}/plain.db');
      await plain.writeAsBytes(utf8.encode('SQLite format 3\u0000extra'));
      expect(await isPlaintextSqliteFile(plain), isTrue);

      final enc = File('${dir.path}/enc.db');
      await enc.writeAsBytes(List<int>.generate(32, (i) => (i * 37) & 0xff));
      expect(await isPlaintextSqliteFile(enc), isFalse);
    });
  });

  group('Static security hardening checks', () {
    test('Android manifest, backup rules, and ProGuard protect local financial data', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
      expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));

      final backupRules =
          File('android/app/src/main/res/xml/backup_rules.xml').readAsStringSync();
      expect(backupRules, contains('domain="database"'));
      expect(backupRules, contains('domain="sharedpref"'));

      final extractionRules =
          File('android/app/src/main/res/xml/data_extraction_rules.xml')
              .readAsStringSync();
      expect(extractionRules, contains('<cloud-backup>'));
      expect(extractionRules, contains('<device-transfer>'));
      expect(extractionRules, contains('domain="database"'));

      final proguard =
          File('android/app/proguard-rules.pro').readAsStringSync();
      expect(proguard, contains('net.zetetic.database.sqlcipher.**'));
      expect(proguard, contains('com.davidmartos96.sqflite_sqlcipher.**'));
    });

    test('Workflows contain no hardcoded Supabase URL, anon JWT, or Sentry DSN', () {
      for (final wf in [
        '.github/workflows/build_ios.yml',
        '.github/workflows/release_android.yml',
      ]) {
        final content = File(wf).readAsStringSync();
        expect(content.contains('supabase.co'), isFalse, reason: '$wf has hardcoded Supabase URL');
        expect(content.contains('eyJhbGci'), isFalse, reason: '$wf has hardcoded JWT');
        expect(content.contains('ingest.us.sentry.io'), isFalse, reason: '$wf has hardcoded Sentry DSN');
        expect(content.contains('FATAL: Missing required secrets'), isTrue, reason: '$wf must fail when secrets missing');
      }
    });

    test('AI Edge Function & client enforce persisted opt-in, quota, size limit, currency, and aal2', () {
      final client =
          File('lib/features/insights/providers/gemini_service.dart').readAsStringSync();
      expect(client.contains("'optIn': true"), isFalse);

      final fn =
          File('supabase/functions/generate-insights/index.ts').readAsStringSync();
      expect(fn.contains('body.optIn'), isFalse);
      expect(fn.contains('consume_ai_quota'), isTrue);
      expect(fn.contains('MAX_REQUEST_BYTES'), isTrue);
      expect(fn.contains('currency_code'), isTrue);
      expect(fn.contains('₹'), isFalse);
      expect(fn.contains("aal !== 'aal2'"), isTrue);
    });
  });
}
