# FocusFlow — Phase 4 Implementation Report (Pomodoro Core Engine)

Date: 2026-11-26 · Status: **for review — implementation complete, NOT fully done** (physical-device, TalkBack and performance verification are BLOCKED: no phone connected). Do not start Phase 5 until reviewed.
Roles (AGENTS.md) performed sequentially by the primary agent: product-architect, flutter-implementer, platform specialist (clock/orientation), database-specialist, ui-accessibility-reviewer, security-reviewer, qa-performance-tester. No subagents were used.
Engine design and rules: `docs/POMODORO_ENGINE.md`.

## 1. Summary
A standalone, offline Pomodoro engine is implemented end to end: validated setup, immutable versioned session config, pure deadline-based state machine, Android monotonic clock adapter with boot identity, one app-scoped serialised coordinator, durable `active_session` snapshots with optimistic revisions, cold/warm recovery, event-level five-second cue tokens (no audio), and the Setup / Active / Stop / Recovery / Completion UI with a route guard and route-level orientation preference. Local gates in Docker: format **0 changed**, analyze **No issues found**, **407/407 tests passed** (Phase 3: 263), coverage **94.4 %** excluding generated code (timer domain ≈ 99 %), debug APK built, no new permission, no schema change, no new dependency.

## 2. Prerequisites (evidence-based)
| Item | Status | Evidence |
|---|---|---|
| Docker dev environment | PASSED | Docker Desktop 29.9.3 (had to be started); every command below ran in `focusflow-dev:flutter-3.50.1` |
| Flutter SDK / Dart | PASSED | Flutter 3.50.1 / Dart 3.14.0 (image) |
| Riverpod / go_router | PASSED | flutter_riverpod 3.5.0, go_router 18.1.4 (lockfile unchanged); existing tests pass |
| Drift schema v1 incl. `active_session`, `session_effects` | PASSED | schema already matched Database_local.md; repository added, no migration |
| Settings repository/controller | PASSED | reused for last valid setup; serialised writes |
| Themes / design components / countdown display | PASSED | reused unchanged; 6 goldens pass without regeneration |
| Phase 1 clock PoC | PARTIAL (reference) | design re-implemented cleanly; its device hypothesis (Stopwatch excludes sleep) is still unverified |
| Physical Android device | **BLOCKED** | `adb devices -l` → empty list; `flutter devices` → no devices |
| `DEVELOPMENT_ROADMAP.md` | NOT PRESENT | `TRACKER.md` used for phase numbering (as in Phases 2–3) |
| Git | NOT PRESENT | repository is not under git; diff checked by file review |

## 3. Scope
Done: configuration + validation, immutable snapshot, pure engine, clock/scheduler ports + Android adapter, coordinator, Drift snapshot repository, recovery, setup/active/recovery/completion UI, route guard, orientation preference, visual warning, deterministic cue events, tests, documentation.
Not done (out of scope, no fake controls): audible cues and music (Phase 7), DND / keep-awake / background reminders (Phase 8), history/statistics, Quick start card and Progress tab (spec gap per CLAUDE.md), iOS clock adapter, CI/CD. Existing audio/DND/awake preferences are preserved and recorded as *intent* in the session config, never activated. Setup shows a truthful "Timer only …" note instead of toggles.

## 4. Implementation plan as executed
1. Audit (docs, Phase 1–3 reports, schema, PoC, Docker) → plan recorded in chat before edits.
2. Domain + clock contracts + 54 domain tests → gate passed (analyze clean, 51 → 54 tests).
3. Repository + coordinator + 58 data/application tests → gate passed (131 pomodoro tests).
4. UI, route guard, orientation, lifecycle + 22 widget tests; adapted 5 Phase 2/3 tests whose placeholders were replaced or whose startup now also restores the session.
5. Full regression, coverage, goldens, APK, review, documentation.

## 5. Files
Created (production):
- `lib/core/clock/clock.dart`, `lib/core/clock/platform_session_clock.dart`, `lib/core/id/session_id.dart`, `lib/core/platform/orientation_port.dart`
- `lib/features/pomodoro/domain/{pomodoro_config,session_config,session_snapshot,timer_engine,session_recovery,session_repository}.dart`
- `lib/features/pomodoro/data/drift_session_repository.dart`
- `lib/features/pomodoro/application/{session_coordinator,session_state,cue_sink,setup_controller}.dart`
- `lib/features/pomodoro/presentation/{session_screen,active_session_view,recovery_completion_views,session_text}.dart`
- `lib/app/orientation/preferred_orientation.dart`

