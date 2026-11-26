# FocusFlow — Phase 4: Pomodoro Core Engine

## 1. Role and objective

Act as a Senior Flutter Engineer, Dart Domain Architect, Android Platform Engineer and QA Engineer. Implement the standalone Pomodoro feature of FocusFlow: a deterministic, deadline-based, offline-first timer with recoverable sessions, an accessible UI and a clean contract for later audio integration. This is a solo-developer project. Prefer pragmatic separation of concerns and verified correctness over speculative abstractions.

## 2. Mandatory context and prerequisites

Before any edits, read README.md, CLAUDE.md, AGENTS.md, PRD.md, Architecture.md, Database_local.md, Design_System.md, DESIGN_PROMPT.md, Security.md, Testing.md, DEVELOPMENT_ROADMAP.md, IMPLEMENTATION_PROMPT.md, docs/TECHNICAL_FEASIBILITY.md, docs/PHASE_02_IMPLEMENTATION_REPORT.md, docs/PHASE_03_IMPLEMENTATION_REPORT.md and docs/DESIGN_SYSTEM_IMPLEMENTATION.md where present. Always consult Database_local.md even for UI tasks. Locate actual files rather than assuming paths. Inspect Git status, source, dependencies, migrations, tests, design prototype and previous PoCs. Preserve unrelated edits.

Verify Phase 2/3 foundation: Docker, Flutter SDK, Riverpod, router, Drift schema, settings repository, themes, countdown display and adaptive components. Classify relevant prerequisites PASSED, FAILED, PARTIAL, BLOCKED or NOT TESTED, based on evidence. Do not fabricate reports. If prerequisites are missing, complete only independent work. Resolve conflicting specs transparently; request approval for major architecture, product, destructive or breaking schema changes. Record a small implementation plan (affected files, acceptance IDs, risks, tests, order) before editing. Routine non-destructive tasks may proceed after recording the plan.

Latest approved decision: no CI/CD, GitHub Actions, remote builds or deployment automation. Use the existing Docker-first local workflow. Treat old CI requirements in project docs as superseded.

## 3. Scope and boundaries

In scope: validated configuration, immutable session configuration, pure timer state machine, clock/scheduler ports and Android clock adapter if needed, session coordinator, durable snapshots, recovery, setup/active/completion UI, route-scoped orientation preference, visual warning and deterministic cue events, local tests and documentation.

Out of scope: MP3 scanning, playlists CRUD, playback engines, audible cue playback and audio arbitration (Phase 7), DND, wake-lock and background services/reminders (Phase 8), history/statistics, monetization, accounts, network, full iOS platform parity, CI/CD. Do not create fake working toggles for deferred features. Show a truthful unavailable/deferred state or omit these controls until implemented; timer must work without them. Preserve existing preference values, including audio/DND/awake options, without activating them. Do not install future-feature packages.

## 4. Business rules and configuration

- Classic = 25/5 minutes; Deep Focus = 50/10; Custom = integer focus 1–180 min and break 1–60 min, repeats 1–20. Default Classic, 4 repeats, custom 25/5. Validate at UI and domain boundaries; reject blank, fractional, negative, nonnumeric and out-of-range input. Disable Start for invalid inputs and explain inline. Switching preset must have deterministic behavior; preserve custom inputs as appropriate to approved PRD.
- Cycle = focus + break, including final break. Start immediately enters Focus 1, no initial countdown or extra warning duration. Total = repeats × (focus + break), focus total = repeats × focus. 25/5 ×4 = 120 min total, 100 min focus; 50/10 ×2 = 120 min total. Max 20 cycles/40 phases. Use integer seconds or milliseconds internally; no floating-point duration accumulation.
- Persist last valid setup settings via existing repository. Start captures an immutable, versioned config snapshot (duration, cycles, nullable playlist and relevant existing preferences); do not mutate running configuration when settings change. Use null/empty track snapshots for timer-only mode according to the schema. No music or permission required.
- Start is idempotent, even under double tap/concurrent requests. One active session, one app-scoped coordinator, one logical scheduler. Only navigate to active screen after durable start succeeds. Reject invalid commands without side effects.

## 5. Pragmatic feature architecture

