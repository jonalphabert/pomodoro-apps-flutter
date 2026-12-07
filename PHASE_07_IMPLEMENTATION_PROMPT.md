# FocusFlow — Phase 7: Pomodoro & Music Integration

## 1. Role, objective and scope

Act as a Senior Flutter Engineer, Dart Software Architect, Android Media Engineer, Audio Systems Engineer and QA Engineer. Integrate the existing Pomodoro Engine (Phase 4), Local Music Library (Phase 5) and Standalone Music Player (Phase 6) into one coherent offline focus experience. The project is maintained by a solo developer: prefer pragmatic feature-first architecture, simple testable policies and reuse over speculative abstractions.

Use the existing Docker development environment, Riverpod, go_router, Drift, just_audio, audio_service, audio_session and Phase 3 design system. Do not introduce CI/CD, GitHub Actions, backend, authentication, streaming, analytics, cloud sync, new host SDKs, privileged containers or automated Git stage/commit/push. No unrelated rewrites.

In scope: app-scoped audio arbitration, ownership handoff, immutable focus playlist and queue snapshot, preloaded countdown cue asset, music silence before cues, focus/break/pause/resume transitions, explicit user intent, OS interruption handling, media command filtering, safe persistence/recovery, sound settings, active focus UI, local automated tests and real device validation. Replace the temporary Phase 6 exclusion guard with phase-aware arbitration while preserving its safety guarantees. Timer must still work without media permission, valid songs, cue initialization or audio focus.

Out of scope: DND integration, wake lock, new timer foreground service, exact alarms, optional boundary reminder, native lifecycle hardening specific to Phase 8, session history/statistics, billing, premium themes, new audio formats, advanced equalizer/visualizer and iOS parity claims without verification. Preserve existing orientation behavior. Do not use silent audio or service abuse to maintain a timer. Phase 9 owns full release regression.

## 2. Mandatory context and prerequisite review

Read README.md, CLAUDE.md, AGENTS.md, PRD.md, Architecture.md, Database_local.md, Design_System.md, Security.md, Testing.md, DEVELOPMENT_ROADMAP.md, IMPLEMENTATION_PROMPT.md, and DESIGN_PROMPT.md where relevant. Read actual docs/TECHNICAL_FEASIBILITY.md, docs/PHASE_02_IMPLEMENTATION_REPORT.md through docs/PHASE_06_IMPLEMENTATION_REPORT.md, docs/DESIGN_SYSTEM_IMPLEMENTATION.md, docs/POMODORO_ENGINE.md, docs/MUSIC_LIBRARY.md and docs/MUSIC_PLAYER.md. Inspect actual source, Git status, lockfile, Android manifest, native/service setup, provider lifecycle, timer clock and event contract, schema/migrations, media resolution and player authority. Inspect approved prototype if available. Preserve user changes. Always consult Database_local.md before persistence changes.

Use DEVELOPMENT_ROADMAP.md for phase numbering; no CI/CD even if older files mention it. PRD defines behavior, Architecture boundaries, Database_local persistence, Design_System presentation, Security safeguards and Testing acceptance evidence. Report exact conflicts with code or docs and recommended resolution; never silently weaken requirements. Review the real results of Phase 1 audio priority PoC, Phase 4 cue token persistence/recovery, Phase 5 URI/playlist contracts, Phase 6 command dispatch, engine ownership and interruption behavior. Classify prerequisites PASSED, FAILED, PARTIAL, BLOCKED or NOT TESTED. Reports are not proof that implementation exists. Do not assume phases are complete. If prerequisite fails, complete independent tasks only and record blockers.

Before edits, produce a concise plan with impacted files, actual dependencies, risks, acceptance IDs (P-02/P-03/P-06; AC02/03/04/05/07, T03–13, T17–21, T24/25/28/29/30 as applicable), verification, assumptions and scope. Approval required for destructive operations, breaking schema changes or major deviations; reversible in-scope work may proceed. Use AGENTS.md roles or explicitly perform their reviews. Verify each small implementation batch.

## 3. Business rules and invariants

Preserve Phase 4 timing: Classic 25/5, Deep 50/10, custom 1–180 min focus, 1–60 min break, 1–20 cycles, final break included. Start immediately in Focus 1, no pre-start countdown. Five last seconds are part of each phase, not extra time. No zero-second beep. Timer uses its existing monotonic deadline and state machine; audio load, pause, persistence, focus denial or cue failure must not extend phases or alter elapsed time.

Priority (highest first): OS/safety interruptions, countdown cue, focus music, standalone music. Priority never overrides OS mute, DND, volume, audio focus, call or route safety. No simultaneous audible music and cue. If silence cannot be established, suppress cue and show visual warning rather than knowingly overlap. This is a safety fallback, not a passing result for an uninterrupted normal foreground run.

