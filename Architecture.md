# Architecture — FocusFlow

## 1. Principles / stack
Feature-first modular monolith, pragmatic clean architecture; pure Dart business rules, no service locator globals, explicit DI via Riverpod. No networking or backend in MVP. Flutter stable/Dart, Material 3 + ThemeExtension, go_router, Riverpod (controller/provider patterns appropriate to version), Drift/SQLite, just_audio, audio_session, audio_service for actual background playback, wakelock_plus or validated equivalent, file_picker/native document APIs and Kotlin/Swift platform channels as needed. Choose compatible versions only after checking upstream docs, licenses, supported OS, target SDK and sample builds. Pin Flutter/JDK/SDK/container versions and commit pubspec.lock. Proposed minimum Android API 26; iOS minimum to be determined by dependencies (propose iOS 15+). Target/compile SDK must meet current distribution policy; do not lower to evade restrictions.

## 2. Structure
```text
lib/
  main.dart
  app/                   # bootstrap, router, app theme, provider wiring
  core/
    clock/               # monotonic Clock, wall clock, scheduler ports
    error/               # typed failures/results
    database/            # Drift, migrations, table declarations
    platform/            # platform capability interfaces and adapters
    design/              # tokens, shared accessible primitives
  features/
    pomodoro/
      domain/            # config, phase, state machine, use cases, ports
      application/       # session coordinator/controller, effects
      data/              # snapshot repository implementation
      presentation/      # setup, active, completion widgets
    music/
      domain/            # Track, Playlist, queue, repository ports
      application/       # library scan, playlist commands, playback
      data/              # media source, Drift repositories, audio engine adapter
      presentation/      # library, playlist, player, mini-player
    settings/            # domain/application/data/presentation as needed
    focus_mode/          # DND/awake capability and ownership adapter
    themes/              # theme registry and entitlement interface
  shared/                # truly cross-feature widgets only
android/app/src/main/kotlin/... # MediaStore, DND, platform clock bridges
assets/audio/            # original/licensed cue asset + license
assets/fonts/            # optional licensed font assets
test/                    # mirror lib
 integration_test/
 docs/                   # optional ADRs; root specs remain canonical
 docker/                 # Dockerfile, scripts
 .devcontainer/          # optional editor config
```
Presentation→application→domain; data/platform implements domain ports; app composition wires concrete instances. Domain never imports Flutter, Riverpod, Drift, audio plugins or platform channels. No cross-feature presentation imports. App-scoped SessionCoordinator and AudioCoordinator survive route changes; widgets observe only necessary selectors. Repository owns durable state, not business timing. No generic base repository or redundant use case class per trivial getter.

```mermaid
flowchart TD
  UI[Setup / Active / Music / Settings] --> C[Application controllers]
  C --> S[SessionCoordinator]
  S --> T[Pure Timer Engine]
  S --> A[AudioCoordinator]
  S --> F[FocusMode port]
  S --> R[Snapshot repository port]
  C --> M[Library / Playlist ports]
  A --> J[just_audio + audio_session / audio_service]
  F --> K[Android / iOS capability adapters]
  R --> D[Drift SQLite]
  M --> D
  M --> P[MediaStore / document picker]
```

## 3. Timer state machine and clock
Entities: `PomodoroConfig(focusSeconds,breakSeconds,cycles,playlistId,...)`, `Phase(kind,cycleIndex,id,duration)`, `SessionSnapshot`, `SessionState`, `CueToken(sessionId,phaseOrdinal,secondsRemaining)`. State transitions Idle→Running(Focus 1)→Running(Break 1)→...→Completed; Running↔Paused; Running/Paused→Cancelled; terminal→Idle. Warning is derived `0 < remaining <= 5s`, not separate elapsed time. An optional Recoverable state is a startup UI wrapper, not a second timer.

