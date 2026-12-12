# Native Focus Mode — DND, Screen Awake, Lifecycle (Phase 8)

Status: implemented for review, 2026-12-07. Local gates pass.
**Nothing here is verified on a physical device or emulator** (no device
connected). Device-dependent statements are design intent until the checks
in `docs/PHASE_08_IMPLEMENTATION_REPORT.md` §11 are run.

## 1. Capability and API matrix

Build: compileSdk 36, targetSdk 36 (Flutter 3.50.1 defaults, read from the
APK), minSdk 26.

| Android | DND mode | Activation | Observation | Notes |
|---|---|---|---|---|
| 8.0–9 (API 26–28) | `manualOnly` | none | none | No `setAutomaticZenRuleState`. A ConditionProviderService path was **not** implemented (not justified for MVP). The user manages DND manually. |
| 10–14 (API 29–34) | `automaticRule` | `setAutomaticZenRuleState(id, Condition(uri, summary, STATE_TRUE))` | `rule.isEnabled` only | The OS state cannot be read back, so the status shows **"requested"**, never "active". |
| 15+ (API 35–36) | `automaticRule` | `Condition(..., SOURCE_CONTEXT)` | `getAutomaticZenRuleState` + status broadcasts (`ACTIVATED`, `DEACTIVATED`) | "Active" only when the OS reports `STATE_TRUE`. |
| iOS / other | `unsupported` | — | — | Settings shows manual Focus guidance. No fake control. |

APIs never used: `setInterruptionFilter` and `setNotificationPolicy` (global
state; when targeting API 35+ they create implicit rules), notification
cancellation, NotificationListenerService, AccessibilityService, exact
alarms, battery-optimisation exemption, hidden APIs and reflection.

Sources (checked 2026-12-07; reference pages, not device evidence):
`NotificationManager`, `AutomaticZenRule`, `AutomaticZenRule.Builder`,
`Condition`, `ZenPolicy.Builder`, Android 15 behaviour changes (§14). Facts
used from them:

- `getAutomaticZenRules()` returns only caller-owned rules.
- At least one of owner or configuration activity is required, and the
  system validates that it is an enabled Activity.
- After a user snooze, the rule "will not return to an activated state until
  the app calls … STATE_FALSE … and then STATE_TRUE".
- `SOURCE_USER_ACTION` updates are not ignored under a user override, so
  they are avoided.
- `ACTION_NOTIFICATION_POLICY_ACCESS_GRANTED_CHANGED` is "only sent to
  registered receivers".
- `ACTIVATED` / `DEACTIVATED` statuses are sent only to apps targeting
  API 35+.

## 2. Rule identity (ownership)

- One rule per session. Its condition id is
  `condition://dev.focusflow.focusflow/focusflow_session/<sessionId>`. The
  session id is the persisted `active_session.session_id` (UUID v4); native
  code accepts only `^[A-Za-z0-9_-]{1,64}$`.
- The native side (`DndChannel.kt`) treats a rule as owned only if **all**
  of the following hold:
  1. `getAutomaticZenRules()` returns it;
  2. the condition id matches the namespace above;
  3. the configuration activity is `MainActivity`.
- Display names are never used for ownership.
- Dart passes a rule id only together with its session id, and native code
  re-verifies the pair (`notOwned` otherwise).
- The rule is created **inactive**: enabled, with no condition sent yet.
  Duplicates for the same session are collapsed to one, and only proven-owned
  duplicates are removed.

## 3. Policy (per-rule `ZenPolicy`)

- Interruption filter: `INTERRUPTION_FILTER_PRIORITY`. "Total silence" and
  "alarms only" are not used.
- `allowAlarms(true)` and `allowMedia(true)`: the countdown cue and focus
  music use media audio.
- Every other category (calls, repeat callers, messages, conversations,
  reminders, events, system) is left **unset**. Per the docs, an unset field
  "will not change the current set policy", so the user's own DND settings
  apply. How OEM builds merge unset fields is **unverified on device**.
- Android merges active modes with "most restrictive wins". A user's own
  stricter mode still wins, and FocusFlow never edits it.
- DND does not guarantee zero notifications or an audible cue. Phase 7
  safety (visual warning, no forced volume) is unchanged.

## 4. Permission UX