Follow existing Architecture.md and Phase 2 conventions, rather than introducing parallel infrastructure. Suggested boundaries:

```text
lib/core/clock/                     # clock + scheduler contracts/adapters
lib/features/pomodoro/
  domain/                          # config, phase, state, reducer/engine, cue token
  application/                     # app-scoped coordinator, commands, effects
  data/                            # Drift snapshot repository
  presentation/                    # setup, active, recovery, completion
lib/app/                           # provider and route composition
```

Domain is pure Dart: no Flutter widgets, Riverpod, Drift, platform channels or audio plugins. Domain computes state and intended events, application owns serialized effects, data implements persistence contracts, platform adapters supply clocks/orientation. Reuse existing clock, repositories, design tokens, UI components and router. Do not create generic base classes or a separate use-case class for trivial actions. ProviderScope/router/database remain stable across themes, rotations and navigation. Keep coordinator alive while a session exists, dispose scheduler/listeners when no longer needed. Never instantiate timer in build().

## 6. State machine and time model

Use a finite state model consistent with Architecture.md: idle, running(focus/break), paused(same phase), completed, cancelled. Recoverable is a startup UI wrapper, not an independent running timer. Warning is derived from remaining time (0 < remaining <= 5 seconds), not another phase. Use sessionId, zero-based phaseOrdinal (0..2×cycles−1 for active phases), phase kind, cycleIndex, duration and revision; map terminal representation explicitly to documented storage. UI cycle numbers are one-based. Define and test legal transitions and invariants.

- Start → running focus 1. At deadline, focus → break; break → next focus or completed after final break. Boundary at exactly zero; never negative. Do not add artificial one-second delay showing 00:00.
- Pause first reconciles the current instant, freezes exact remaining milliseconds, clears active deadline, cancels scheduler/cues. Resume uses now + frozen remainder for the same phase. No elapsed time during user pause. Repeated pause/resume/stop must be safe.
- Stop confirmation does not pause session; cancel leaves session intact. Confirm cancels active session, stops pending effects, durably records terminal state, then returns to setup. If completed while dialog is open, dismiss it and show completion once. Back/gesture uses same confirmation. Terminal transitions are idempotent; no stale callback can reopen a session.
- At simultaneous boundary/command, serialize commands and reconcile deadline first, so completed sessions cannot be paused or stopped retroactively. Document ordering and test it.

Use an injected clock and scheduler. Live source of truth is a monotonic deadline, not a decrementing counter. On Android prefer verified SystemClock.elapsedRealtime() (includes deep sleep); reuse or implement a narrow Kotlin platform adapter when needed. Do not assume Dart Stopwatch or a platform clock includes suspend time or has a cross-process epoch without verification. Keep clocks in consistent units and origins; use coherent samples of monotonic and UTC time, document bridge latency and fallback. Do not call platform channels for every frame or use UTC as live monotonic time. Use a validated adapter or calibrated sampling with resynchronization on lifecycle resume; any unverified fallback must be labeled with limitations.

```text
remainingMs = max(0, deadlineMonotonicMs - monotonicNowMs)
displaySeconds = ceil(remainingMs / 1000)
nextDeadline = previousDeadline + nextPhaseDurationMs
```

Scheduler merely requests reconciliation. Prefer one next-event scheduler or modest periodic sampling (100–250 ms near boundary if needed), not multiple per-widget timers. Emit display updates only when displayed second or relevant state changes; no per-frame SQL or full-screen rebuild. Late callback uses original phase deadline, not callback time, for next phase. Catch up across elapsed phases in a bounded loop (at most configured remaining phase count). If a phase has expired, reconcile before cue handling. No replay of past transitions as user-facing effects. No network time, busy waiting, silent audio keepalive or fake exact background guarantees.

## 7. Five-second warning and future audio contract

Implement visual warning and deterministic cue eligibility/event generation only. Actual audible playback and music pause/resume integration are deferred to Phase 7. Do not claim AC03 fully passes yet.

