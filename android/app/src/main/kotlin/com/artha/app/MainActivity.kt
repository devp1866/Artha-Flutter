package com.artha.app

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "com.artha.app/haptics"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "lightImpact" -> {
                    // 45ms pulse: crisp, noticeable tactile tap on Samsung ERM motors
                    vibrateDevice(durationMs = 45, amplitude = 220)
                    result.success(true)
                }
                "selectionClick" -> {
                    // 35ms pulse: crisp micro-tick for selectors, chips, and tabs
                    vibrateDevice(durationMs = 35, amplitude = 180)
                    result.success(true)
                }
                "mediumImpact" -> {
                    // 65ms pulse: solid confirmation for swipe delete, saves, & keypad equals
                    vibrateDevice(durationMs = 65, amplitude = 255)
                    result.success(true)
                }
                "heavyImpact" -> {
                    // 110ms pulse: alert for warnings, biometrics failed, errors
                    vibrateDevice(durationMs = 110, amplitude = 255)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun vibrateDevice(durationMs: Long, amplitude: Int) {
        try {
            val audioAttributes = android.media.AudioAttributes.Builder()
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .setUsage(android.media.AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .build()

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vibratorManager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                val vibrator = vibratorManager?.defaultVibrator
                if (vibrator != null && vibrator.hasVibrator()) {
                    val effect = if (vibrator.hasAmplitudeControl()) {
                        VibrationEffect.createOneShot(durationMs, amplitude.coerceIn(1, 255))
                    } else {
                        VibrationEffect.createOneShot(durationMs, VibrationEffect.DEFAULT_AMPLITUDE)
                    }
                    val vibAttr = android.os.VibrationAttributes.Builder()
                        .setUsage(android.os.VibrationAttributes.USAGE_HARDWARE_FEEDBACK)
                        .build()
                    try {
                        vibrator.vibrate(effect, vibAttr)
                    } catch (_: Exception) {
                        vibrator.vibrate(effect)
                    }
                    return
                }
            }

            @Suppress("DEPRECATION")
            val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            if (vibrator != null && vibrator.hasVibrator()) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val effect = if (vibrator.hasAmplitudeControl()) {
                        VibrationEffect.createOneShot(durationMs, amplitude.coerceIn(1, 255))
                    } else {
                        VibrationEffect.createOneShot(durationMs, VibrationEffect.DEFAULT_AMPLITUDE)
                    }
                    vibrator.vibrate(effect, audioAttributes)
                } else {
                    vibrator.vibrate(durationMs)
                }
            }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Haptic vibration failed: ${e.message}")
        }
    }
}