| Timer state / condition | Music desired | Cue desired |
|---|---|---|
| Idle, explicit standalone intent | Existing standalone playback | None |
| Accepted session Start, focus >5s | Focus queue only, if valid and permitted | None |
| Running focus >5s | Play/resume if user intent and OS permit | None |
| Running focus 5..1s | Pause, preserve position | One eligible short cue per second |
| Running break >5s | Pause, preserve position | None |
| Running break 5..1s | Pause, preserve position | One eligible short cue per second |
| Paused session (any phase) | Pause | None |
| Recovery awaiting consent | Silent, no autonomous play | None |
| Terminal completed/cancelled | Stop/release focus owner | Stop/invalidate |
| OS unsafe interruption | Pause/silence regardless of phase | Suppress/cancel |
| Cue disabled or gain zero | Same phase-based music gate | No audible cue, visual warning remains |
| No playlist / empty / all unavailable | Silence; timer proceeds | Eligible cues if permitted |

Default focus repeat-all; use settings.focus_shuffle (default off) captured at Start; repeat behavior does not inherit standalone repeat/shuffle. Normal break and timer pause preserve exact track and position. User pause is distinct from automatic pause and remains effective across future focus phases. No standalone autoplay on session completion/cancellation, recovery, app restart or focus regain. No music during final break. A cue failure never stops timer. No media permission prompt at session Start or cold recovery; user can choose timer-only mode.

## 4. Architecture, ownership and contracts

Reuse the actual Phase 4 SessionCoordinator and Phase 6 PlaybackCoordinator/AudioHandler, not parallel timer/player implementations. Add an app/application-level AudioCoordinator for arbitration across features. It observes committed timer state/events and music state, computes desired effects and gates all audio commands. Keep timer domain pure Dart and independent of Flutter/plugin/Drift APIs. Keep pure audio policy/reducer testable without platform dependencies. Composition root wires existing Riverpod providers. Avoid circular dependencies and direct feature presentation imports. One authoritative owner of music commands/native queue; AudioCoordinator is policy authority and delegates actual music operations to the existing playback coordinator. No two competing command queues that wait on one another; document command ingress and lock/operation ordering.

Possible layout (adapt to existing architecture):

```text
lib/app/                 # composition, cross-feature integration if appropriate
lib/features/pomodoro/   # existing engine, session controller, presentation
lib/features/music/      # existing playback authority, repositories, UI
lib/core/audio/          # shared policy/ports or appropriate application module
assets/audio/           # bundled original or licensed short cue
```

One logical music owner enum none/standalone/pomodoro; one existing music AudioPlayer and one dedicated short cue player at most. Cue player is not another music engine, does not own a playlist and does not publish its own media session. Use one shared OS audio-session policy and one AudioHandler/media service. No player in widgets or per route/phase. If service/UI uses multiple isolates or engines, verify a single owner with explicit IPC/proxy; Dart static singletons are not cross-isolate guarantees. Service must be able to validate current authorization and phase deadline before any playback; if it cannot access reliable current state, fail silent. Reconnect without reinitializing active audio.

Minimal public contracts should expose existing equivalents of: immutable timer snapshot with sessionId, revision, phaseOrdinal, status, remaining/deadline; committed phase/cue events; music queue snapshot, effective order, current entry ID, exact position, desired/observed state; cancellable/bounded prepare, requestPlay, pause, stop, seek, gain and observed state; cue preload, trigger, stop, completion/failure; audio permission/interruption events. Use injected clocks and fake adapters. Prefer small concrete interfaces where needed rather than a new framework. Document source of truth for each field. Music requests acknowledge command dispatch rather than full track playback. UI and OS controls must go through the same owner/phase policy, never call decoder directly.

## 5. Start, ownership handoff and queue snapshot

When Start is accepted, persist immutable session configuration and ordered focus track IDs before publishing committed session effects, using existing singleton transaction and versioned config schema. Read selected playlist through bounded repository queries; preserve stable internal track UUIDs; capture canonical order and stable shuffle order/seed if enabled. Do not duplicate MP3 files or eagerly decode the entire playlist. If the playlist read fails, distinguish missing/empty from storage failure; keep timer-only mode available, explain issue, and do not invent a queue. A truly failed session transaction is not successful Start. Avoid unnecessary delay in starting timer: only bounded configuration snapshot preparation before commit; audio load after commit. Keep Start idempotent and prevent concurrent active sessions.

