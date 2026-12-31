package com.artha.app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "com.artha.app/haptics"
    private val SHARE_CHANNEL = "in.artha.app/share"
    private val MAX_SHARED_IMAGE_BYTES = 20L * 1024L * 1024L // 20 MB cap
    private val SHARED_CACHE_MAX_AGE_MS = 60L * 60L * 1000L // 1 hour
    private var shareChannel: MethodChannel? = null
    private var initialSharedItem: Map<String, String>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        purgeStaleSharedImages()
        initialSharedItem = extractSharedItem(intent)

        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialSharedItem" -> {
                        result.success(initialSharedItem)
                        initialSharedItem = null
                    }
                    else -> result.notImplemented()
                }
            }
        }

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

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val item = extractSharedItem(intent) ?: return
        shareChannel?.invokeMethod("onSharedItem", item) ?: run {
            initialSharedItem = item
        }
    }

    private fun extractSharedItem(intent: Intent?): Map<String, String>? {
        if (intent == null || intent.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null

        return when {
            type.startsWith("text/") -> {
                val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
                if (text.isNullOrEmpty()) null else mapOf("text" to text)
            }
            type.startsWith("image/") -> {
                @Suppress("DEPRECATION")
                val uri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
                val path = uri?.let { copyImageToCache(it) } ?: return null
                mapOf("imagePath" to path)
            }
            else -> null
        }
    }

    private fun purgeStaleSharedImages() {
        try {
            val cutoff = System.currentTimeMillis() - SHARED_CACHE_MAX_AGE_MS
            cacheDir.listFiles()?.forEach { file ->
                if (file.name.startsWith("artha_shared_") && file.lastModified() < cutoff) {
                    file.delete()
                }
            }
        } catch (_: Exception) {
            // Best-effort cleanup only.
        }
    }

    private fun copyImageToCache(uri: Uri): String? {
        val outFile = File(cacheDir, "artha_shared_${UUID.randomUUID()}.jpg")
        return try {
            val stream = contentResolver.openInputStream(uri) ?: return null
            var totalBytes = 0L
            val buffer = ByteArray(8192)
            stream.use { input ->
                FileOutputStream(outFile).use { output ->
                    while (true) {
                        val read = input.read(buffer)
                        if (read == -1) break
                        totalBytes += read
                        if (totalBytes > MAX_SHARED_IMAGE_BYTES) {
                            throw IllegalStateException("Shared image exceeds size limit")
                        }
                        output.write(buffer, 0, read)
                    }
                }
            }
            outFile.absolutePath
        } catch (e: Exception) {
            outFile.delete()
            android.util.Log.w("MainActivity", "Failed to copy shared image")
            null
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