For uninterrupted foreground phase, generate one eligible cue at each displayed second 5,4,3,2,1, never at 0. Both focus and break, including final break, follow the same rule. Use CueToken(sessionId, phaseOrdinal, secondsRemaining); associate revision for stale event rejection without changing deduplication identity. Persist last_cue_second before dispatching an eligible event, reset only on new phase. If storage fails, suppress undurable cue and report failure; at-most-once is preferred to replay after crash. Cue-disabled preference suppresses audible cue intent but visual warning remains. In the future warning state must still pause music even when cue is disabled.

If scheduler jumps 6→2, only cue 2 is eligible, not 5/4/3. If phase already expired, transition/reconcile first and never emit historical cues. Pause during warning stops cue events; resume at same displayed second must not replay it; only later eligible seconds may emit. Recovery must not replay a cue from a phase/second elapsed during downtime or cue at the recovered current second merely because the screen opened. No stale effects after pause/stop/transition. Deduplication applies across duplicate ticks, route rebuilds and persisted recovery. Define typed events/policies, not a premature production AudioCoordinator. Use a fake/recording effect sink for tests; no audio engine required.

## 8. Session coordinator and concurrency

One app-scoped coordinator owns serialized Start, Tick/Reconcile, Pause, Resume, Stop, Restore, EndRecovery and completion acknowledgement. Use the existing Riverpod DI and a simple serialized command queue or equivalent mechanism. Enforce at most one pending tick/reconcile or coalesce repeated ticks to prevent backlog. Session ID/revision invalidates stale scheduled callbacks and async operations. Do not hold long-running external operations in the critical queue. Define failure behavior, rollback or recoverable state, and avoid a poison queue after an exception.

Persist durable state changes before emitting externally visible committed transition effects; no successful Start/navigation before DB commit. Reconcile time again after slow I/O, without resetting deadlines. Guard against duplicate completion, rapid start/stop, pause/resume during transition, stale callbacks from previous session, and failed transaction. For durability failures do not silently report success: retain or reload the last committed snapshot, stop unsafe effects, show actionable error and provide a safe retry/recovery path. Avoid infinite retry loops. Test interleavings with controlled futures.

## 9. Local persistence and recovery

Database_local.md is canonical. Reuse `settings`, `active_session` (singleton_id=1), `session_effects` if present, and approved Drift schema. Do not add history or duplicate storage. Validate versioned config JSON and phase ordinal, status, revision, nullable fields, pause remainder and cue marker. Use UTC epoch milliseconds for durable fallback, monotonic deadline plus verified boot identity where available; never infer same boot from uptime alone. No raw audio paths in logs.

Persist at Start, Pause, Resume, phase transition, eligible cue marker, terminal and necessary recovery/acknowledgement; no normal per-second or per-frame writes. Atomic transactions ensure one session even under concurrent Start; update phase/deadline/revision/cue reset together. Do not use INSERT OR REPLACE in a way that drops another active record or its effects. Respect session_effects foreign key and pending cleanup ownership. Terminal record retained until summary is handled and any owned effects cleanup obligations are resolved. Phase 4 creates no DND/reminder effects; do not silently delete preexisting pending cleanup markers from earlier code or PoCs. If unresolved, surface blocker and preserve durable data. Do not silently wipe a database on failure.

Recovery rules:
- Warm background/resume: reconcile elapsed time based on valid monotonic source; no assumption that lifecycle callbacks are delivered. User pause remains paused. Avoid historical cue replay. Foreground state restored immediately after reconciliation.
- Cold process restart: load and validate snapshot. If running and same-boot monotonic deadline is trustworthy, project elapsed phases; otherwise use validated UTC fallback, disclose clock ambiguity and ask user to resolve rather than assert accuracy. If still active, present Resume/End; no sound/DND/music or timer effects before explicit consent. For running recovery, project elapsed real time until Resume is accepted, then reconcile again; for paused recovery preserve exact frozen remainder. This projection policy is a documented clarification of Architecture.md; flag conflicts. If deadline passes while recovery prompt open, show completion once. No historical cue emission.
- Completed recovery: show completion without old cues; cancelled recovery: return to setup, honoring cleanup obligations. Invalid/corrupt snapshot, unsupported config version, boot mismatch or implausible wall-clock changes: present safe recovery choice and diagnostic, never invent remaining time. No destructive reset of playlists/settings.
- Completion summary includes completed focus count/cycles, planned and actual elapsed summary where derivable. Label actual time as unavailable or approximate if snapshot does not support reliable active elapsed (e.g. cold recovery with pause history); do not invent measurements or migrate schema without approval. Define whether elapsed includes pauses; if displaying both active and wall elapsed, label clearly and test.