At handoff, gate standalone commands immediately, invalidate all outstanding standalone load/play/seek and native completion effects, snapshot standalone queue/current position as needed for ownership diagnostics/runtime handoff, then stop standalone and confirm silence. Even when the same playlist was playing standalone, start the focus snapshot from its own selected first eligible item (PRD), not the standalone position. Do not auto-restore standalone at terminal state. No requirement to persist standalone queue beyond process death. Do not let a slow stop delay timer or hold timer command lock. If silence fails, use safe app-local mute/stop fallback, keep new playback and cues blocked until confirmed safe, show error and allow timer-only operation. No blind owner switch followed by simultaneous starts.

While focus session active (running, paused, or pending recovery), reserve ownership for that session, including when no music is selected. No unrelated standalone playback. Snapshot is immutable for the session: playlist edit/delete, rescan, library sorting and settings.focus_playlist_id changes affect future sessions only. Resolve each track at playback via approved MediaStore/SAF resolver; never guess filesystem paths. Missing/revoked/corrupt entries skip boundedly through candidate queue, preserve playlist references. Repeat-all must not produce infinite retry when all fail; Repeat One standalone rules remain unchanged. Use the existing queue authority to avoid double auto-advance/shuffle. Do not mark transient errors corrupt without evidence. UI displays timer-only or recoverable audio error if all candidates fail.

## 6. Countdown cue protocol and silence barrier

Use the existing Phase 4 CueToken(sessionId, phaseOrdinal, secondsRemaining) for 5,4,3,2,1. Revision/generation is a validity guard, not part of dedup identity. Preserve Phase 4 rule: cue marker persisted before eligible event dispatch; no replay after crash even if crash between marker and sound. If marker persistence fails, suppress cue and report storage failure; visual warning stays. Do not add a second independent cue scheduler or counter in widgets/audio player. Reconcile current monotonic phase and deadline before processing late events; if 6→2 only 2 is eligible, if phase expired no historical cue. Do not trigger current recovered second merely because app opens. Do not add a zero-second/completion beep unless requirements change explicitly.

Bundle a short original or properly licensed cue (prefer simple mono PCM WAV, total duration strictly below 250ms including any fades). Generate original synthetic tone locally if no approved asset exists; choose comfortable short attack/release to avoid clicks, normalize conservatively, no clipping, no forced loudness. Document duration, encoding, asset path, origin/license and checksum as useful. No downloading copyrighted music, runtime network requests, heavy waveform generation or TTS for every tick. Preload once before warning, reuse buffer/source, no per-cue disk decode if avoidable. Keep cue resource lifecycle bounded; release on terminal/dispose as appropriate and allow next session initialization. Test actual latency/overlap on hardware. Reuse compatible existing audio package for cue if it can provide preloading and reliable cancellation; otherwise justify a narrow native adapter or minimal dependency with license/compatibility evidence. Do not use system notification sounds as bypass of OS policy.

Silence barrier steps:

1. On entering warning (derived from committed running phase with 0 < remaining <= 5000ms), invalidate all pending music start/resume/auto-advance operations and close the phase playback gate, even if cue is disabled or music gain is zero.
2. Request pause on existing engine; confirm observed state and actual platform pause semantics; preserve queue/position. Boolean playing flag alone is not proof of silence.
3. If confirmation is too slow for the eligible tick, use bounded app-local mute/stop fallback, only if validated to establish silence. Cache position before destructive stop if possible. Do not mutate persisted user gain for temporary mute. If silence unconfirmed, skip cue and report degraded behavior. Never wait indefinitely or pause timer.
4. Revalidate session, phase, current second, token, generation, cue setting, OS permission/focus and pause state after every async boundary. Play only if it can complete inside the current eligible second/phase window; otherwise drop. Avoid overlap between cue instances. No queued historical beeps, no catch-up bursts. A bounded timeout does not itself cancel native effects; enforce cancellation/compensation.
5. At phase change, stop or invalidate pending cue and confirm it is no longer audible before resuming music. Keep break silent except eligible cues. Reopen gate only on running focus >5s after consent and OS/user policy allow; remove transient mute safely only when current authorization is still valid.

Target cue onset within 250ms of intended tick on normal uninterrupted foreground physical test, with exactly five cues per enabled phase and zero observed overlap. The cue asset duration and onset latency are separate metrics. Budget includes scheduler, durable marker write, pause barrier, native dispatch and output. Optimize by preloading and measuring; do not skip durable marker to fake timing. If safety and latency conflict, prioritize no overlap, record failed target and fix or seek explicit scope review. Bluetooth/device output latency must be measured/disclosed separately where relevant. Event logs alone do not prove sound was audible or silent; use device recordings or trustworthy audio instrumentation in addition.

## 7. Concurrency, phase policy and user intent