Modified (production):
- `android/app/src/main/kotlin/dev/focusflow/focusflow/MainActivity.kt` — `focusflow/clock` channel (`elapsedRealtime`, `BOOT_COUNT`); no manifest change.
- `lib/app/providers.dart` — clock, scheduler, session repository, cue sink, ID generator providers.
- `lib/app/app.dart` — startup awaits session restore; `SessionLifecycleObserver` forwards resume.
- `lib/app/router/app_router.dart` — `/session` → `SessionScreen`; `sessionOpen` route guard (`refreshListenable` + `redirect`).
- `lib/app/router/app_shell.dart` — portrait preference for shell routes.
- `lib/features/pomodoro/presentation/focus_setup_screen.dart` — placeholder replaced by the real setup.

Tests created: `test/helpers/{fake_clock,session_harness}.dart`, `test/core/clock/platform_session_clock_test.dart`, `test/features/pomodoro/domain/{pomodoro_config,timer_engine,session_recovery,value_semantics}_test.dart`, `test/features/pomodoro/data/drift_session_repository_test.dart`, `test/features/pomodoro/application/session_coordinator_test.dart`, `test/features/pomodoro/presentation/session_flow_test.dart`, `integration_test/session_flow_test.dart` (device only, not run).
Tests modified: `test/app/app_shell_test.dart` (setup replaces "Saved configuration" placeholder; `/session` placeholder test replaced by a route-guard test; fake clock + in-memory session repo for startup tests), `test/features/themes/theme_selection_screen_test.dart` (in-memory session repo where settings are faked). No assertion was weakened.
Docs: `docs/POMODORO_ENGINE.md` (new), this report (new), `Architecture.md` §3 status, `Database_local.md` Phase 4 status, `Design_System.md` Phase 4 status, `Testing.md` §5 note, `README.md` (integration test comment), `TRACKER.md`.
Unchanged: `pubspec.yaml`, `pubspec.lock`, schema, `AndroidManifest.xml`, goldens. Temporary helpers live in git-ignored `build/phase4/`.

## 6. Decisions and clarifications
| # | Topic | Decision | Why / reference |
|---|---|---|---|
| P1 | Terminal ordinal | completed = `phaseCount`; cancelled = current ordinal | explicit storage mapping requested; schema only requires ≥ 0 |
| P2 | Recovery projection | running recovery projected in memory, persisted only on Resume (or completion) | Phase 4 brief §9; Architecture §3 did not define it → recorded there |
| P3 | Cue on catch-up / Resume | current warning second marked handled, never emitted | no historical cue / no cue because the screen opened; at-most-once |
| P4 | Late cue | dropped if its write outlived its second | prevents overlapping late cues; at-most-once preferred |
| P5 | Degraded persistence | keep projecting, suppress cues, explicit "Retry saving", no auto-retry loop | "no silent success, no infinite retry" |
| P6 | Stop | write `cancelled`, then delete if no obligations | durable terminal record first; crash gap → cancelled recovery cleans up |
| P7 | Orientation | shell portrait, live session landscape, recovery/completion portrait, none on ≥ 600 dp | Architecture §5; Android 16 ignores on large screens |
| P8 | Recovery/completion presentation | full portrait views, not sheets over the clock | simpler, robust at 200 % text; deviation from prototype sheets (Low) |
| P9 | Actual elapsed | wall elapsed incl. pauses; exact in-process, "≈" after cold start, "Unavailable" if implausible | no pause history in schema; no schema change without approval |
| P10 | Clock timeout | adapter call bounded to 1 s; fallback origin kept continuous, boot token null | startup must not hang; found by a failing widget test |
| P11 | Custom values | restored after restart only if Custom was last selected | settings store one focus/break pair (no schema change) |
| P12 | Back on recovery | no-op (explicit Resume/End required) | recovery must not be bypassed |

Conflicts flagged, not resolved here: prototype v0.2 Quick start / Progress / history still lack PRD/Database_local/Testing updates; strings are still English constants (Phase 3 D8).