- The DND setting defaults to off (`settings.dnd_enabled = false`).
  Nothing is requested at launch or at Start.
- Turning the switch on without access opens an explanation sheet
  (prototype wording). Only **Open settings** saves the intent and opens
  `ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS` (resolved first; a missing
  activity shows a manual path). **Not now** changes nothing.
- Access is read again with `isNotificationPolicyAccessGranted`:
  - when Settings opens;
  - on every app resume;
  - on the runtime `ACCESS_GRANTED_CHANGED` broadcast;
  - before every privileged call.

  The result of the Settings visit is never assumed.
- A denial never blocks the timer. The session shows "Do Not Disturb needs
  access" and the app does not ask again.
- DND and media permissions are independent of each other.

## 5. Persistence protocol (no schema change)

The protocol uses the existing `session_effects` columns
`dnd_cleanup_pending` and `dnd_rule_id` through `DndEffectsRepository`
(`DriftSessionRepository`). It never writes `playback_snapshot_json` or
`reminder_cleanup_pending`, never uses INSERT OR REPLACE, and never deletes
the parent while an obligation exists.

```
Start committed (Phase 4 transaction)
  └─ dndIntent && automaticRule && accessGranted ?
       1. markDndPending(session)        ← durable BEFORE any native call
       2. ensureRule(session) → ruleId   (inactive; idempotent)
       3. recordDndRuleId(session, id)   ← fails → no activation, compensate
       4. re-check: same session, active, not overridden
       5. activate(session, id)          (SOURCE_CONTEXT)
       6. late success after Stop        → compensate (cleanup this session)
Terminal (Stop / completion / end recovery)
  1. SessionCoordinator persists terminal; clear() refuses (obligation)
     → idle with cleanupBlocked (Start refused)
  2. cleanup(session): STATE_FALSE, remove, verify absence (native)
  3. clearDndObligation(session)
  4. SessionCoordinator.retryCleanupClear(): terminal row deleted, block lifted
```

At most one obligation exists, because `active_session` is a singleton.
While an obligation is unresolved, Start stays refused (`cleanupBlocked`).
This is the existing Phase 4 rule; no new table was added (§9 of the report
lists the option).

## 6. Cleanup state machine

| From | Event | To |
|---|---|---|
| off | Start with intent; access granted | preparing → requested / active |
| off | Start with intent; no access / manual-only / unsupported | needsAccess / manualOnly / unsupported (nothing native) |
| preparing | intent not saved | failed (nothing created) |
| preparing | rule id not saved / creation failed | failed + compensating cleanup |
| requested / active | status DISABLED / DEACTIVATED / REMOVED | userOverride: never reasserted this session |
| requested / active | access revoked | revoked: no reassertion; cleanup pending |
| userOverride | user re-activates the rule themselves | active |
| any live state | terminal | cleanup → off |
| cleanup | access denied / removal unprovable / timeout | cleanupFailed (obligation kept; Start blocked) |
| cleanupFailed | Try again / resume / access regranted / next launch | cleanup again (bounded: once per trigger) |
| cold start | pending obligation or proven-owned orphan | cleanup **before** anything else; never activates |
| recovery → Resume | — | offAfterRestart: no new DND for a recovered session |

Distinguished outcomes: normal cleanup (`removed`), already clean
(`absent`), failed cleanup (`cleanupFailed` + `DndFailureKind`), user
override, permission denied or revoked, unknown observation (`requested`),
and storage failure (`failed` / `cleanupFailed`).

## 7. Screen awake

- `KeepAwakePort` → `focusflow/screen` → `window.addFlags/clearFlags(
  FLAG_KEEP_SCREEN_ON)` on the current Activity. It adds no wake lock and no
  new dependency (`wakelock_plus` is not used).
- The flag is held when **all** of the following are true:
  - the session view is `active` and not starting;
  - the session config has `keepAwakeIntent` (captured at Start; default on);
  - the lifecycle state is `resumed`.
- The flag is released when the app becomes inactive, hidden or paused,
  when the session goes to recovery, completion or idle, and on errors.
- It is re-applied on every resume, because a recreated Activity has no
  flag. The handler is cleared with its Activity.
- The power button and user screen-off still work: the flag only prevents
  the screen timeout.
