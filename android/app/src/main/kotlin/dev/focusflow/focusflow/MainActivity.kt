package dev.focusflow.focusflow

import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Narrow clock adapter for the Pomodoro engine (Architecture.md §3/§5).
        // No permission is needed: elapsedRealtime is public API and
        // Settings.Global.BOOT_COUNT (API 24+) is world-readable.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "focusflow/clock")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sample" -> result.success(
                        mapOf(
                            // Monotonic, includes deep sleep, resets on reboot.
                            "elapsedRealtimeMs" to SystemClock.elapsedRealtime(),
                            "bootCount" to bootCount(),
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun bootCount(): Int? =
        try {
            Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT)
        } catch (e: Settings.SettingNotFoundException) {
            null
        }
}