Build a pure reducer or equivalent testable policy that derives desired audio from current timer snapshot, ownership, explicit user intent, observed engine state, cue eligibility and OS safety. Distinguish: wants focus music, automatic phase pause, timer paused, user-suppressed music, unsafe system interruption, unavailable media, pending recovery, terminal cleanup. Do not treat every observed native pause as user suppression (Phase 7 automatic pauses must resume normally if otherwise allowed). Do not treat OS callbacks as user consent. Keep user suppression sticky across breaks, timer pause/resume, theme change and recovery. Explicit in-app Resume music clears it only during eligible running focus with safe audio access; timer Resume is separate and must not override manual music pause or interruption suppression. Resume-music command should not be allowed to queue latent autoplay during break/warning/paused/recovery. If desired, provide truthful disabled reason.

Use a single serialized ingress for short state mutations/authorization and generation guards for asynchronous native operations. Track session ID, phase ordinal, session revision, audio owner epoch, queue/entry identity, operation generation and user-intent revision as justified by actual concurrency model. Avoid overengineering: use minimal tokens that prove stale operations cannot affect new ones. Do not use a single revision that invalidates legitimate callbacks on every harmless UI update. Coalesce timer tick/position events; urgent Stop, pause, warning entry and OS interruption must close the playback gate and invalidate work without waiting on long load/play futures. Avoid reentrancy and circular awaits between session and audio coordinators. Use cancellable operations or native ordering; if an old start completes late, compensate only for that stale operation, never pause a newer valid session. All publication and side effects recheck current authorization. Gate auto-advance and native completion too, not just explicit Play buttons. If engine supports automatic native sequence transitions, prevent them during closed gate and verify actual native behavior. No arbitrary sleeps as synchronization.

`just_audio` play Future may represent playback lifetime, not start acknowledgement, and can be delayed or fail. Verify installed version. Never await it inside a serial lock. Observe errors explicitly and use state stream for processing/playing information. Separate finite command acknowledgements from native lifetime operations. Test controlled asynchronous load/play/pause/stop futures, denied focus and timeout. On errors invalidate or compensate safely and do not poison command queue. No false playing state or ghost audio after cancellation.

Examples that MUST pass: focus warning begins while slow song load pending; Stop during beep; Stop during phase transition; next focus starts while previous cue completion arrives; user pauses music just before automatic pause; OS interruption during cue; rapid Start/Stop/Start; old notification action after ownership transfer; new track starts after stale failure; duplicate cue token; playlist removed mid-session; process recovery while native handler is already alive. Explicitly test a late native effect, not only discarded Dart state update.

## 8. Media controls, audio session and platform constraints

All controls from notification, lock screen, headset, Bluetooth, full/mini player and active focus UI use the same arbitration ingress. Publish actual owner, media item, playback state and permitted actions through existing AudioHandler. Hide/disable actions when supported, but always enforce on handler because cached system controls can still send commands. Validate stale owner/session/queue identity where available; commands without reliable identity must not open a closed gate. No cue media item, album art or second OS media session.

| Command source / condition | Required behavior |
|---|---|
| Standalone, no active session | Preserve Phase 6 behavior |
| Running eligible focus, manual Pause | Pause and set sticky user suppression |
| Running eligible focus, explicit in-app Resume music | Clear suppression only if authorized and safe |
| OS Play after user/system suppression | Reject; require explicit in-app Resume music per PRD |
| Running eligible focus, seek/next/previous | Permit only if owner and current queue are valid; preserve paused intent, no implicit resume |
| Break/warning/session paused/recovery pending | Block Play, seek, next, previous and standalone queue replacement; no deferred autoplay |
| Pause in blocked window | May record manual suppression; never initiate sound |
| OS Stop with focus owner | Stop/suppress music and invalidate pending music work, preserve timer and focus reservation; do not cancel Pomodoro without in-app confirmation |
| Terminal state / stale media action | No resurrection of previous focus or standalone playback; fresh explicit standalone selection required |

The OS Stop behavior is a proposed clarification: retain logical focus queue/position where safe, allow explicit eligible resume; if existing approved UI differs, report and reconcile. User stop/pause of music is not timer Stop. Do not grant external media controls authority to start or end a timer. When user leaves the active session UI, do not accidentally enable standalone playback. Keep foreground/service notification truthful; no fake playing state, no silent keepalive or unnecessary wake locks. User may see a required OS media notification while music plays.