- Route visibility comes from the Phase 4 route guard: an active session
  always shows `/session`, outside the shell. A preference change during a
  session applies from the next session (immutable config).

## 8. Orientation and system UI

The Phase 4 `OrientationController` is reused unchanged:

- requests are serialised and released on dispose;
- phones get portrait on setup, music and settings, and both landscape
  orientations on the active session;
- there is no preference when the window's shortest side is 600 dp or more;
- errors are logged, never retried in a loop, and never block the timer.

Android 16 (target 36) ignores orientation requests on sw ≥ 600 dp displays.
The adaptive layouts already cover any orientation. `FlutterView.display` is
not used: a phone-size split window on a tablet only issues a request that
the OS ignores. Rotation does not recreate the Activity (`configChanges`),
and the engine is cached (audio_service), so timer and audio state survive.
All of this is **unverified on device**.

## 9. Lifecycle contracts

- There is one `AppLifecycleListener` (`SessionLifecycleObserver`).
  `onResume` re-anchors the session clock (Phase 4). `onStateChange` feeds
  `FocusModeCoordinator.onLifecycle`, which updates keep-awake, refreshes
  the capability and retries pending cleanups.
- A warm background does not end DND. The DND rule spans focus, warning,
  break and timer pause.
- Cold start (`appStartupProvider`):
  1. the AudioCoordinator starts;
  2. the FocusModeCoordinator starts, then resolves obligations and owned
     orphans;
  3. the session is restored (recovery, no audio/DND/cues before consent).

  A recovered session never re-acquires DND, because there is no persisted
  override flag to honour. A force-stop or reboot is not observable, so
  cleanup happens at the next launch, as stated in the UI copy.

## 10. Background media service audit

No change was made to the Phase 6/7 service:

- the audio_service `AudioService` is of type `mediaPlayback`, not exported,
  and runs only while music plays;
- the media-session notification has phase-aware controls (Phase 7);
- no silent keepalive, no timer foreground service, no boot receiver, no
  battery exemption.

During breaks, timer-only sessions and timer pause, no media plays. Android
may suspend the process, and the timer reconciles on resume.

Android 17 background-audio hardening is not targeted (target 36) and needs
review when the target is raised. Foreground-service start denial is handled
by the Phase 6 controller (play fails, no retry loop). This is
**unverified on device**.

## 11. Optional boundary reminders

**Deferred.** No `POST_NOTIFICATIONS`, no scheduler, no exact alarm, no
WorkManager, no boot receiver. `session_effects.reminder_cleanup_pending`
stays unused. A future design must read deadlines from the
`SessionCoordinator` snapshot, not run a second timer.

## 12. Battery and performance methodology (not run)

Planned measurements on one reference phone, with brightness, route, volume,
network and thermal state fixed:

- idle baseline vs a 60-minute session in four variants: no music, music,
  background break, awake off/on;
- `adb shell dumpsys batterystats` (read-only), `dumpsys power` (screen-on
  flags);
- `dumpsys notification` (rule state), `dumpsys activity services`;
- 10 start/stop cycles and 10 rotations, checking for leaked rules, flags,
  services and memory;
- profile-mode frame timings.

No results exist yet.

## 13. Troubleshooting

| Symptom | Check |
|---|---|
| "Do Not Disturb may still be on" | Settings → Focus mode → Try again. Or system Settings → Notifications → Do Not Disturb → turn off "FocusFlow session". If access was removed, allow it again. |
| "Do Not Disturb requested" (Android 10–14) | Expected: the OS does not report rule state below Android 15. |
| Rule not created | DND access missing or revoked. Some OEM settings screens differ. |
| Start refused after a session | An unresolved DND obligation (above). |

## 14. Sources

- https://developer.android.com/reference/android/app/NotificationManager
- https://developer.android.com/reference/android/app/AutomaticZenRule
- https://developer.android.com/reference/android/app/AutomaticZenRule.Builder
- https://developer.android.com/reference/android/service/notification/Condition
- https://developer.android.com/reference/android/service/notification/ZenPolicy.Builder
- https://developer.android.com/about/versions/15/behavior-changes-15

The screen-on, FGS and Android 17 pages listed in the Phase 8 prompt were
not re-fetched in this phase. The statements above about them are from the
Phase 1/6 research and need recheck.