## 10. User interface and routing

Reuse Phase 3 design system and approved prototype. Keep MVP UI English and strings consistent/externalized per project convention. Implement functional portrait Setup: Classic/Deep Focus/Custom cards, validated numeric input/stepper, repeat count, planned and focus totals, Start, loading/disabled/error states, timer-only mode. Display future playlist/DND/awake options truthfully as unavailable/deferred if needed; no permission prompts or fake functionality.

Active Focus: outside bottom nav; large stable tabular MM:SS or H:MM:SS countdown, Focus/Break label, progress from actual remaining/phase duration, cycle X of N, next phase, warning label (Break in 5s / Focus in 5s / Complete in 5s), pause/resume, Stop confirmation. Use display-only components from Phase 3. No actual player controls. Theme switch and route rebuild must not reset timer. Use narrow provider selectors for remaining time/progress vs stable controls and phase. No continuous decorative animation, flashing or digit animations.

Completion: show completed focus count, completed cycles, planned duration, actual elapsed where valid, and Return to setup; acknowledge terminal durably. Route guard prevents direct active route with no valid session, duplicate routes, or bypassing recovery. Back/gesture follows same stop flow. Handle app reopen, process/activity recreation and navigation restoration with one coordinator.

Orientation: implement route-level portrait preference for setup and both landscape directions for active on supported phones, reapply/restore on normal exit, stop, completion, errors and route disposal. Serialize or guard asynchronous orientation calls against stale routes; not from build(). Native DND/wake lock/full focus mode remains Phase 8. Always provide adaptive portrait and large-window layout; never downgrade SDK, opt out of platform adaptivity or force orientation with unsupported tricks. Android large-screen restrictions may ignore orientation preference depending on target SDK. Verify actual device results, not just API success. Respect safe area, 48dp touch targets, 200% text scaling, five themes, reduced motion, meaningful TalkBack semantics; announce phase/completion once, not every second. Countdown remains manually queryable.

## 11. Performance, security and dependencies

Follow Security.md and Testing.md. No network, broad media permission, DND permission, exact alarms, background service, wake locks, external analytics, or sensitive file paths. No new dependency without justification, verified compatibility/license and lockfile update. No host SDK install without permission. Target 60 FPS on physical reference device; use profile mode and measured UI/raster timings, not debug/emulator claims. Avoid DB polling, UI isolate blocking, full screen per-tick rebuild, redundant clocks/subscriptions, repeated timer instances. Verify no leaked schedulers after repeated start/stop and no unnecessary wakeups when idle/paused. Keep startup light.

## 12. Local test matrix

Use fake clock/scheduler, recording cue sink, controlled async futures and in-memory/temp Drift. No real 25-minute waits for unit tests. Short durations or accelerated clocks may be injected only in test/debug fixtures, not exposed by production UI or bypassing production validation. Trace each test to Testing.md IDs; document partial cases for deferred integrations.

| Scenario | Expected | Reference |
|---|---|---|
| Presets, min/max, invalid input, totals | Correct validation and final break included | T01/T02 |
| Double/concurrent start | One committed active session, one scheduler | T03 |
| 2×25/5 fake time | F1 B1 F2 B2 complete; 60m, no negative values | T04 |
| Pause at 12.3s; advance 10m | Exact remainder, no cue while paused | T05 |
| Stop/back cancel, confirm, completion in dialog | No duplicate completion or navigation | T06 |
| 5..1 cue tokens for focus and break, final break | Once per eligible second; no 0s cue (event-level only) | T07/T08 partial |
| Pause/resume at 3s, duplicate tick | No repeated cue marker | T09 |
| Jump 6→2, jump multiple phases | Only eligible current cue; original deadlines | T10 |
| Late callback after stop/new session | Ignored by identity/revision | T03/T10; future T11 audio deferred |
| Wall clock ±1h while live | Monotonic timing unchanged | T12 |
| Background/lock, process death, boot mismatch | Valid reconciliation or explicit ambiguity | T13 |
| Rotate/large window/5 themes/200% text | No reset or inaccessible controls | T20/T21 |
| Offline/no playlist/no permission | Standalone timer works | T24 |
| Invalid snapshot, write failure, concurrent start | No silent data loss; safe retry/recovery | T28 |
| Cue disabled | Visual warning stays; audio arbitration deferred | T29 partial |
| Final break expires during suspension | Completion on recovery, no old cue | T30 |