Configure audio_session centrally after relevant plugins initialize, checking pinned APIs. Both music and cue adapters must obey the same focus/interruption policy. Evaluate and explicitly configure just_audio automatic interruption and audio-session activation options where supported to avoid independent auto-resume or competing focus requests. If central manual activation is used, check actual activation result before playback, and balance ownership/deactivation; cue completion must not deactivate a session still required by valid music, and music pause must not unexpectedly invalidate cue focus. Do not claim a particular plugin option works without testing actual version. Respect denied focus, calls, transient/permanent loss, duck request, noisy/headphone removal, Bluetooth route loss and OS mute. Conservative MVP: pause/suppress, no automatic resume after unsafe interruption or focus regain; require explicit in-app resume music at an eligible focus. A route disconnect must not unexpectedly play the cue through speaker; use visual fallback while unsafe. Do not force speaker, system media volume, alarm stream, DND bypass or extra permissions for phone status/microphone.

Existing legitimate media playback service can continue while OS permits actual playback. During break, cue-only or timer-only windows OS may suspend execution, and restarting background playback may be restricted. Android apps targeting API 35+ cannot request audio focus unless top app or running foreground service; check actual current policy, target SDK and service startup conditions. Do not start a silent media service to bypass this. If warm background cannot safely resume at phase boundary, show truthful state on foreground reconciliation; no delayed historical cue. Foreground operation is primary guarantee. New timer foreground service/reminder design belongs to Phase 8; record limitations for handoff rather than adding exact alarms. Force-stop, process kill and reboot cannot guarantee continuous sound or ticks. iOS architecture compatible but requires actual platform verification, not parity claims.

Official references (verify current docs and installed package version during implementation):
- https://pub.dev/packages/just_audio
- https://pub.dev/documentation/just_audio/latest/just_audio/AudioPlayer-class.html
- https://pub.dev/packages/audio_session
- https://pub.dev/packages/audio_service
- https://developer.android.com/media/optimize/audio-focus
- https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start

## 9. Persistence, recovery and cleanup

Reuse Database_local.md logical schema and actual Drift tables: settings, active_session and session_effects. No new standalone player_state/history table or speculative schema. Use versioned active_session.config_json for immutable session configuration, focus playlist ordered track IDs and shuffle seed/effective order. Use session_effects.playback_snapshot_json for focus playback recovery, not new MP3 storage. Validate version, types, bounds, queue identity, current entry and position; reject mismatched session IDs/revisions or malformed data. Proposed snapshot fields: version, session ID, queue identity/ordered IDs or reference to immutable config, current entry/track ID, positionMs, repeat mode, shuffle order/seed if needed, user suppression, unsafe interruption suppression and timestamp/revision. Avoid duplicate conflicting order data; choose canonical source and document. No URI, file bytes or raw metadata in snapshot if internal track IDs suffice. Resolve authorized current track at playback. Do not persist a process-specific handle, native session or observed playing boolean as permission to autoplay.

Persist playback snapshot at meaningful actions and phase transitions: owner handoff/queue ready, track change, committed seek, manual pause, timer pause, warning/break entry, resume intent, interruption, lifecycle checkpoint where available, terminal cleanup. No writes on every playback position, UI frame or ordinary timer tick; retain existing durable cue markers. Persist exact captured position when available; process death may lose progress since last checkpoint. Do not claim exact audible position recovery if not available; use last valid checkpoint or documented safe start point. Do not add frequent periodic writes unless measured need and documented approval. Serialize/version updates so an old async position capture cannot overwrite newer seek or resurrect terminal state. If snapshot fails to persist, timer correctness must remain intact; stop unsafe audio if authorization is uncertain, report failure and recovery limitations. Preserve explicit pause as safely as possible; on ambiguous recovery keep music suppressed until explicit consent.

Warm resume: reconcile timer deadline using existing clock; use live player snapshot only if current ownership verified. No replay of missed cue events; no stale phase playback. Cold process recovery: load validate durable timer/config/snapshot, keep silent and prompt Resume/End per Phase 4. No cue or music before consent. If still running after accepted Resume, play only when eligible focus >5s, restored focus queue valid, and preserved user/unsafe suppression permits. If recovery occurs during break or warning, stay silent except future eligible cues after consent. Recovery does not replay the current historical second. For paused recovery preserve exact timer remainder and continue only following explicit timer Resume as specified. For invalid snapshot fall back to timer-only or explicit user resolution; never delete playlists or silently substitute unrelated audio. If elapsed completed, show completion without old beep or autonomous music. Cold recovery confirmation cannot bypass OS focus rules or sticky suppression.

Terminal cleanup: on Stop confirmation or natural completion close gates/invalidate pending audio immediately when terminal transition is committed (urgent safety silence may precede persistence acknowledgement, but never report false success). Stop cue and music, release session ownership/focus/service as appropriate, clear focus playback snapshot safely and allow fresh standalone action only after cleanup confirms silence. Stop dialog cancellation leaves session intact; if completed while dialog open dismiss and show completion. Preserve unrelated DND/reminder cleanup fields and FK ownership; do not delete session_effects blindly. Retain terminal snapshot until applicable cleanup/acknowledgement per Database_local.md. Never overwrite unresolved cleanup intent. If audio stop fails, fail silent where possible and report blocker; do not claim successful cleanup based on a timeout. On next startup reconcile stale native service/ownership before accepting audio commands. No standalone automatic restoration. Timer terminal state remains authoritative even if cleanup fails.

