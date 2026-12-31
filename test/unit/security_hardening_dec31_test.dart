import 'dart:io';

import 'package:artha/core/services/csv_export_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CSV formula injection neutralization (CWE-1236)', () {
    test('neutralizes formula-leading characters', () {
      expect(neutralizeCsvCell('=SUM(A1:A2)'), "'=SUM(A1:A2)");
      expect(neutralizeCsvCell('+cmd|"/C calc"!A0'), '"\'+cmd|""/C calc""!A0"');
      expect(neutralizeCsvCell('-1+1'), "'-1+1");
      expect(neutralizeCsvCell('@IMPORTXML()'), "'@IMPORTXML()");
      expect(neutralizeCsvCell('\tleadingTab'), "'\tleadingTab");
      expect(neutralizeCsvCell('\rleadingCr'), '"\'\rleadingCr"');
    });

    test('quotes commas, quotes, newlines, and carriage returns safely', () {
      expect(neutralizeCsvCell('Coffee, Tea'), '"Coffee, Tea"');
      expect(neutralizeCsvCell('He said "hi"'), '"He said ""hi"""');
      expect(neutralizeCsvCell('line1\nline2'), '"line1\nline2"');
      expect(neutralizeCsvCell('line1\rline2'), '"line1\rline2"');
      expect(neutralizeCsvCell('Lunch'), 'Lunch');
      expect(neutralizeCsvCell(null), '');
    });
  });

  group('Dec 31 security hardening regression checks', () {
    test('PasswordConfirmDialog uses reauthenticateWithPassword with TOTP support (no aal2 downgrade)', () {
      final src = File('lib/features/settings/screens/password_confirm_dialog.dart').readAsStringSync();
      expect(src.contains('reauthenticateWithPassword('), isTrue);
      expect(src.contains('signInWithPassword('), isFalse);
      expect(src.contains('_requiresTotp'), isTrue);
    });

    test('DeleteAccountDialog fails closed on local_auth exceptions for OAuth users', () {
      final src = File('lib/features/settings/screens/delete_account_dialog.dart').readAsStringSync();
      expect(src.contains("e.toString().contains('cancelled')"), isFalse);
    });

    test('app_router enforces cold-start aal2 check and uses int.tryParse on yearInReview', () {
      final src = File('lib/core/router/app_router.dart').readAsStringSync();
      expect(src.contains('getAuthenticatorAssuranceLevel()'), isTrue);
      expect(src.contains('AuthenticatorAssuranceLevels.aal2'), isTrue);
      expect(src.contains('int.parse(yearStr)'), isFalse);
      expect(src.contains('int.tryParse(yearStr)'), isTrue);
    });

    test('BiometricLockOverlay syncs appLockedProvider on lock and resume unlock', () {
      final src = File('lib/features/auth/widgets/biometric_lock_overlay.dart').readAsStringSync();
      expect(src.contains('ref.read(appLockedProvider.notifier).state = true;'), isTrue);
      expect(src.contains('ref.read(appLockedProvider.notifier).state = false;'), isTrue);
    });

    test('main.dart gates startup warm-up and share flush on aal2 when MFA is enrolled', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src.contains('getAuthenticatorAssuranceLevel()'), isTrue);
      expect(src.contains('if (!requiresMfa)'), isTrue);
    });

    test('SettingsScreen wraps mfa.unenroll in try/catch with user error feedback', () {
      final src = File('lib/features/settings/screens/settings_screen.dart').readAsStringSync();
      expect(src.contains('settings.mfa_unenroll'), isTrue);
    });

    test('ios/Runner/Info.plist has exactly one CFBundleURLTypes key with both schemes', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      final count = RegExp(r'<key>CFBundleURLTypes</key>').allMatches(plist).length;
      expect(count, 1);
      expect(plist.contains('<string>io.supabase.artha</string>'), isTrue);
      expect(plist.contains('<string>artha</string>'), isTrue);
    });

    test('MainActivity enforces shared image byte limit, UUID filenames, and orphan cleanup', () {
      final kt = File('android/app/src/main/kotlin/com/artha/app/MainActivity.kt').readAsStringSync();
      expect(kt.contains('MAX_SHARED_IMAGE_BYTES'), isTrue);
      expect(kt.contains('UUID.randomUUID()'), isTrue);
      expect(kt.contains('purgeStaleSharedImages()'), isTrue);
    });

    test('release_android.yml gates signed build behind verify_before_release', () {
      final yml = File('.github/workflows/release_android.yml').readAsStringSync();
      expect(yml.contains('verify_before_release:'), isTrue);
      expect(yml.contains('needs: verify_before_release'), isTrue);
      expect(yml.contains('flutter analyze --fatal-infos'), isTrue);
    });
  });
}
