# FocusFlow — Pomodoro Engine (Phase 4)

Status: implemented and locally tested (2026-11-26). Device behaviour (sleep, lock, process death, orientation, TalkBack) is **not verified** — no phone was available. Canonical rules stay in `PRD.md` §3–5, `Architecture.md` §3/§5 and `Database_local.md` §2/§5; this document describes how the code implements them and records the clarifications made.

## 1. Code map

| Layer | Path | Responsibility |
|---|---|---|
| Clock ports | `lib/core/clock/clock.dart` | `ClockSample`, `SessionClock`, `TickScheduler`, `TimerTickScheduler` (pure Dart) |
| Clock adapter | `lib/core/clock/platform_session_clock.dart`, `android/app/src/main/kotlin/dev/focusflow/focusflow/MainActivity.kt` | Android `elapsedRealtime()` + `BOOT_COUNT` over channel `focusflow/clock`; Stopwatch fallback |
| Domain | `lib/features/pomodoro/domain/` | `pomodoro_config.dart` (setup rules), `session_config.dart` (immutable snapshot JSON), `session_snapshot.dart` (state + invariants), `timer_engine.dart` (pure transitions, cue tokens), `session_recovery.dart` (cold-start classification, completion summary), `session_repository.dart` (port) |
| Data | `lib/features/pomodoro/data/drift_session_repository.dart` | `active_session` singleton, optimistic revision writes, cleanup-obligation guard |
| Application | `lib/features/pomodoro/application/` | `session_coordinator.dart` (the single owner), `session_state.dart` (view state), `cue_sink.dart` (effect port), `setup_controller.dart` (setup draft) |
| Presentation | `lib/features/pomodoro/presentation/` | `focus_setup_screen.dart`, `session_screen.dart` (host, Stop/back), `active_session_view.dart`, `recovery_completion_views.dart`, `session_text.dart` |
| App wiring | `lib/app/providers.dart`, `lib/app/app.dart`, `lib/app/router/app_router.dart`, `lib/app/orientation/preferred_orientation.dart`, `lib/core/platform/orientation_port.dart` | DI, startup restore, lifecycle forwarding, route guard, orientation |

Domain imports only `dart:convert` and the clock port. No Flutter, Riverpod, Drift or platform code.

## 2. Configuration

* Presets: Classic 25/5, Deep Focus 50/10, Custom focus 1–180 min, break 1–60 min; repeats 1–20 (`PomodoroRules`). Default Classic ×4, Custom 25/5.
* `PomodoroConfig.validate` returns field errors (`Enter a whole number`, `Use 1–180 minutes`, …) and a config only when all fields are valid. `parseWholeNumber` rejects blank, fractional, negative, signed, exponent and non-ASCII-digit text. The UI stepper also filters to digits.
* Cycle = focus + break, final break included: total = cycles × (focus + break), focus total = cycles × focus. All durations are integers (seconds in config, milliseconds in the engine). No floating-point accumulation.
* `SessionConfig` (version 1) is captured at Start: preset, focus/break seconds, cycles, `playlistId` (nullable), `trackIds` (empty = timer-only), shuffle, cue enabled, haptic, DND intent, keep-awake intent. Intent fields are recorded but nothing acts on them in Phase 4. Decoding is strict: wrong version, missing/mistyped keys or out-of-range values throw `FormatException`.
* The setup draft saves every **valid** change through the existing serialised `SettingsController` (`preset_id`, `focus_seconds`, `break_seconds`, `cycles`). Invalid input is never persisted. Limitation: settings hold one focus/break pair, so custom values survive a restart only when Custom was last selected.

## 3. State model and transitions

Durable status = `active_session.status`: `running`, `paused`, `completed`, `cancelled`. *Idle* is the absence of a row. *Recovery* is a view state of the coordinator, not a status and not a second timer. *Warning* is derived (`0 < remaining ≤ 5 s`).

Phase ordinal (zero-based, 0..2×cycles−1): even = focus, odd = break; `cycleIndex = ordinal ~/ 2`; final break = `2×cycles−1`. UI cycle numbers are one-based.

**Storage mapping:** running/paused/cancelled store the current ordinal; **completed stores `phaseCount` (one past the final break)** and keeps the final deadline as the completion instant. Paused stores only `paused_remaining_ms`.

| From | Event | To | Persisted | Revision |
|---|---|---|---|---|
| idle | Start (valid config) | running, ordinal 0, deadline = now + focus | INSERT | 0 |
| running | reconcile crosses deadline(s) | running next phase(s) or completed; next deadline = previous deadline + next duration | UPDATE (phase, both deadlines, cue marker reset) | +1 per step |
| running | live tick enters warning second s (5..1) | running, `last_cue_second = s` | UPDATE (marker) **before** the event | unchanged |
| running | Pause | paused, remainder = deadline − now, deadlines cleared | UPDATE | +1 |
| paused | Resume | running, deadline = now + remainder, same phase | UPDATE | +1 |
| running/paused | Stop confirmed / End | cancelled → row cleared | UPDATE, then DELETE | +1 |
| completed | Return to setup (acknowledge) | idle | DELETE | — |
| recovery (running) | Resume | running (owned by this boot) | UPDATE | +1 |
| any | illegal command | unchanged | none | — |