`Clock` returns monotonic elapsed time (Android elapsedRealtime incl sleep via native adapter; equivalent iOS continuous clock if implemented and validated) and UTC wall time. For live process use monotonic deadline; derive `remaining = max(0, ceil((deadline-now)/1s))`. Use periodic UI sampling (e.g. 100–250ms near boundary, otherwise 250ms or schedule next second) and emit only when displayed second changes. Never decrement a mutable counter as truth. On late callback, advance across elapsed phases using original deadline plus next phase duration, bounded by configured phase count; no old cue playback. Persist at Start/Pause/Resume/phase change/terminal/cue marker (only five writes per phase max, not every frame); capture current phase, UTC deadline, boot/monotonic anchor where available and last emitted cue marker. On pause store remaining milliseconds, clear deadline; resume creates new deadline. Clock changes in live process do not affect timer. For recovery use validated same-boot monotonic timestamp when available, otherwise UTC fallback with clock-jump detection where feasible; ambiguous jump prompts user instead of claiming accuracy. Do not trust wall time as monotonic.

Serialize commands and boundary effects through one coordinator queue. Revision/session token invalidates stale callbacks, timers, async audio starts and notification jobs. Persist start before side effects; terminal state persisted before cleanup with durable cleanup marker. On startup reconcile stale app-owned DND/awake and scheduled reminders even if session terminal. Recovered running session shows projected elapsed state with Resume/End; no sound/DND side effects before consent. Paused recovery keeps exact paused remainder. Completed recovery shows completion without replay. Disallow concurrent active session via transaction/unique singleton. No network clocks.

Implemented (Phase 4, details in `docs/POMODORO_ENGINE.md`): clock/scheduler ports in `lib/core/clock/` (Android `elapsedRealtime` + `Settings.Global.BOOT_COUNT` over channel `focusflow/clock`, interpolated with a Stopwatch and re-anchored at startup and on every resume; bounded Stopwatch fallback with boot token `null`); pure engine in `features/pomodoro/domain`; app-scoped `SessionCoordinator` (serial queue, one pending tick, handle/revision guards, durable-first writes) in `features/pomodoro/application`; Drift repository in `features/pomodoro/data`. Clarifications: (1) a recovered running session is projected in memory only until the user resumes; Resume reconciles again and claims the session for the current boot; (2) on catch-up (lifecycle resume, recovery) and on any Resume the current warning second is marked handled, never emitted; (3) a cue whose write outlived its second is dropped (at most once); (4) Stop writes `cancelled` first, then deletes the row if no `session_effects` obligation exists; (5) orientation: shell portrait, live session landscape, recovery/completion portrait, no preference when the shortest side ≥ 600 dp, serialised by an `OrientationController`. Device behaviour of the clock adapter is unverified.

## 4. Audio arbitration
One logical playback owner (`none`, `standalone`, `pomodoro`); one music engine and one preloaded short cue player, centralized audio-session configuration. Use just_audio + audio_session, audio_service only to expose the same playback owner to background/media controls, not instantiate a second engine. Cue gain and music gain independent, respect OS. State reducer computes desired action before dispatch:

| Session state | Music | Cue |
|---|---|---|
| Idle | standalone if requested | none |
| Focus running >5s | focus playlist if permitted, not user-suppressed | none |
| Focus 5..1s | paused before cue | one per eligible tick |
| Break running >5s | paused | none |
| Break 5..1s | paused | one per eligible tick |
| Paused | paused | none |
| Completed/Cancelled | stop/release owner | stop |

Priority: OS calls/focus loss/safety > phase cue > focus music > standalone music. `AudioCoordinator` serializes play/pause/seek/transition, cancels or invalidates delayed operations and confirms music paused before cue; if pause cannot finish promptly, force silence via engine gain/stop fallback and show visual cue rather than overlap. A delayed cue must not leak into next phase. Preload bundled short WAV/MP3 and avoid disk reads on each tick. Cache resume position, queue identity and explicit user pause intent. Skip bad tracks once per queue traversal (bounded), then stop with recoverable state. Respect route changes, unplugged headset, other apps, user media controls and audio focus. No silent keepalive, no forcing speaker or volume. Background playback only uses declared legitimate media service; during break/no music it may be suspended. OS background limitations: reconcile on foreground, optional local boundary reminder if permitted (not five exact alarms by default), no assumption of exact scheduling. Evaluate alarm permissions and store policy before enabling exact alarms; no unjustified service types.

