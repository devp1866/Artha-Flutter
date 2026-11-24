import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Centralized, cross-platform haptic feedback engine.
/// On Android (especially Samsung One UI devices like Galaxy M34 5G), uses a
/// direct hardware Vibrator channel to bypass OS-level clock tick suppression.
/// On iOS, delegates cleanly to Apple Taptic Engine feedback generators.
class AppHaptics {
  AppHaptics._();

  static const MethodChannel _channel = MethodChannel('com.artha.app/haptics');

  /// Subtle tactile click for buttons, cards, and calculator keypresses.
  static Future<void> lightImpact() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _channel.invokeMethod('lightImpact');
        return;
      } catch (_) {
        // Fallback to standard platform channel
      }
    }
    await HapticFeedback.lightImpact();
  }

  /// Crisp micro-tick for tab switches, segmented selectors, and chart touches.
  static Future<void> selectionClick() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _channel.invokeMethod('selectionClick');
        return;
      } catch (_) {
        // Fallback
      }
    }
    await HapticFeedback.selectionClick();
  }

  /// Medium tactile thump for swipe actions, deletes, and equals evaluations.
  static Future<void> mediumImpact() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _channel.invokeMethod('mediumImpact');
        return;
      } catch (_) {
        // Fallback
      }
    }
    await HapticFeedback.mediumImpact();
  }

  /// Heavy tactile alert for warnings, biometrics failed, or errors.
  static Future<void> heavyImpact() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _channel.invokeMethod('heavyImpact');
        return;
      } catch (_) {
        // Fallback
      }
    }
    await HapticFeedback.heavyImpact();
  }

  /// Success haptic feedback pulse
  static Future<void> success() async {
    await mediumImpact();
  }

  /// Warning / attention haptic feedback pulse
  static Future<void> warning() async {
    await heavyImpact();
  }
}