Every command first reconciles time at its own instant (`ReconcileMode.silent`), so a phase that already ended can never be paused or stopped retroactively: Stop after the final deadline returns `completedInstead` and shows the summary. Engine preconditions throw `StateError` for illegal transitions; the coordinator checks the state before calling, so users never see them.

## 4. Clock contract

```text
remainingMs    = max(0, deadlineMonotonicMs − monotonicNowMs)
displaySeconds = ceil(remainingMs / 1000)          // 0 only at/after the deadline
nextDeadline   = previousDeadline + nextPhaseDurationMs
```

* Live truth is the monotonic deadline; there is no decrementing counter. The wall clock (`deadline_utc_ms`) is a durable fallback only. Changing the device clock while the app is alive has no effect (T12 test).
* `PlatformSessionClock.now()` is synchronous: last anchor (`elapsedRealtime`) + Stopwatch delta. `resync()` re-anchors at startup and on every lifecycle resume; it is bounded by a 1 s timeout and never throws. Time never moves backwards. Anchor error ≤ half the channel round trip (logged at debug level).
* Boot identity: `android-boot:<Settings.Global.BOOT_COUNT>`. `null` when unavailable, on the Stopwatch fallback, or when fallback values were already handed out before the first anchor (the origin then stays continuous and is not comparable with `elapsedRealtime` after a restart).
* **Unverified assumptions (device required):** Dart `Stopwatch` excludes deep sleep on Android (so re-anchoring on resume is required); `BOOT_COUNT` is readable on the target devices; channel latency is small. If the Stopwatch excludes sleep and the screen turns off while the app stays foreground, timer callbacks are late but each reconcile still uses the deadline, and the lifecycle resume re-anchors.

## 5. Scheduler

One logical scheduler, one pending callback. After every reconcile the coordinator schedules the next wake at the moment the displayed second changes (`msUntilNextDisplayChange`), i.e. about once per second while running and **never while paused, idle, completed or showing an invalid record**. A callback is valid only if its handle is still the current one (stale callbacks after pause/stop/new session are ignored). A fired tick is enqueued only if no tick is already queued (coalescing; no backlog behind a slow write). Late callbacks use the original deadline; catch-up across phases is a loop bounded by the phase count (40 max).

## 6. Coordinator and concurrency

`SessionCoordinator` (Riverpod `Notifier`, app-scoped, not auto-disposed) owns Start, Tick, Pause, Resume, Stop, Restore, ResumeRecovered, EndRecovered, Acknowledge, AppResumed and RetrySave. All of them run through one serial queue; an exception in one step is logged and never poisons the queue.

* **Durable first.** Start becomes visible (and the route guard opens `/session`) only after the INSERT committed; Pause/Resume/End change the screen only after the UPDATE committed; cue events are dispatched only after the marker committed.
* **Idempotent Start.** While any session exists, Start returns `alreadyActive` without side effects; a double tap queues behind the first and is rejected. The repository insert is a plain INSERT in a transaction that checks the singleton; it never replaces another record.
* **Optimistic writes.** Every UPDATE is `WHERE session_id = ? AND revision = expected`; a stale writer gets `SessionRevisionConflict`.
* **Slow I/O.** Time is re-read after each write (deadlines are never reset). A cue whose write outlived its second is dropped (`late cue dropped`): at most once beats late.
* **Failures.** Start failure → setup with an error, nothing started. Pause/Resume/End failure → state unchanged, inline error, retry by repeating the action. Checkpoint failure (phase change or cue marker) → the timer keeps projecting from the last saved state, cues are suppressed, a "Retry saving" action is shown and no automatic retry loop runs. A completion that cannot be saved is still shown (it follows from time; a cold start reaches the same result from the last saved state). A cancelled record that cannot be cleared is cleared by the next Start; a completed one stays until acknowledged.

## 7. Five-second warning and cue event contract (AC03 event level only)

* `CueToken(sessionId, phaseOrdinal, secondsRemaining)` is the deduplication identity. `CueEvent` adds `revision`, phase kind, final-phase flag and `audible` (= cue enabled at Start). Phase 4 ships `LoggingCueSink` only; **no sound is played**.
* An uninterrupted phase (focus or break, including the final break) yields exactly one event at each displayed second 5, 4, 3, 2, 1 and none at 0. Cue 5 of a 25-minute focus is at 24:55.000.
* `last_cue_second` = the lowest warning second already *handled* (emitted or deliberately skipped) in the current phase; it is reset only by a phase change. Seconds strictly decrease within a phase, so one marker is enough.
* Emission rules (`ReconcileMode`):
  * `live` (scheduler tick): emit the current second if it is a warning second below the marker **and no boundary was crossed in this step**. A jump 6 → 2 emits only 2.
  * `catchUp` (lifecycle resume, recovery projection, recovery Resume): advance phases, mark the current warning second handled, emit nothing. No historical cue, no cue "because the screen opened".
  * `silent` (inside Pause/Stop): advance phases only.
  * Resume (from pause or recovery) marks the current warning second handled, so a resume never replays it; later seconds still cue.