## 10. UI, settings and accessibility

Reuse the actual approved prototype and Phase 3 semantic design tokens for all five themes. Setup shows optional focus playlist (None, valid, empty/unavailable), optional focus shuffle if supported by approved UI, total session duration and Start. Choosing playlist or changing settings must never start music. Do not add permission prompt at launch/Start. Show actionable library/permission fallback without blocking timer. Preserve configuration snapshot; future playlist changes apply next session.

Active Focus (landscape with adaptive portrait fallback): countdown, focus/break label, cycle X/N, next phase, visual warning 5..1, progress, timer pause/resume, Stop confirmation, compact track title/status and eligible Pause music / Resume music action. Use distinct labels for timer Pause and music Pause. Music status should distinguish playing, loading, automatically paused for break/warning, manually paused, blocked by OS, no playlist, unavailable/error, and recovery pending. Do not imply that sound is audible if only a play request was dispatched. No full music player, playlist browsing, bottom navigation or unnecessary visualizer in active session. Do not distract with repeated error toast per tick; use stable status/action. On completion return to setup as existing behavior; no automatic standalone music.

Music mini/full player and system controls show correct owner. During session, block standalone initiation; existing portrait navigation must not bypass route/session guard. Keep current UI state/route intact when theme changes. No duplicate listeners, engines or state ownership from navigation. Support 48dp touch targets, semantic labels, accessible status and disabled explanations, text scaling ~200%, safe areas, reduced motion, five themes. Announce meaningful phase changes once rather than each timer tick; visual warning must work without sound. Optional haptic cue remains off by default; implement only if approved current scope and existing adapter support it, respect user/OS and no replay; otherwise mark deferred without fake controls.

Sound settings use approved fields: music_gain (default .8), cue_gain (default 1), cue_enabled (default true), focus_shuffle (default false). Music and cue gain independent finite 0..1 with validation/clamp; no global system volume change. Use settings repository, serialized/debounced commit and graceful rollback/retry. Temporary silence is runtime state, not preference update. Per Database_local.md, cue options captured at session Start; if existing approved behavior allows live change during active session, document exact policy and test it. At minimum an explicit mute/safety action must immediately suppress pending sound, never replay old cues when reenabled. Do not introduce ambiguous independent persisted and runtime settings. No sample cue playback that can overlap music or bypass active-session phase gate; if approved preview exists, route through coordinator, disable during session and obey OS focus. Do not implement DND/awake controls as functional in this phase if not already approved/implemented.

## 11. Performance, security and diagnostics

Preserve 60 FPS target on documented physical 60Hz reference device. UI/raster p95 <=16.7ms each, <1% over-budget frames in defined interactions, boundary error <=1s, cue onset <=250ms under normal foreground conditions, no missing/duplicate cues or overlap on uninterrupted enabled test. These are proposed existing testing gates, not guaranteed hardware behavior. No extra UI timer or rebuild of whole screen for each audio position/tick; use selectors and throttled position updates. Reuse preloaded cue and existing music player, bound memory and source preparation, no expensive artwork decode during warning, no sync DB/file work on UI isolate, no per-frame persistence. Measure scheduler/DB marker/pause confirmation/cue dispatch/output separately with monotonic correlation. Avoid over-optimizing before measurements; do not insert arbitrary delays to hide races. Run representative 60min session and repeated 10 start/stop cycles; record memory, battery baseline, frame times and audio traces. Report device, OS, refresh, build mode/hash, toolchain, output route, fixture, thermal state and runs. No performance claims from debug/emulator only.

Security follows Security.md: least privilege, no new broad storage/accessibility/notification listener/microphone/phone permissions, no forced volume or OS DND override, no network, no silent service. Review merged manifest and dependencies; reuse existing valid media service declarations. No personal MP3 in repository; use generated original/licensed test audio fixtures. Validate metadata and source IDs; no original file writes/deletes. Redact raw filenames, URIs, source keys, personal metadata, signing keys, stack traces from user-visible errors. Diagnostics may include phase ordinal, token, operation generation, elapsed intervals, reason and state transition, without identifying media. Keep diagnostics bounded/offline and avoid log spam. Do not collect audio recording from users; manual engineering test recordings only with consent, local fixtures and controlled environment. Verify assets and licenses; no hidden analytics.

