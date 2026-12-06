package dev.focusflow.focusflow

import android.content.Intent
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var media: MediaLibraryChannel? = null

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
        // Read-only music library adapter (Phase 5, docs/MUSIC_LIBRARY.md).
        media = MediaLibraryChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        media?.dispose()
        media = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray,
    ) {
        if (media?.onRequestPermissionsResult(requestCode, grantResults) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    // FlutterActivity is not a ComponentActivity, so the Activity Result API
    // is unavailable; the classic callback is the supported path here.
    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (media?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun bootCount(): Int? =
        try {
            Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT)
        } catch (e: Settings.SettingNotFoundException) {
            null
        }
}