**Implementation status (Phase 6, standalone only; details `docs/MUSIC_PLAYER.md`):**
- `MusicPlayerController` (Riverpod Notifier) is the single music coordinator. It owns one `JustAudioEngine` (one `AudioPlayer`, just_audio 0.10.6) behind the pure `MusicEngine` port.
- `AudioSessionFocus` (audio_session 0.2.4, music config, `androidWillPauseWhenDucked`) handles focus: interruptions and becoming-noisy pause, and nothing auto-resumes.
- `AudioServiceBridge` (audio_service 0.18.19) only mirrors state and forwards system commands; it holds no player. `MainActivity` extends `AudioServiceActivity`, so UI and service share one engine and one isolate.
- Generation tokens, per-load event tokens, a serialised native op chain with urgent pause/stop/volume, injectable timeouts and a forced-silence fallback (volume 0) implement the race rules above for standalone playback. The bounded skip is once per traversal, at most 25 consecutive.
- Advancement is Dart-controlled (one resolved source per load), so playback is not gapless.
- The Phase 6 temporary exclusion guard was removed in Phase 7.

**Implementation status (Phase 7, Pomodoro × music; details `docs/AUDIO_INTEGRATION.md`):**
- `AudioCoordinator` (`lib/app/audio/`, one app-scoped Notifier) is the arbiter named above. It watches the `SessionCoordinator` and `MusicPlayerController` through selectors and decides with the pure `AudioPolicy` reducer (`lib/core/audio/`), which implements the table above. It drives the existing controller through a narrow session API (`reserveForSession`, `loadFocusQueue`, `focusPlay`, `focusSilence`, `forceMute`, `focusNavigate`, `setSessionControls`, `releaseSession`). There is still one music engine and one media session.
- Owner `pomodoro` is now used. Cues reach the coordinator through `CueRelay` (`cueSinkProvider`), which avoids a provider cycle. The cue player is a dedicated preloaded `CuePlayer` (`JustAudioCuePlayer`, bundled 120 ms WAV).
- Silence barrier: music pause acknowledgment within 150 ms, else app-local mute within 100 ms, else the cue is suppressed and the session is marked degraded. The timer never waits on audio.
- Audio focus uses leases (`FocusLease.music`, `FocusLease.cue`) in `AudioSessionFocus`. The session deactivates only when no lease remains. The cue lease is transient-may-duck.
- Clarifications of the rules above:
  1. Standalone playback is stopped at Start. Its queue is not snapshotted, because it is never auto-restored.
  2. During a session, OS Pause, Stop and dismiss mean "user hold". OS Play is rejected; the play control is hidden.
  3. A system interruption never auto-resumes music. The user resumes it in the app.
  4. Focus playback checkpoints go to `session_effects.playback_snapshot_json`. They are written at actions, never per tick.

  Device behaviour is unverified.

## 5. Native capabilities
`MediaLibraryPort.scan/resolve/import`, `DndPort.capability/requestAccess/activate/deactivate/reconcile`, `OrientationPort`, `KeepAwakePort`, `BoundaryReminderPort`, `ClockPort`. Typed failures: denied, revoked, unsupported, missing, corrupt, busy, unknown. Capability flags update after lifecycle resume. Android MediaStore.Audio query on background dispatcher, content URIs by volume/ID; SAF selected files fallback with persistable URI grants where offered. Android 13+ READ_MEDIA_AUDIO, older supported APIs READ_EXTERNAL_STORAGE maxSdkVersion 32 only if needed. iOS security-scoped document access with balanced start/stop and bookmarks, or deliberate sandbox import; no whole-device scan. Test actual decoder URI support; if needed use safe scoped file descriptor or managed import, not unrestricted path access.

Implemented (Phase 5, details in `docs/MUSIC_LIBRARY.md`): feature `lib/features/music/` (domain / data / application / presentation) plus `MediaLibraryChannel.kt` on channel `focusflow/media` (single background executor, no logging). Clarification of the contract above: `MediaLibraryPort` exposes the platform primitives `permissionStatus / requestPermission / openAppSettings / listVolumes / openVolume / readBatch / closeVolume / pickDocuments / check`. "scan" is orchestrated in `LibraryController`: a pull-based cursor per volume, each batch upserted in its own transaction, scoped reconciliation only after a complete enumeration. "import" is `pickDocuments` + `MediaMapping` + `upsertBatch`. "resolve" is `SourceResolver` on top of `check`, called per track at play time by Phase 6. Typed failures add `unavailable` (provider offline / volume not attached); `unknown` is named `unexpected`. Other features use only `FocusMusicQuery` (setup snapshot) and the public providers. iOS, desktop and web get `UnsupportedMediaLibrary`. All device behaviour is unverified.