## 7. Database
**No schema change**, no migration, schema version still 1. New repository over existing columns; mapping documented in `Database_local.md` "Implementation status (Phase 4)". Existing `session_effects` cleanup markers are never deleted; a pending one blocks a new Start with an explanation (tested).

## 8. Acceptance mapping and tests
| PRD / Test | Status | Evidence |
|---|---|---|
| AC01 / T01, T02 | PASSED (local) | `pomodoro_config_test.dart` (totals, bounds, parse), `session_flow_test.dart` setup group (disabled Start + reason, no persistence of invalid input, persistence of valid) |
| AC02 / T03 | PASSED (local) | concurrent/double Start → one row, one scheduler (repository + coordinator + widget) |
| AC02 / T04 | PASSED (local) | 2 × 25/5 fake time: F1 B1 F2 B2 → completed at exactly 60 min, never negative |
| AC02 / T05 | PASSED (local) | pause at 12.3 s, +10 min: 12 300 ms kept, no cues, no wakeups |
| AC02 / T06 | PASSED (local) | Keep going / End / back / completion while dialog open (dialog closes, completion once) |
| AC03 / T07, T08 | PARTIAL — event level only | 5,4,3,2,1 once per focus and break incl. final break, none at 0; no audio exists |
| AC03 / T09, T10 | PASSED (event level) | pause/resume at 3 s, duplicate ticks, jump 6→2, multi-phase jump, late timers, stale callbacks |
| T11 | DEFERRED (Phase 7) | revision carried in `CueEvent` for future stale rejection |
| AC07 / T12 | PASSED (fake clock) | wall ±1 h while alive: unchanged; cold start with clock moved back → invalid, nothing invented |
| AC07 / T13 | PARTIAL | warm resume catch-up, duplicate lifecycle callbacks, cold recovery (same boot, boot mismatch, paused, warning window) pass in unit/widget tests; **device lock/background/kill NOT TESTED** |
| AC05 / T20, T21 | PARTIAL | widget level: 5 themes, 200 % text at 5 viewports, tap-target/label/contrast guidelines, orientation requests/restores, large-screen no preference; **device rotation/TalkBack NOT TESTED** |
| AC07 / T24 | PASSED (local) | no permission, no network, no playlist required |
| T28 | PASSED (local) | failed insert/update/clear/load, corrupt JSON, unsupported version, broken invariants, pending cleanup marker, safe retry |
| T29 | PARTIAL | cue disabled → `audible=false`, warning stays; music pause deferred |
| T30 | PASSED (local) | final break finished while dead → completion once, approximate actual, no cue |
| AC07 performance / boundary ≤ 1 s on device | NOT TESTED | no device |