## 12. Testing and acceptance matrix

Use fake clock/scheduler, recording music/cue ports, controlled asynchronous futures, fake OS focus events, in-memory/temp Drift and existing widget/integration fixtures. Tests deterministic, no real 25min waits or arbitrary delays. Debug/test short durations only through DI; production validation unchanged. Verify actual native behavior separately. Preserve and rerun previous-phase tests. Target >=90% timer/audio arbitration domain coverage per Testing.md; report actual coverage, not substitute for correctness.

| Test | Scenario and required result |
|---|---|
| T03 / T18 | Concurrent Start + standalone play, same/different playlist: one session, one owner, no old audio, no auto-restoration |
| T04 / T05 | Automatic transitions and exact timer pause/resume; audio load does not alter deadlines |
| T06 | Stop confirmation cancel leaves effects intact; confirm cancels cues/music; completion while dialog closes exactly once |
| T07 | Focus 6→5..1→0, confirm silence before each cue; five short cues on normal enabled run, zero overlap, no zero cue |
| T08 | Break 5..1→focus; all eligible cues, resume saved focus entry/position only after cue stopped and gate open |
| T09 | Pause at 3s, duplicate token/tick, resume same second: no duplicate sound; later eligible cues only |
| T10 | Scheduler 6→2 and multiple elapsed phases: emit only current eligible event, no catch-up historical cues |
| T11 | Slow play/pause/load/seek, warning entry, Stop, stale native completion after new session: no ghost audio or damage to new operation |
| T12 | System wall clock jumps while monotonic timer active: phase and cues unaffected; ambiguous cold recovery disclosed |
| T13 / T30 | Warm background, screen lock, cold restart, final break elapsed: correct reconciliation; no auto-sound before consent, no replay |
| T17 | Missing/corrupt/revoked media, all invalid repeat-all: bounded skip and timer-only fallback |
| T18 | Focus snapshot stable after playlist edits/deletion/rescan; shuffle stable; standalone still works after explicit new action |
| T19 | Incoming call/focus loss/denied/duck/headset unplug during music or beep: suppress both as appropriate, no unsafe auto-resume |
| T20 / T21 | All themes, rotation, adaptive layout, accessibility, route recreation: state and ownership preserved |
| T24 | Airplane mode, no playlist, no media permission: timer and eligible bundled cue available subject to OS focus |
| T25 | Lock-screen/headset/notification commands during break/warning/paused/recovery; manual pause survives transitions; no queued autoplay |
| T28 | Failed session commit/cue marker/snapshot persistence and invalid recovery: no false success, unsafe effects suppressed, no data loss |
| T29 | Cue disabled/gain zero/OS audio blocked: visual warning; music still pauses; no forced sound |
| New A01 | Silence barrier timeout: verified fallback or suppress cue, no overlap; timer unaffected; explicit degraded result |
| New A02 | Cue asset missing/preload failure/decoder timeout: visual fallback, no retry storm, no phase delay |
| New A03 | Previous cue still running at next focus: cancel/confirm cue silence before music, stale cue callback cannot restart |
| New A04 | Manual pause immediately before warning or system interruption; explicit Resume music only during valid focus; timer Resume not override |
| New A05 | Focus gain change during transient mute: persisted gain correct, no premature unmute; cue gain independent |
| New A06 | External OS Stop during focus: music suppressed, timer not cancelled, owner gate retained |
| New A07 | Duplicate initialization/activity recreation/service reconnect and rapid session turnover: one music engine, one cue player, one media session |
| New A08 | Cold recovery from checkpoint with changed playlist or revoked URI, malformed snapshot and pending cleanup: safe timer-only fallback |

Automated unit: policy truth table including combinations of phase, warning, owner, intent, focus availability and cue eligibility; dedup identity; priority and concurrency interleavings; cue validity after delayed awaits; finite timeouts; no double auto-advance. Repository: config/snapshot version and FK integrity, transaction failures, terminal cleanup, race between delayed snapshot and new session, settings persistence. Widget: setup selection, status, separate Pause controls, warning without sound, disabled controls, all themes and 200% text scaling. Integration: actual start-to-completion with test fixture, playlist and cue assets, native permissions and media controls; test process restart on real device. Physical: confirm real MP3 + cue audibility, silence barrier and output recording in focus and break, no overlap, call/headset/route behavior, lock screen and background limitations, repeated sessions, profile mode. Include API baseline/current target and relevant API 33/34/35+ behavior where devices available; do not mark untested matrix as passed. Existing T22/T23/T26 DND/awake remain Phase 8; T27 iOS if unavailable explicitly unverified.

Local verification using existing Docker commands, adapt paths/service names to actual repository:

