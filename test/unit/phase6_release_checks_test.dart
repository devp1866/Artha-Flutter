import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Phase 6: Release & Store Readiness Checks', () {
    test('removes exact alarm permissions and exact scheduling mode', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest.contains('SCHEDULE_EXACT_ALARM'), isFalse);
      expect(manifest.contains('USE_EXACT_ALARM'), isFalse);
      expect(manifest.contains('READ_SMS'), isFalse);
      expect(manifest.contains('RECEIVE_SMS'), isFalse);

      final notifications = File(
        'lib/core/services/notification_service.dart',
      ).readAsStringSync();
      expect(
        RegExp(r'\bexactAllowWhileIdle\b').hasMatch(notifications),
        isFalse,
      );
      expect(
        notifications.contains('AndroidScheduleMode.inexactAllowWhileIdle'),
        isTrue,
      );
    });

    test('pins confirmed applicationId and Google Play targetSdk 36', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle.contains('applicationId = "com.artha.app"'), isTrue);
      expect(gradle.contains('targetSdk = 36'), isTrue);
      expect(gradle.contains('TODO: Specify your own unique Application ID'), isFalse);
    });

    test('includes LICENSE, Play checklist, deletion page, and removes PUBLISH_TODO', () {
      expect(File('PUBLISH_TODO.md').existsSync(), isFalse);
      expect(File('LICENSE').existsSync(), isTrue);
      expect(File('docs/GOOGLE_PLAY_CHECKLIST.md').existsSync(), isTrue);
      expect(File('docs/delete-account.html').existsSync(), isTrue);

      final readme = File('README.md').readAsStringSync();
      expect(readme.toLowerCase().contains('enterprise-grade'), isFalse);
      expect(readme.toLowerCase().contains('zero-trust'), isFalse);
      expect(readme.contains('1.0.7+4'), isTrue);
      expect(readme.contains('release_android.yml'), isTrue);
      expect(readme.contains('build_ios.yml'), isTrue);
      expect(readme.contains('ci.yml'), isTrue);
    });
  });
}