DND: opt-in special Notification Policy Access, check before action. Android 15+ target behavior: manage app-owned AutomaticZenRule (prefer explicit rule), do not change global policy. Define priority policy preserving allowed user/critical interruptions and media cues as OS permits; validate rule state. Older Android only use safely owned automatic rule when supported; if ownership or cleanup cannot be proved, manual DND fallback. Persist rule ID and cleanup intent before activation, recover crash gaps by enumerating only owned rules with stable identity. Deactivate only app-owned rule; never set global DND off. If user manually changes rule during session respect choice; no re-enable loop. If cleanup fails show warning and settings link; retry on next launch. iOS manual Focus only. Keep-awake only active visible timer, release on exit/background. Orientation portrait on setup/music/settings, allow both landscape on active phone; `try/finally` restore route orientation, apply responsive fallback on large devices and iPad multitasking; do not disable OS adaptive requirements.

**Implementation status (Phase 8, details `docs/NATIVE_FOCUS_MODE.md`):**
- `FocusModeCoordinator` (`lib/app/focus/`, one app-scoped Notifier) is the single owner of native focus effects. It reconciles them from the committed session view, the one `AppLifecycleListener` and the platform capability, on a serial chain. The timer and the AudioCoordinator never wait on it.
- `DndPort` (`lib/core/platform/dnd_port.dart`) is backed by `DndChannel.kt` (channels `focusflow/dnd` and `focusflow/dnd_events`, application context only). It manages one **session-scoped** owned rule, identified by condition id `condition://<pkg>/focusflow_session/<sessionId>`, plus the configuration activity, plus caller-owned enumeration. Name, display text and global DND state are never used for ownership.
- `KeepAwakePort` uses `focusflow/screen` to set `FLAG_KEEP_SCREEN_ON` on the current Activity only. There is no wake lock and no new dependency.
- Clarifications of the paragraph above:
  1. API 26–28 → manual fallback; no ConditionProviderService.
  2. Activation uses `SOURCE_CONTEXT` so that a user snooze wins.
  3. Deactivation removes the session rule after `STATE_FALSE`; no global DND call is made.
  4. A recovered session never re-acquires DND (no persisted override flag exists).
  5. While a DND obligation is unresolved, Start stays blocked (`cleanupBlocked`). `SessionCoordinator.retryCleanupClear()` lifts the block after cleanup is confirmed.
  6. Orientation: the Phase 4 controller is unchanged.
  7. `KeepAwakePort` replaces the planned `wakelock_plus`. `BoundaryReminderPort` is deferred.

  Device behaviour is unverified.

## 6. Theme extensibility
`ThemeDefinition(id,version,tokens,brightness,accessibility,entitlementKey?)`; ThemeRegistry maps stable IDs to built-in definitions. ThemeController loads selected ID and checks entitlement; unknown/missing/locked theme falls back to Light with visible explanation. MVP five themes all free. `EntitlementRepository` abstraction only; no fake premium unlock in release, no billing SDK until actual purchase/restore spec. Theme selection never recreates timer or audio controllers. No downloaded executable theme code.

Implemented (Phase 3): the built-in definitions and `ThemeRegistry` live in `lib/core/design/theme/` (pure visual configuration shared by the app shell and the themes feature; core must not import features). `ThemeController` (`lib/features/themes/application/`) applies a selection immediately, persists the stable ID through `SettingsController` → `SettingsRepository` → `settings.theme_id`, coalesces rapid selections (one save in flight, newest wins) and reverts to the last stored theme on failure. `SettingsController.change` serialises writes so concurrent edits of different fields cannot overwrite each other. Only `ThemeData` changes on a switch; `ProviderScope`, router and database are untouched. `EntitlementRepository` is not created (no consumer until paid themes are specified).

