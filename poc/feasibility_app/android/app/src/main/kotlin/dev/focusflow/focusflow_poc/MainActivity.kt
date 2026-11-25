// FocusFlow Phase 1 feasibility POC — narrow Kotlin adapters (NOT production).
// Channels: focusflow.poc/clock, focusflow.poc/media, focusflow.poc/dnd.
// Never logs file names, URIs or metadata (Security.md).
package dev.focusflow.focusflow_poc

import android.Manifest
import android.app.AutomaticZenRule
import android.app.NotificationManager
import android.content.ComponentName
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.Settings
import android.service.notification.Condition
import android.service.notification.ZenPolicy
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "focusflow.poc/clock").setMethodCallHandler { call, result ->
            when (call.method) {
                "elapsedRealtime" -> result.success(SystemClock.elapsedRealtime())
                "uptimeMillis" -> result.success(SystemClock.uptimeMillis())
                "bootCount" -> result.success(
                    Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT, -1)
                )
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "focusflow.poc/media").setMethodCallHandler { call, result ->
            when (call.method) {
                "permissionStatus" -> result.success(permissionStatus())
                "requestPermission" -> {
                    if (permissionStatus() == "granted") {
                        result.success("granted")
                    } else if (pendingPermission != null) {
                        result.error("busy", "permission request in flight", null)
                    } else {
                        pendingPermission = result
                        requestPermissions(arrayOf(audioPermission), REQ_AUDIO)
                    }
                }
                "openAppSettings" -> {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.fromParts("package", packageName, null))
                    )
                    result.success(null)
                }
                "scan" -> {
                    if (permissionStatus() != "granted") {
                        result.error("denied", "media permission not granted", null)
                    } else {
                        // Off the main thread (Architecture §5 / §8).
                        io.execute {
                            try {
                                val r = scanMediaStore()
                                main.post { result.success(r) }
                            } catch (e: Exception) {
                                main.post { result.error("scan_failed", e.javaClass.simpleName, null) }
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "focusflow.poc/dnd").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "capability" -> result.success(dndCapability())
                    "openAccessSettings" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                        result.success(null)
                    }
                    "activate" -> result.success(dndActivate())
                    "deactivate" -> result.success(dndDeactivate())
                    "reconcile" -> result.success(dndReconcile())
                    "removeOwnedRules" -> result.success(dndRemoveOwned())
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("dnd_failed", "${e.javaClass.simpleName}: ${e.message}", null)
            }
        }
    }

    // ---------------------------------------------------------------- media
    private val audioPermission: String
        get() = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO
        else Manifest.permission.READ_EXTERNAL_STORAGE

    private fun permissionStatus(): String =
        if (checkSelfPermission(audioPermission) == PackageManager.PERMISSION_GRANTED) "granted"
        else if (shouldShowRequestPermissionRationale(audioPermission)) "denied"
        else "denied_or_not_asked"

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_AUDIO) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermission?.success(if (granted) "granted" else permissionStatus())
            pendingPermission = null
        }
    }

    private fun scanMediaStore(): Map<String, Any> {
        val started = SystemClock.elapsedRealtime()
        val volumes: List<String> = if (Build.VERSION.SDK_INT >= 29) {
            MediaStore.getExternalVolumeNames(this).toList()
        } else listOf("external")
        val out = ArrayList<Map<String, Any?>>()
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_MODIFIED,
            MediaStore.Audio.Media.DISPLAY_NAME,
        )
        // MP3 only for MVP (PRD P-04); IS_MUSIC filters ringtones/notifications.
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.MIME_TYPE} = ?"
        val args = arrayOf("audio/mpeg")
        for (vol in volumes) {
            val collection = if (Build.VERSION.SDK_INT >= 29) MediaStore.Audio.Media.getContentUri(vol)
            else MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            contentResolver.query(
                collection, projection, selection, args,
                "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC, ${MediaStore.Audio.Media._ID} ASC"
            )?.use { c ->
                val idC = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                val tC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                val aC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                val dC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
                val mC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.MIME_TYPE)
                val sC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
                val modC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
                val nC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
                while (c.moveToNext()) {
                    val id = c.getLong(idC)
                    val artist = c.getString(aC)
                    out.add(
                        mapOf(
                            "sourceKey" to "$vol:$id",
                            "uri" to ContentUris.withAppendedId(collection, id).toString(),
                            "title" to (c.getString(tC)?.takeIf { it.isNotBlank() } ?: c.getString(nC)),
                            "artist" to artist?.takeIf { it.isNotBlank() && it != MediaStore.UNKNOWN_STRING },
                            "durationMs" to c.getLong(dC),
                            "mime" to c.getString(mC),
                            "sizeBytes" to c.getLong(sC),
                            "modifiedAtMs" to c.getLong(modC) * 1000,
                        )
                    )
                }
            }
        }
        return mapOf(
            "tracks" to out,
            "volumes" to volumes.size,
            "elapsedMs" to (SystemClock.elapsedRealtime() - started),
        )
    }

    // ------------------------------------------------------------------ DND
    private val nm: NotificationManager get() = getSystemService(NotificationManager::class.java)
    private val prefs get() = getSharedPreferences("dnd_poc", MODE_PRIVATE)

    private fun conditionId(): Uri =
        Uri.Builder().scheme(Condition.SCHEME).authority(packageName).appendPath("focus_session").build()

    private fun condition(active: Boolean): Condition {
        val state = if (active) Condition.STATE_TRUE else Condition.STATE_FALSE
        val summary = if (active) "Focus session running" else "Focus session ended"
        return if (Build.VERSION.SDK_INT >= 35) {
            Condition(conditionId(), summary, state, Condition.SOURCE_USER_ACTION)
        } else Condition(conditionId(), summary, state)
    }

    private fun ownedRuleIds(): List<String> =
        // getAutomaticZenRules() returns only rules owned by the calling app.
        nm.automaticZenRules?.keys?.toList() ?: emptyList()

    private fun dndCapability(): Map<String, Any?> = mapOf(
        "sdk" to Build.VERSION.SDK_INT,
        "granted" to nm.isNotificationPolicyAccessGranted,
        "interruptionFilter" to nm.currentInterruptionFilter,
        "ownedRules" to if (nm.isNotificationPolicyAccessGranted) ownedRuleIds().size else null,
        "storedRuleId" to prefs.getString("ruleId", null),
        "cleanupPending" to prefs.getBoolean("cleanupPending", false),
        "ruleState" to ruleStateOrNull(),
        "mode" to if (Build.VERSION.SDK_INT >= 29) "automatic_rule" else "manual_fallback",
    )

    private fun ruleStateOrNull(): Int? {
        val id = prefs.getString("ruleId", null) ?: return null
        if (Build.VERSION.SDK_INT < 35 || !nm.isNotificationPolicyAccessGranted) return null
        return nm.getAutomaticZenRuleState(id)
    }

    private fun buildRule(): AutomaticZenRule {
        // Inherit the user's own priority settings; only force-allow alarms and
        // media so the session cue is not silenced by our own rule.
        val policy = ZenPolicy.Builder().allowAlarms(true).allowMedia(true).build()
        val config = ComponentName(this, MainActivity::class.java)
        return if (Build.VERSION.SDK_INT >= 35) {
            AutomaticZenRule.Builder("FocusFlow session", conditionId())
                .setType(AutomaticZenRule.TYPE_OTHER)
                .setConfigurationActivity(config)
                .setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
                .setZenPolicy(policy)
                .setTriggerDescription("While a FocusFlow session is running")
                .setManualInvocationAllowed(false)
                .setEnabled(true)
                .build()
        } else {
            AutomaticZenRule(
                "FocusFlow session", null, config, conditionId(), policy,
                NotificationManager.INTERRUPTION_FILTER_PRIORITY, true
            )
        }
    }

    private fun dndActivate(): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 29) return mapOf("ok" to false, "reason" to "unsupported_use_manual_dnd")
        if (!nm.isNotificationPolicyAccessGranted) return mapOf("ok" to false, "reason" to "access_denied")
        var id = prefs.getString("ruleId", null)?.takeIf { nm.getAutomaticZenRule(it) != null }
        if (id == null) {
            id = nm.addAutomaticZenRule(buildRule())
            prefs.edit().putString("ruleId", id).commit()
        }
        // Persist cleanup intent BEFORE the side effect (Architecture §5).
        prefs.edit().putBoolean("cleanupPending", true).commit()
        val before = nm.currentInterruptionFilter
        nm.setAutomaticZenRuleState(id, condition(true))
        return mapOf("ok" to true, "filterBefore" to before, "filterAfter" to nm.currentInterruptionFilter)
    }

    private fun dndDeactivate(): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 29) return mapOf("ok" to false, "reason" to "unsupported")
        if (!nm.isNotificationPolicyAccessGranted) return mapOf("ok" to false, "reason" to "access_denied")
        val ids = ownedRuleIds()
        // Only ever deactivate our own rule(s); never setInterruptionFilter(ALL).
        ids.forEach { nm.setAutomaticZenRuleState(it, condition(false)) }
        prefs.edit().putBoolean("cleanupPending", false).commit()
        return mapOf("ok" to true, "deactivated" to ids.size, "filterAfter" to nm.currentInterruptionFilter)
    }

    /** Startup reconciliation after abnormal end (crash/force-stop/kill). */
    private fun dndReconcile(): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 29 || !nm.isNotificationPolicyAccessGranted) {
            return mapOf("ok" to false, "cleanupPending" to prefs.getBoolean("cleanupPending", false))
        }
        val pending = prefs.getBoolean("cleanupPending", false)
        val stored = prefs.getString("ruleId", null)
        val owned = ownedRuleIds()
        val orphans = owned.filter { it != stored } // crash gap between add and persist
        if (pending) owned.forEach { nm.setAutomaticZenRuleState(it, condition(false)) }
        prefs.edit().putBoolean("cleanupPending", false).commit()
        return mapOf(
            "ok" to true, "wasPending" to pending, "owned" to owned.size,
            "orphans" to orphans.size, "filterAfter" to nm.currentInterruptionFilter
        )
    }

    private fun dndRemoveOwned(): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 29 || !nm.isNotificationPolicyAccessGranted) return mapOf("ok" to false)
        val ids = ownedRuleIds()
        ids.forEach { nm.removeAutomaticZenRule(it) }
        prefs.edit().remove("ruleId").putBoolean("cleanupPending", false).commit()
        return mapOf("ok" to true, "removed" to ids.size)
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val REQ_AUDIO = 4201
    }
}