```sh
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --coverage
flutter build apk --debug
# Only with actual connected device or verified emulator:
flutter test integration_test -d DEVICE_ID
```

Run required Drift generation only when changes require it; obey existing generation policy. Record actual commands, exits, counts, failed/skipped reasons, build and physical-device evidence. Do not introduce GitHub Actions or CI pipelines. No fake pass, coverage, audible timing or FPS. Use debug builds for functional checks and profile builds for performance. If device unavailable, mark physical acceptance blocked and do not claim phase complete.

## 13. Implementation batches and definition of done

Batch 1: review actual prerequisite reports/code, verify cue/native APIs, inspect schema and dependencies, plan scope. Batch 2: pure arbitration policy, owner transitions, user intent, command filtering and deterministic tests; replace temporary exclusion guard only when new gate is verified. Batch 3: integrate focus playlist/config snapshot, existing engine handoff and safe pause/resume/stop; test queue and concurrency. Batch 4: bundle/license/preload cue, implement silence barrier, stale-token and OS focus policy; real audio tests early. Batch 5: recovery/checkpoints, terminal cleanup, settings, media handler and UI; verify permission and state preservation. Batch 6: local regression, physical audio/overlap/latency, profile/security/accessibility review and documentation. Run relevant checks after each batch; do not rewrite unrelated files.

Mandatory definition of done (check only with evidence):

- [ ] One timer owner, one music engine, one cue player and one system media session; ownership handoff verified.
- [ ] Existing standalone player works independently with explicit user action; no auto-restore after focus session.
- [ ] Selected playlist snapshots immutable; default focus repeat-all, configured shuffle; missing tracks bounded.
- [ ] Timer accuracy unchanged by audio failure, slow loads and media permission denial.
- [ ] Focus music pauses before warning, remains paused throughout break, resumes permitted position after cue silence.
- [ ] Five eligible 5..1 cues on uninterrupted foreground physical test; no 0 cue, duplicate, historical or overlapping music/cue.
- [ ] Cue-disabled and zero-gain behavior preserves visual warning and phase music gate.
- [ ] Manual pause and OS interruption suppression survive phase/timer changes; no unsafe resume.
- [ ] All media command entry points enforce ownership/phase gate; stale actions cannot resurrect playback.
- [ ] Stop, completion and process recovery verified; no autonomous cold playback; durable snapshot and cleanup consistent.
- [ ] Gain settings and focus preference persistence validated; no per-position DB writes or destructive migrations.
- [ ] All five themes, adaptive layout, screen reader semantics and reduced motion validated.
- [ ] Local automated tests, format, static analysis and debug build pass; actual performance and device evidence recorded.
- [ ] No unapproved permissions, service misuse, remote telemetry, original media modification or new CI/CD.
- [ ] Integration contract and implementation report reviewed, outstanding blockers explicit.

Do not declare Phase 7 complete when mandatory gates fail or remain unverified. Foreground-only fallback and visual-only degraded cases are truthful operational fallbacks, not blanket substitutes for normal physical beep/audio acceptance. Background continuous execution remains best effort; do not claim or implement Phase 8 guarantees.

## 14. Deliverables and handoff

Create docs/AUDIO_INTEGRATION.md: architecture and ownership, source of truth, policy truth table, session start/handoff, queue snapshot, cue asset and license, silence barrier and token protocol, command/operation concurrency, manual pause/system interruptions, media controls, settings, persistence and recovery, cleanup, failure modes, native service limitations, test evidence and public Phase 8 integration points. Include concise sequence diagrams only where useful. Describe how future DND/capability changes feed into OS safety gate without bypassing it, and how lifecycle reminders can use timer deadlines without a second timer. No speculative implementation of DND/wake locks.

Create docs/PHASE_07_IMPLEMENTATION_REPORT.md: executive summary, prerequisites and actual results, scope and assumptions, files changed, versions/licenses, architecture decisions/deviations, cue metadata, schema/persistence changes, acceptance test traceability, actual local commands/results, device/OS matrix, audio recordings or instrumentation summary, latency/overlap/frame measurements, security/accessibility review, known limitations, blockers, technical debt, definition of done and Phase 8 recommendations. Distinguish implemented, tested, failed, blocked and deferred. Update existing active docs only to reflect approved verified changes; preserve historical reports. Record small ADR only when meaningful. Follow CLAUDE.md response template and AGENTS.md review roles.

Final instruction: deliver Phase 7 only. Prioritize correctness, silence before cue, user intent, OS safety, reliable lifecycle and simple architecture over feature count. Never fabricate results or claim universal 60 FPS/background audio guarantees. Stop before Phase 8 — Native Focus Mode until developer reviews the actual integration results. Do not stage, commit or push automatically.
