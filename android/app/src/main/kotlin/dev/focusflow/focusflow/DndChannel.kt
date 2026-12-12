package dev.focusflow.focusflow

import android.app.AutomaticZenRule
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.notification.Condition
import android.service.notification.ZenPolicy
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Phase 8 Do Not Disturb adapter (docs/NATIVE_FOCUS_MODE.md).
 *
 * One session-scoped AutomaticZenRule per Pomodoro session. A rule is
 * touched only when ownership is proven three ways:
 *  1. NotificationManager.getAutomaticZenRules() returns it (caller-owned);
 *  2. its condition id is condition://<package>/focusflow_session/<sessionId>;
 *  3. its configuration activity is this app's MainActivity.
 * Dart never passes a rule id that is not re-verified here.
 *
 * Never calls setInterruptionFilter / setNotificationPolicy (global state;
 * implicit rules when targeting API 35+), never cancels notifications.
 * Every privileged call re-checks isNotificationPolicyAccessGranted.
 *
 * Uses only the application context: the Flutter engine may outlive the
 * Activity (audio_service), and cleanup must still work then.
 */
class DndChannel private constructor(private val app: Context) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val nm: NotificationManager =
        app.getSystemService(NotificationManager::class.java)
    private val io: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val configActivity = ComponentName(app, MainActivity::class.java)
    private var receiver: BroadcastReceiver? = null

    private class DndError(val code: String) : Exception(code)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        io.execute {
            val outcome: Any? = try {
                when (call.method) {
                    "capability" -> capability()
                    "openAccessSettings" -> openAccessSettings()
                    "ensureRule" -> ensureRule(sessionArg(call))
                    "activate" -> activate(sessionArg(call), ruleArg(call))
                    "status" -> status(sessionArg(call), ruleArg(call))
                    "cleanup" -> cleanup(sessionArg(call))
                    "ownedSessionRules" -> ownedSessionRules()
                    else -> NotImplemented
                }
            } catch (e: DndError) {
                main.post { result.error(e.code, null, null) }
                return@execute
            } catch (e: SecurityException) {
                main.post { result.error("accessDenied", null, null) }
                return@execute
            } catch (e: Exception) {
                // Class name only: no policy contents in logs or errors.
                main.post { result.error("failed", e.javaClass.simpleName, null) }
                return@execute
            }
            main.post {
                if (outcome === NotImplemented) result.notImplemented() else result.success(outcome)
            }
        }
    }

    private object NotImplemented

    // ------------------------------------------------------------- identity

    private fun sessionArg(call: MethodCall): String {
        val sid = call.argument<String>("sessionId")
        if (sid == null || !SESSION_ID.matches(sid)) throw DndError("invalidInput")
        return sid
    }

    private fun ruleArg(call: MethodCall): String {
        val id = call.argument<String>("ruleId")
        if (id.isNullOrEmpty() || id.length > 256) throw DndError("invalidInput")
        return id
    }

    private fun conditionId(sid: String): Uri = Uri.Builder()
        .scheme(Condition.SCHEME)
        .authority(app.packageName)
        .appendPath(PATH)
        .appendPath(sid)
        .build()

    /** The session id of a proven-owned rule, or null. */
    private fun sessionOf(rule: AutomaticZenRule): String? {
        val uri = rule.conditionId ?: return null
        if (uri.scheme != Condition.SCHEME || uri.authority != app.packageName) return null
        val segs = uri.pathSegments
        if (segs.size != 2 || segs[0] != PATH || !SESSION_ID.matches(segs[1])) return null
        if (Build.VERSION.SDK_INT >= 29 && rule.configurationActivity != configActivity) return null
        return segs[1]
    }

    private fun requireAutomation() {
        if (Build.VERSION.SDK_INT < 29) throw DndError("unsupported")
        if (!nm.isNotificationPolicyAccessGranted) throw DndError("accessDenied")
    }

    /** Caller-owned rules (the OS only returns ours) proven for [sid]. */
    private fun ownedFor(sid: String): Map<String, AutomaticZenRule> =
        (nm.automaticZenRules ?: emptyMap()).filterValues { sessionOf(it) == sid }

    // -------------------------------------------------------------- methods

    private fun capability(): Map<String, Any?> = mapOf(
        "sdk" to Build.VERSION.SDK_INT,
        "mode" to if (Build.VERSION.SDK_INT >= 29) "automaticRule" else "manualOnly",
        "accessGranted" to nm.isNotificationPolicyAccessGranted,
        "statusObservable" to (Build.VERSION.SDK_INT >= 35),
    )

    private fun openAccessSettings(): Boolean {
        val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (intent.resolveActivity(app.packageManager) == null) return false
        return try {
            app.startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun ensureRule(sid: String): String {
        requireAutomation()
        val owned = ownedFor(sid)
        if (owned.isNotEmpty()) {
            // Collision (should not happen): keep one, remove the other
            // proven-owned duplicates of the same session.
            val keep = owned.keys.sorted().first()
            owned.keys.filter { it != keep }.forEach { nm.removeAutomaticZenRule(it) }
            return keep
        }
        // Created enabled but inactive: no condition has been sent yet.
        return nm.addAutomaticZenRule(buildRule(sid)) ?: throw DndError("failed")
    }

    private fun buildRule(sid: String): AutomaticZenRule {
        // Conservative policy: Priority-only filter; alarms and media allowed
        // (the countdown cue and focus music are media). Every other
        // category is left unset, so the device's own DND settings
        // (calls, repeat callers, conversations...) apply unchanged.
        val policy = ZenPolicy.Builder().allowAlarms(true).allowMedia(true).build()
        return if (Build.VERSION.SDK_INT >= 35) {
            AutomaticZenRule.Builder(RULE_NAME, conditionId(sid))
                .setType(AutomaticZenRule.TYPE_OTHER)
                .setConfigurationActivity(configActivity)
                .setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
                .setZenPolicy(policy)
                .setTriggerDescription("While a FocusFlow session runs")
                .setManualInvocationAllowed(false)
                .setEnabled(true)
                .build()
        } else {
            AutomaticZenRule(
                RULE_NAME, null, configActivity, conditionId(sid), policy,
                NotificationManager.INTERRUPTION_FILTER_PRIORITY, true,
            )
        }
    }

    private fun condition(sid: String, on: Boolean): Condition {
        val state = if (on) Condition.STATE_TRUE else Condition.STATE_FALSE
        val summary = if (on) "Focus session running" else "Focus session ended"
        // SOURCE_CONTEXT, never SOURCE_USER_ACTION: a user snooze must win.
        return if (Build.VERSION.SDK_INT >= 35) {
            Condition(conditionId(sid), summary, state, Condition.SOURCE_CONTEXT)
        } else {
            Condition(conditionId(sid), summary, state)
        }
    }

    private fun activate(sid: String, ruleId: String): String {
        requireAutomation()
        if (!ownedFor(sid).containsKey(ruleId)) throw DndError("notOwned")
        nm.setAutomaticZenRuleState(ruleId, condition(sid, true))
        return status(sid, ruleId)
    }

    private fun status(sid: String, ruleId: String): String {
        if (Build.VERSION.SDK_INT < 29) return "unknown"
        if (!nm.isNotificationPolicyAccessGranted) return "unknown"
        val rule = ownedFor(sid)[ruleId] ?: return "removed"
        if (!rule.isEnabled) return "disabled"
        if (Build.VERSION.SDK_INT < 35) return "requested"
        return when (nm.getAutomaticZenRuleState(ruleId)) {
            Condition.STATE_TRUE -> "active"
            Condition.STATE_FALSE -> "inactive"
            else -> "unknown"
        }
    }

    private fun cleanup(sid: String): String {
        if (Build.VERSION.SDK_INT < 29) return "absent" // nothing is ever created
        if (!nm.isNotificationPolicyAccessGranted) throw DndError("accessDenied")
        val owned = ownedFor(sid)
        if (owned.isEmpty()) return "absent"
        for (id in owned.keys) {
            try {
                nm.setAutomaticZenRuleState(id, condition(sid, false))
            } catch (e: IllegalArgumentException) {
                // Already gone or no longer settable: removal still runs.
            }
            nm.removeAutomaticZenRule(id)
        }
        if (ownedFor(sid).isNotEmpty()) throw DndError("failed")
        return "removed"
    }

    private fun ownedSessionRules(): List<String> {
        requireAutomation()
        return (nm.automaticZenRules ?: emptyMap()).values.mapNotNull { sessionOf(it) }.distinct()
    }

    // --------------------------------------------------------------- events

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val r = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                val payload: Map<String, Any?>? = when (intent.action) {
                    NotificationManager.ACTION_NOTIFICATION_POLICY_ACCESS_GRANTED_CHANGED ->
                        mapOf("type" to "access", "granted" to nm.isNotificationPolicyAccessGranted)
                    NotificationManager.ACTION_AUTOMATIC_ZEN_RULE_STATUS_CHANGED -> {
                        val id = intent.getStringExtra(NotificationManager.EXTRA_AUTOMATIC_ZEN_RULE_ID)
                        val st = intent.getIntExtra(NotificationManager.EXTRA_AUTOMATIC_ZEN_RULE_STATUS, -1)
                        if (id == null) null else mapOf("type" to "rule", "ruleId" to id, "status" to statusName(st))
                    }
                    else -> null
                }
                if (payload != null) events.success(payload)
            }
        }
        val filter = IntentFilter().apply {
            addAction(NotificationManager.ACTION_NOTIFICATION_POLICY_ACCESS_GRANTED_CHANGED)
            if (Build.VERSION.SDK_INT >= 28) {
                addAction(NotificationManager.ACTION_AUTOMATIC_ZEN_RULE_STATUS_CHANGED)
            }
        }
        // System broadcasts only; not exported to other apps.
        if (Build.VERSION.SDK_INT >= 33) {
            app.registerReceiver(r, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            app.registerReceiver(r, filter)
        }
        receiver = r
    }

    override fun onCancel(arguments: Any?) {
        receiver?.let {
            try {
                app.unregisterReceiver(it)
            } catch (e: IllegalArgumentException) {
                // Not registered.
            }
        }
        receiver = null
    }

    companion object {
        private const val PATH = "focusflow_session"
        private const val RULE_NAME = "FocusFlow session"
        private val SESSION_ID = Regex("^[A-Za-z0-9_-]{1,64}$")

        // NotificationManager.AUTOMATIC_RULE_STATUS_* values (ACTIVATED /
        // DEACTIVATED are sent only to apps targeting API 35+).
        private fun statusName(status: Int): String = when (status) {
            1 -> "inactive" // ENABLED: exists and enabled, state not implied
            2 -> "disabled"
            3 -> "removed"
            4 -> "active" // ACTIVATED by the user
            5 -> "snoozed" // DEACTIVATED (snoozed) by the user
            else -> "unknown"
        }

        @Volatile private var instance: DndChannel? = null

        /** Idempotent per process; handlers re-bound to the current engine. */
        fun attach(context: Context, messenger: BinaryMessenger) {
            val ch = instance ?: synchronized(this) {
                instance ?: DndChannel(context.applicationContext).also { instance = it }
            }
            MethodChannel(messenger, "focusflow/dnd").setMethodCallHandler(ch)
            EventChannel(messenger, "focusflow/dnd_events").setStreamHandler(ch)
        }
    }
}