* Visual warning: label `Break in Ns` / `Focus in Ns` / `Complete in Ns` in the countdown's reserved slot and warning colour on the session bar. It stays when cues are disabled. Contract for Phase 7: the audio layer must pause music for the whole warning window even when `audible` is false, and must drop events whose `revision` is no longer current.

## 8. Persistence and recovery

* Writes per phase: one at the boundary plus at most five marker writes; plus Start, Pause, Resume, End, completion, acknowledgement. No per-second or per-frame SQL; no DB polling.
* `session_effects`: Phase 4 creates none. `clear()` refuses (`cleanupPending`) while a row for that session has `dnd_cleanup_pending`, `reminder_cleanup_pending` or a `dnd_rule_id`; the coordinator then shows setup with Start disabled and an explanation, and both rows are preserved. A row without obligations is removed together with the session.
* Cold start (`restore()` runs inside the startup gate, before the router exists):

| Stored | Result |
|---|---|
| none | setup |
| unreadable / unsupported version / broken invariants | "Saved session can't be used" with diagnostic; only **End session** (deletes only that row; settings and playlists untouched). Read error → "Try again" |
| running, same boot token and plausible monotonic deadline | recovery prompt, exact projection (`monotonic`) |
| running, boot changed/unknown | recovery prompt, projection from `deadline_utc_ms`, disclosed as an estimate (`wallClockEstimate`) |
| running, wall clock earlier than the last write (−60 s tolerance) | invalid (implausible clock change); time is not invented |
| paused | recovery prompt with the exact frozen remainder; "Return to session" keeps it paused |
| completed (stored, or projected past the final deadline) | completion summary once, no cues |
| cancelled | cleared → setup (or blocked, see above) |

* **Projection policy (clarification of Architecture §3):** while the recovery prompt is open the countdown keeps projecting real elapsed time in memory, nothing is written and no effect runs. Resume reconciles again (catch-up), claims the session for the current boot (revision +1) and only then starts ticking live. If the deadline passes while the prompt is open, the completion is written and shown once.
* **Warm resume:** `onAppResumed` re-anchors the clock and reconciles in catch-up mode; duplicate lifecycle callbacks are harmless. User pause stays paused. Delivery of lifecycle callbacks is not assumed — every tick reconciles from the deadline anyway.

**Completion summary:** completed focus blocks, cycles, planned total, actual. *Actual* = wall elapsed from Start to the final deadline, **including pauses**. It is exact (monotonic) only when the session was started in this process; after a cold start it is labelled "≈" (from stored wall-clock instants), and "Unavailable" if that would be shorter than planned (clock changed). No schema change was made to record pause history.

## 9. UI lifecycle

* Route guard (`buildRouter(sessionOpen:)`): while a session exists (active, recovery, completion) every location redirects to `/session`; without one, `/session` redirects to `/focus`. The router is created once; only a `ValueNotifier` changes, so navigation state survives. Recovery cannot be bypassed and duplicate session routes cannot be pushed.
* `/session` is outside the shell (no bottom navigation). System back on the active view opens the same Stop confirmation; on completion it acts as "Return to setup"; on recovery it does nothing (explicit choice required).
* Stop confirmation does not pause the timer. If the session completes while it is open, the dialog is closed and the summary is shown once.
* Rebuild scope: each slot of the active view (`_PhaseSlot`, `_ClockSlot`, `_ProgressSlot`, `_InfoSlot`, `_ControlsSlot`) selects only its own fields. A tick rebuilds the clock, bar and cycle markers (≈ once per second); the controls and the layout do not rebuild. No animation runs per tick. Theme switches do not touch the coordinator (test: same session, same remaining time).
* Orientation: `PreferredOrientation` requests portrait for the shell (setup/music/settings), landscape (both directions) for the live session and portrait for the recovery and completion decisions. An `OrientationController` serialises platform calls, keeps the most recent live request and restores the previous one on disposal. Screens with shortest side ≥ 600 dp get no preference (Android 16+ ignores it there anyway); all layouts stay adaptive (land / split / portrait fallback).
* Accessibility: the phase chip is a live region ("Focus, Cycle 2 of 4"), announced on change only; the countdown stays queryable ("12 minutes 4 seconds left in Focus"); 48 dp targets, labels and text contrast are asserted in widget tests for all five themes; 200 % text keeps controls reachable by scrolling.

## 10. Extension points

* **Phase 7 audio:** implement `CueSink` (and a music policy) in an `AudioCoordinator`; honour `CueEvent.revision`, `audible`, and the warning window from `SessionState.isWarning`. No change to the engine is needed.
* **Phase 8 focus mode:** DND/keep-awake must write `session_effects` before activation; `clear()` already refuses to drop obligations. Keep-awake is not implemented, so the screen may turn off during a session.
* **History (v0.2 owner decision):** not implemented; requires PRD/Database_local/Testing updates first. A history record would naturally be written at completion/cancel inside the coordinator.
* **iOS:** add a continuous-clock adapter on the same channel; until then iOS uses the Stopwatch fallback with wall-clock recovery.