## 7. Docker / development (implementation task)
Create pinned Linux dev image with Flutter SDK, Android command-line tools, platform-tools, required SDK platform/build-tools, JDK version compatible with Gradle; non-root user, explicit SDK license acceptance by developer, verify checksums where available. Compose dev service mounts source `/workspace`, named volumes for pub/Gradle caches, scoped Android ADB key volume, no privileged mode, no Docker socket, no secrets baked in. On Windows use WSL filesystem for repository if bind mount I/O is slow. Provide `scripts/bootstrap`, `scripts/check`, `scripts/build`, and optional `.devcontainer`. Document `flutter doctor -v`, code generation and APK path. Proposed compose command interface in README; implement and validate rather than assume it works.

- Preferred: Android 11+ physical device, enable developer options and wireless debugging, pair from container `adb pair DEVICE_IP:PAIR_PORT`, then `adb connect DEVICE_IP:DEBUG_PORT` (ports differ), `adb devices`, `flutter devices`, `flutter run -d DEVICE_ID`. Requires trusted LAN and reachability from Docker, no internet exposure; disable wireless debugging after use. If pairing fails, use host ADB with secure forwarding or install APK manually; document verified method. Hot reload requires a live Flutter run connection.
- Optional Linux emulator profile: host `/dev/kvm`, check acceleration, pass only device and required ports bound to loopback, authenticated ADB, pin system image, healthcheck `adb wait-for-device` + boot completed. Use headless emulator + secure viewer if needed. Google's container scripts are Linux/KVM oriented; validate current maintenance/licensing before adoption. Windows Docker Desktop cannot be assumed to provide supported KVM acceleration; prefer native emulator or remote Linux. iOS build/simulator requires macOS/Xcode, cannot be supplied by Linux Docker.
- Local quality gates (current requirement, see `docs/adr/ADR-0002-no-ci-in-foundation.md`): format check, analyze, unit/widget/repository tests, codegen consistency and debug build run locally in the Docker dev container; integration tests on a connected physical device. Real device profiling is a manual gate. Avoid storing ADB keys or release keystores in image/repo.
- CI/CD (optional, release-stage improvement, not a development requirement): may be reconsidered in Phase 10 if it provides measurable benefit, e.g. signed release in a protected pipeline.
- Verified toolchain (Phase 1/2): Flutter 3.50.1 / Dart 3.14.0, JDK 21.0.13 (Temurin), AGP 9.3.1, Kotlin 2.4.20, Gradle 9.5.0, compile/target SDK 36, minSdk 26, NDK 28.2.13676358. Flutter ≥ 3.47 deprecates `package:flutter/material.dart`; import `package:material_ui/material_ui.dart`. Docker Desktop on this Windows host has no `/dev/kvm`, so the emulator-in-Docker profile is not available there (see `docs/TECHNICAL_FEASIBILITY.md`).

## 8. Performance budget / instrumentation
60Hz budget ~16.7ms per frame for UI/raster stages; target p95 <=16.7ms each on reference physical device, <1% frames above budget in defined scripted journeys (proposed, measure both UI/raster and jank). Don't claim 60fps from emulator/debug. Profile mode DevTools/frame timings. Use targeted Riverpod selectors, const widgets, local timer text repaint, RepaintBoundary only when measured benefit, ListView.builder and paged queries, downsample artwork and bounded cache, no audio metadata extraction or DB scans on main UI isolate, use native/worker background tasks for large scans. Batch DB upserts, indexed queries, debounce search ~200ms, avoid per-tick DB writes except cue marker. Avoid continuous animation on static timer, excessive blur/opacity layers, unnecessary wake locks. Monitor memory across repeated sessions and battery in 60-min session. See Testing.md.

## 9. ADR decisions to revisit
ADR-01 local SQLite vs preferences: relational playlists and snapshots justify SQLite. ADR-02 Android-first, iOS capability fallback. ADR-03 one coordinator and audio owner. ADR-04 Docker build env separated from device execution. ADR-05 no backend/purchases MVP. Record any changed assumptions, evidence and affected tests before implementing alternatives.