## 9. Commands and results (all in Docker, `docker compose run --rm -T dev …`)
| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test integration_test` | `Formatted 94 files (0 changed)`, exit 0 |
| `flutter analyze` | `No issues found! (ran in 100.7s)`, exit 0 |
| `flutter test --coverage` | `00:31 +407: All tests passed!`, exit 0 |
| `flutter test test/goldens` | `+6: All tests passed!` (no regeneration) |
| `flutter build apk --debug` | `✓ Built build/app/outputs/flutter-apk/app-debug.apk` (Gradle 110.7 s), exit 0 |
| `aapt2 dump badging/permissions` | package `dev.focusflow.focusflow`, targetSdk 36; permissions `INTERNET` (debug tooling) + `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` — identical to Phase 3 |
| `adb devices -l`, `flutter devices` | no devices → device steps BLOCKED |
| `flutter test integration_test -d …` | NOT RUN (no device) |

Coverage (lcov, excluding `*.g.dart`): total **94.4 % (3213/3403)**. Timer domain: `timer_engine` 99.1 %, `session_recovery` 100 %, `pomodoro_config` 100 %, `session_config` 98.4 %, `session_snapshot` 97.9 %, `session_repository` 77.8 % (exception `toString`s). Coordinator 93.5 %, repository 97.9 %, clock adapter 100 %. Lowest new files: `cue_sink.dart` 16.7 % (logging sink unused in tests by design), `core/clock/clock.dart` 44 % (production `Timer` scheduler only runs on device).
APK: 201,439,215 bytes, sha256 `d602428086ecb0a020415b6a681caf52fbca70ed26685ddc483ea39c29e7b3cd`.

Defects found by tests during the phase and fixed: unmocked platform channel never replies in widget tests → bounded clock timeout and safe origin rule (P10); sticky Start bar in `bottomNavigationBar` took the full height (body height 0) → `Align(heightFactor: 1)`; setup content off-screen in a lazy list → plain scroll view; dart type-promotion bug in config decoding.

## 10. Device / profile evidence
**BLOCKED — none.** Not verified: elapsedRealtime adapter and `BOOT_COUNT` on a real device, Stopwatch behaviour across sleep, lock/unlock and app switch, force-stop/reopen and reboot recovery, rotation and orientation restore on a phone, large-screen behaviour, TalkBack announcements, one full session timing (boundary deviation ≤ 1 s), profile-mode UI/raster frame times, repeated start/stop memory. No 60 fps or timing-accuracy claim is made.
Device protocol (first run): `flutter test integration_test/session_flow_test.dart -d <id>` (asserts adapter source + boot token and a real-time countdown), then manual: 25/5 ×1 with screen lock mid-focus, app switch during warning, force-stop + reopen (expect recovery prompt), reboot (expect "estimated" disclosure), rotation in both landscape directions, TalkBack phase announcement, profile build with DevTools frame chart over 60 s of countdown.

## 11. Review findings (AGENTS.md severity)
- [Medium] No keep-awake yet: the screen can turn off during a session; timing stays deadline-based but relies on lifecycle resume to re-anchor the clock. Verify on device; keep-awake is Phase 8.
- [Medium] Clock assumptions unverified on device (Stopwatch vs sleep, `BOOT_COUNT` readability, channel latency). Fallback is safe and disclosed.
- [Low] Recovery/completion are views, not sheets (prototype deviation P8).
- [Low] Custom values not persisted when another preset is selected (P11).
- [Low] UI strings are English constants (no localisation framework yet).
- [Low] `pomodoro/application` imports the settings controller (application-to-application; no presentation cross-import).
- Security: no new permission, no network, no new dependency, no logging of paths/URIs/titles (cue/clock logs contain counts and timings only); `session_effects` obligations preserved; no destructive DB reset; invalid rows are removed only on explicit user choice. No critical/high findings.
- Performance (static review only): one scheduler wake per displayed second while running, none while paused/idle; ≤ 6 writes per phase; slot-level selectors; no tick animation; segments memoised per config. Not measured.

## 12. Known limitations and technical debt
1. Device verification gap (§10). 2. No audible cue / music arbitration (Phase 7) — AC03 is event level only. 3. No keep-awake/DND/background reminders (Phase 8). 4. Actual elapsed after a cold start is approximate; no pause history stored. 5. iOS has no continuous-clock adapter (fallback only). 6. Phase 2/3 debts remain: debug-key release signing, missing `DEVELOPMENT_ROADMAP.md`, repository not under git, no localisation.

## 13. Definition of Done
- [x] Configuration and totals match PRD (AC01)
- [x] Pure deadline engine with deterministic tests
- [x] Exactly one active session (transaction + idempotent Start)
- [x] Phase transitions, pause/resume/stop/back correct (local tests)
- [x] Visual 5-second warning and cue-token contract without replay (event level)
- [x] Durable snapshot and recovery (local tests) — [ ] **on device: NOT TESTED**
- [x] Setup/active/recovery/completion usable in five themes (widget tests)
- [x] Orientation preference requested/restored, adaptive fallback (widget tests) — [ ] **on phone: NOT TESTED**
- [x] Standalone timer offline, no additional permission
- [x] Format / analyze / unit / repository / widget tests / debug build pass
- [ ] Physical device integration and profile checks — **BLOCKED**
- [x] No unrelated code or future integrations introduced

**Phase 4 status: implementation complete, NOT fully done** — mandatory device checks are blocked.

## 14. Recommended next steps (before Phase 5)
1. Owner review of this report, `docs/POMODORO_ENGINE.md` and decisions P1–P12.
2. Connect a phone; run both integration tests and the §10 protocol; record measured boundary deviation and frame timings; confirm or correct the Stopwatch/BOOT_COUNT assumptions.
3. Decide whether keep-awake should move earlier than Phase 8 if screen-off during sessions proves disruptive.
4. Decide on the v0.2 scope (Quick start, history/Progress) and update PRD/Database_local/Testing before building it.
5. Then Phase 5 — Local Music Library.
