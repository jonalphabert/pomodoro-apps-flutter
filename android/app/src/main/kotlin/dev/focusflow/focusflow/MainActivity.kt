package dev.focusflow.focusflow

import android.content.ContentResolver
import android.content.Intent
import android.os.SystemClock
import android.provider.Settings
import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * Extends audio_service's AudioServiceActivity (Phase 6): the Flutter engine
 * is cached and shared with the media service, so there is exactly one Dart
 * isolate, one ProviderScope and one music player. Recreating the Activity
 * re-attaches to the same engine instead of starting a second player.
 */
class MainActivity : AudioServiceActivity() {
    private var media: MediaLibraryChannel? = null
    private var screen: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Narrow clock adapter for the Pomodoro engine (Architecture.md §3/§5).
        // No permission is needed: elapsedRealtime is public API and
        // Settings.Global.BOOT_COUNT (API 24+) is world-readable.
        // The handler captures only the application context (the engine can
        // outlive this Activity).
        val resolver = applicationContext.contentResolver
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "focusflow/clock")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sample" -> result.success(
                        mapOf(
                            // Monotonic, includes deep sleep, resets on reboot.
                            "elapsedRealtimeMs" to SystemClock.elapsedRealtime(),
                            "bootCount" to bootCount(resolver),
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
        // Read-only music library adapter (Phase 5, docs/MUSIC_LIBRARY.md).
        // The engine may outlive this Activity (audio_service), so the channel
        // is per engine and only re-attached here.
        media = MediaLibraryChannel.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        // Phase 8 (docs/NATIVE_FOCUS_MODE.md): owned DND rule adapter, bound to the
        // application context so cleanup works while the engine outlives us.
        DndChannel.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        // Screen-on flag of THIS Activity window only (no wake lock). The
        // handler is cleared with the Activity; the flag dies with its window.
        screenOwner = WeakReference(this)
        screen = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "focusflow/screen").also {
            it.setMethodCallHandler { call, result ->
                if (call.method != "setKeepScreenOn") return@setMethodCallHandler result.notImplemented()
                val on = call.argument<Boolean>("on") == true
                if (on) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(true)
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MediaLibraryChannel.detach(this)
        // Only if no newer Activity re-bound the channel meanwhile.
        if (screenOwner?.get() === this) {
            screen?.setMethodCallHandler(null)
            screenOwner = null
        }
        screen = null
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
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

    private companion object {
        @Volatile private var screenOwner: WeakReference<MainActivity>? = null

        fun bootCount(resolver: ContentResolver): Int? =
            try {
                Settings.Global.getInt(resolver, Settings.Global.BOOT_COUNT)
            } catch (e: Settings.SettingNotFoundException) {
                null
            }
    }
}