Add tests for exact zero and fractional boundaries, 40-phase catch-up, paused recovery, duplicate lifecycle callbacks, rapid commands, slow transaction, completion acknowledgement, existing pending cleanup marker, provider lifetime, invalid direct route and orientation restore. Test actual DB schema/migrations where affected. Cover timer domain at proposed >=90% coverage (not a substitute for behavioral tests). Device verification: app switch, lock/unlock, force-stop/reopen (do not imply execution while stopped), clock change if authorized, rotate, offline mode, restart, one full session timing. Test system clock changes on a fake clock first; do not change host/device settings without approval. Physical profile: reference device/build mode/refresh rate, frame timings, boundary deviation <=1s under normal foreground conditions, repeated start/stop memory. Audible cue latency/overlap not measurable in this phase. Mark unavailable measurements BLOCKED/NOT TESTED, never fabricate pass.

## 13. Implementation batches and local quality gates

1. Audit prerequisites, clock PoC and current schema; record plan and blockers.
2. Pure configuration, state reducer and clock/scheduler contracts; deterministic domain tests.
3. Snapshot repository and transactional coordinator; recovery/cue event tests, failure paths.
4. Setup UI and active route; display, controls, adaptive/orientation behavior; widget tests.
5. Recovery and completion UI; integration and lifecycle tests.
6. Local regression, build, available device profiling; security/architecture review and reports.

After each batch run applicable local tests; do not defer all verification. Use verified Docker service/commands (examples, adapt to existing project):

```sh
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --coverage
flutter build apk --debug
flutter test integration_test -d DEVICE_ID
```

Run code generation only if needed and follow project policy. Device commands only when device available. No CI. Record actual command, exit/result, evidence, warnings and blocked checks. Do not suppress lint or weaken tests. Do not automatically commit/push.

## 14. Definition of Done and deliverables

Phase 4 is ready for review when: configuration and totals match PRD; pure deadline engine and deterministic tests pass; exactly one active session; all phase transitions and pause/resume/stop/back correct; visual 5-second warning and cue-token contract implemented without replay; durable snapshot and recovery verified; setup/active/recovery/completion screens usable with five themes; preferred orientation restored where supported and adaptive fallback works; standalone timer offline with no additional permission; formatting/analyze/unit/repository/widget tests/debug build pass; available physical device integration/profile checks reported honestly; no unrelated code or future integrations introduced. Unverified mandatory criteria prevent marking phase complete; record partial completion and blocker. AC01/AC02 and relevant AC05/AC07 are Phase 4 targets, AC03 event-level only; audio/DND release acceptance remains deferred.

Create `docs/POMODORO_ENGINE.md` (state transition table, clock contract, scheduler, cue event contract, persistence/failure/recovery rules, command concurrency, UI lifecycle and extension points) and `docs/PHASE_04_IMPLEMENTATION_REPORT.md` (prerequisites, scope, changed files, decisions, schema changes if any, acceptance mapping, test commands/results, coverage, build, device/profile evidence, known limitations, debt, blockers, DoD checklist and recommended Phase 5 steps). Update canonical docs and CLAUDE.md changelog if applicable only for verified approved changes; record ADRs only for significant new decisions. Use AGENTS.md review roles or report unavailable specialists and perform review duties explicitly.

Stop after Phase 4. Do not implement Phase 5 — Local Music Library. No audible cue playback, music player, DND, wake lock, background services, exact alarms, CI/CD or monetization. Prioritize correctness, recovery, simplicity, maintainability, accessibility and measurable performance. Report what is actually implemented and what remains unverified; wait for developer review before next phase.
