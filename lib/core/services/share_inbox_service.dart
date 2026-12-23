import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../errors/app_error.dart';

/// Shared payload received via Android `ACTION_SEND` (`text/plain` or `image/*`).
class SharedInboxItem {
  final String? text;
  final String? imagePath;
  final DateTime receivedAt;

  const SharedInboxItem({
    this.text,
    this.imagePath,
    required this.receivedAt,
  });

  bool get hasImage => imagePath != null && imagePath!.isNotEmpty;
  bool get hasText => text != null && text!.trim().isNotEmpty;

  /// Deletes any temporary image copy created by `MainActivity.kt`.
  Future<void> cleanupTempFile() async {
    final path = imagePath;
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'share_inbox.cleanup_temp_file');
    }
  }
}

/// Holds a pending shared item in memory if the app is locked or signed out,
/// ensuring shared bank alerts / UPI screenshots are never lost or processed
/// before the user unlocks / signs in.
final pendingSharedItemProvider = StateProvider<SharedInboxItem?>((ref) => null);

class ShareInboxService {
  static const MethodChannel _channel = MethodChannel('in.artha.app/share');
  static bool _initialized = false;

  static void init(void Function(SharedInboxItem item) onItem) {
    if (kIsWeb || !Platform.isAndroid || _initialized) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedItem') {
        final item = _decode(call.arguments);
        if (item != null) onItem(item);
      }
    });

    _pullInitialShare(onItem);
  }

  static Future<void> _pullInitialShare(
    void Function(SharedInboxItem item) onItem,
  ) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('getInitialSharedItem');
      final item = _decode(raw);
      if (item != null) onItem(item);
    } catch (e, st) {
      reportNonFatal(e, st, 'share_inbox.get_initial');
    }
  }

  static SharedInboxItem? _decode(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final text = (map['text'] as String?)?.trim();
    final imagePath = (map['imagePath'] as String?)?.trim();
    if ((text == null || text.isEmpty) &&
        (imagePath == null || imagePath.isEmpty)) {
      return null;
    }
    return SharedInboxItem(
      text: (text != null && text.isNotEmpty) ? text : null,
      imagePath: (imagePath != null && imagePath.isNotEmpty) ? imagePath : null,
      receivedAt: DateTime.now(),
    );
  }
}
