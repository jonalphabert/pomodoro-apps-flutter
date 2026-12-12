# Testing & Quality Gates — FocusFlow

Status: test specification, not executed. Maintain traceability to PRD acceptance IDs. Use fake monotonic/wall clock and scheduler, fake audio/DND/media ports, in-memory Drift where appropriate, `flutter_test`, `integration_test`, real Android devices, optional mocktail/fake_async after compatibility checks. Avoid waiting real 25 minutes for unit tests. Integration tests may use a debug-only accelerated clock or short fixture config via dependency injection; release cannot expose invalid durations or test hooks.

## 1. Test layers
- Unit: pure domain state machine, elapsed math, validation, queue/shuffle, theme fallback, audio reducer, permission capabilities. Deterministic clock and controlled async futures; no sleeps.
- Repository: real SQLite/Drift temp DB; foreign keys, migration, transaction, concurrent start, scan and playlist reorder, restart persistence.
- Widget: setup, validation, navigation, timer states, all theme variants, empty/denied/loading/error, semantics, text scaling and responsive layout. Golden tests for key screens using pinned fonts/environment; manual visual check too.
- Integration: real app start→complete, native bridge permission and file access, player/audio priority, orientation/awake/DND, cold resume, background and hardware audio interruption. Use fixtures generated/licensed by team, not user music.
- Performance: physical device profile/release, DevTools/frame timing traces. Emulator for functional coverage only.

## 2. Acceptance matrix
| Test | PRD | Scenario | Expected |
|---|---|---|---|
| T01 | AC01 | Classic 25/5 ×4 | Total 120min, focus 100min, final break included |
| T02 | AC01 | Deep 50/10 ×2; custom boundaries | 120min, reject out-of-range/fraction/empty values |
| T03 | AC02 | Start rapid double tap / concurrent command | Exactly one session and audio owner |
| T04 | AC02 | 2 cycles with fake time | F1 B1 F2 B2 then terminal; no negative display |
| T05 | AC02 | Pause at 12.3s, advance 10m, resume | Exact remainder preserved, no cues while paused |
| T06 | AC02 | Stop/back confirm/cancel, completion while dialog | Correct flow, no duplicate completion or leaked effects |
| T07 | AC03 | Focus from 6s to 0 with music | Pause confirmed before 5s cue; exactly one cue 5..1, no overlap, silence in break |
| T08 | AC03 | Break warning → focus | Five cues; music only after boundary, resumes permitted position |
| T09 | AC03 | Pause/resume at 3s; duplicate ticks | No repeated cue token; next eligible cue only |
| T10 | AC03 | Scheduler jump 6→2; jump multiple phases | No historical cue; correct phase/deadline, bounded transitions |
| T11 | AC03 | Late play future after stop or warning | Revision guard cancels/compensates; no music leak |
| T12 | AC07 | Wall clock change ±1h while alive | Monotonic timer unaffected; cold ambiguity disclosed |
| T13 | AC07 | Background/screen lock/process kill/reopen | Reconcile phase; cold recovery asks resume/end, no missed cue replay |
| T14 | AC04 | Media grant/deny/revoke on API 32/33+ | Correct request, fallback and no timer block |
| T15 | AC04 | Scan 0/1/1000/10000 tracks, repeat/partial scan | No duplicate IDs; partial scan preserves records; responsive UI |
| T16 | AC04 | Playlist create/rename/reorder/remove/delete | Order and constraints persist; original files unchanged |
| T17 | AC04 | File removed, corrupt MP3, permission revoked | Skip boundedly, mark unavailable, recover gracefully |
| T18 | AC04 | Shuffle/repeat/seek/previous, standalone→focus | Stable queue, correct owner, standalone not auto-restored |
| T19 | AC07 | Calls, external audio focus, headset unplug | Pause, no unsafe resume, respect system controls |
| T20 | AC05 | All themes all screens, 200% scale, screen reader | Contrast, no clipped actions, phase announced once |
| T21 | AC05 | Rotate start/stop, tablet >=600dp, orientation refused | Adaptive fallback; restore preferred orientation |
| T22 | AC06 | DND off/granted/denied/revoked, user DND preexisting | Only owned rule altered, critical policy respected, timer continues |
| T23 | AC06 | Stop/completion/crash between DND activation and record | Cleanup marker/reconcile, no global off; warning if unresolved |
| T24 | AC07 | Airplane mode, no playlist, no permission | Full foreground timer works |
| T25 | AC07 | Media commands in break or warning; user pause in focus | No playback until eligible and user intent permits |
| T26 | AC05 | Awake toggle, background, stop, error | Wake lock released when not visible/active |
| T27 | AC04 | iOS import bookmark revoked / sandbox fallback | Clear recovery, no global scan claim |
| T28 | AC07 | DB migration, failed commit, invalid snapshot | No silent data loss, transaction rollback and safe recovery |
| T29 | AC03 | Cue disabled or OS suppresses audio | Visual warning remains; no forced sound, music still pauses in warning |
| T30 | AC07 | Final break finishes while app suspended | Recovery completion, no old cue or autonomous playback |

## 3. Device matrix
Android baseline API 26 (if supported), API 32 legacy storage, 33 runtime audio permission, 34 foreground restrictions, 35 DND behavior, API 36+ adaptive orientation; include current target device/API and latest supported OS at implementation. Physical low/mid-range 60Hz phone, high-refresh phone if available, tablet/foldable emulator >=600dp. At least one physical Android device for headphones, call, DND, media permissions, battery. iOS simulator/physical device on macOS if available; otherwise report iOS unverified and do not advertise parity. Test portrait/landscape and system dark/large font.

## 4. Performance protocol (proposed gates)
Record model, OS, refresh, RAM, build hash, Flutter version, mode, thermal state, library fixture and traces. Warm up then repeat 3 runs: 60s active countdown + transitions, scroll 1000 tracks while playing, scan 10000 fixture rows, switch themes, rotate, 10 start/stop cycles. Profile mode on real 60Hz reference: UI and raster p95 <=16.7ms each, <1% frames over budget in defined active interactions (evaluate jank with platform trace as well), no ANR/crash, no unbounded memory growth; use 120Hz 8.3ms budget if targeting 120fps. No per-frame timer rebuild or SQL write. Suggested baseline targets: warm start to interactive <=1s, cold <=3s on chosen reference; search response p95 <=250ms for 10k indexed records after debounce; scan asynchronous with progress, cancel supported; tune measured thresholds if justified. Real 60-min session: foreground timing error <=1s at boundaries, cue starts within 250ms of intended tick under normal load, no missing/duplicate cues on uninterrupted foreground test, measure audio overlap via recording/instrumentation. Battery compare idle screen vs session under same brightness; document delta and leaks, establish baseline before numeric gate. Report dropped frames and worst cases; 60fps target is not universal hardware guarantee.

## 5. Local quality gate commands / release gate
No CI/CD is required during development (see `docs/adr/ADR-0002-no-ci-in-foundation.md`); CI may be reconsidered at release preparation. Run locally through the Docker dev service (verified in Phase 2, see README):
```sh
dart run build_runner build          # only after schema/codegen input changes (flag --delete-conflicting-outputs was removed in build_runner 2.17)
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test --coverage
flutter build apk --debug
# Connected physical device only:
flutter test integration_test -d DEVICE_ID
```
Golden images (`test/goldens/`, tag `golden`) are generated and compared only inside the Docker dev container: `flutter test --update-goldens test/goldens` after an intended visual change, after inspecting `test/goldens/failures/`; never regenerate merely to make a failing test pass. Phase 3 design-system tests (contrast for every used pair in all five themes, registry/fallback, theme controller persistence/rapid selection/failure, theme page semantics, 200% text at 320×568 and landscape, reduced motion, Active layout modes at the seven reference viewports) contribute to T20/T21 and PRD P-07; on-device TalkBack, system-bar and frame-timing checks remain manual. Verify generated Drift code clean against committed generation strategy. Proposed coverage >=90% timer/audio arbitration domain and >=75% project logic excluding generated code; coverage alone is not acceptance. Release blocked by critical/high security findings, failed must-have scenarios, reproducible timer/audio corruption, failed migrations, unverified DND ownership or performance gate on reference device. Report tests actually run, skipped reason, failures, logs/traces and residual risks; never fabricate pass or device results. Manual QA before release includes notifications/DND, real file imports, physical audio, permissions, OS recovery, accessibility, and licenses.

Phase 4 (Pomodoro core, see `docs/PHASE_04_IMPLEMENTATION_REPORT.md` §8): deterministic tests use `FakeSessionClock` (monotonic and wall time moved independently), `FakeScheduler` (fires due callbacks in order, can deliver them late or fire cancelled ones to model stale timers), `RecordingCueSink`, `ControlledRepository` (failure injection and gated writes for interleavings) and real in-memory/temp-file Drift. They cover T01–T06, T09, T10, T12, T13 (cold/warm recovery at unit/widget level), T20/T21 (widget level), T24 (timer-only, no permission), T28, T30, and T07/T08/T29 at **event level only** (no audio in Phase 4; T11 deferred to Phase 7). On-device checks (lock/unlock, background, force-stop/reopen, reboot, rotation on a phone, TalkBack, boundary deviation over a full session, profile-mode frame timings, repeated start/stop memory) need a physical device: `flutter test integration_test/session_flow_test.dart -d DEVICE_ID` is the first automated step.

Phase 5 (Local Music Library, see `docs/PHASE_05_IMPLEMENTATION_REPORT.md` §8):
- **Test doubles:** `FakeMediaLibrary` (`test/helpers/fake_media_library.dart`) is a scriptable media port. It controls permission and request results, volumes, open/read failures, per-batch hooks, read gates for process-death and cancel interleavings, volume lists that change after the first listing, picker results and check results. It is used together with real in-memory Drift and synthetic `msCandidate`/`safCandidate` fixtures (no real media). `platform_media_library_test` mocks the `focusflow/media` channel to test the Dart side of the contract.
- **Coverage:** T15 and T16 fully at repository/application level. T14 logic only. T17 resolve contract only (playback skip is Phase 6). Search, the UI states (five themes at 200 % text, tap-target guidelines) and timer integration (timer-only fallbacks, immutable snapshot) are covered too.
- **Benchmarks:** `music_benchmark_test.dart` and the 10k scan test print `BENCH` lines. They are host measurements, not device evidence.
- **Not tested:** API ≤ 32 / 33+ permission dialogs, real MediaStore discovery, removable storage, SAF grants across restart, `MediaMetadataRetriever`, TalkBack and profile timings. These need a phone; a device-only `integration_test/music_library_test.dart` is still to be written.
- **Widget tests:** the real channel never answers under `flutter_test`, so they must override `mediaLibraryProvider`.

Phase 6 (Standalone Music Player, see `docs/PHASE_06_IMPLEMENTATION_REPORT.md` §8):
- **Test doubles:** `test/helpers/fake_player.dart` provides three fakes. No test touches a plugin or real audio.
  - `FakeMusicEngine` records native calls in order and supports load gates, per-URI failures, stale-token errors, stuck stop and pending `play()` futures.
  - `FakeAudioFocus` controls focus grant and interruption/noisy events.
  - `FakeSystemMedia` captures the published state and sends system commands.
  - Shuffle uses a seeded `Random` (`playbackRandomProvider`); timeouts are injected (`playerTimeoutsProvider`), so there are no real sleeps.
- **Coverage:**
  - T18 queue/shuffle/repeat/previous threshold (2999/3000/3001 ms)/seek, at domain and controller level.
  - T17 playback skip, corrupt marking, permission-off and bounded all-invalid.
  - T19 with fake focus events only.
  - T03/T11-style races for standalone playback: rapid A→B, stop or pause during load, stale error tokens, ghost playback, repeated start/stop.
  - System command routing, gain persistence and failure, the temporary session exclusion (including through the real `SessionCoordinator`) and log redaction.
  - T20/T21 player, queue and mini-player in five themes at 200 % text, plus landscape.
- **Benchmark:** `BENCH queue10k_build_shuffle_ms` is a host/container figure only.
- **Not tested (needs a phone):**
  - background playback, the notification, lock screen and media buttons (including no cold-start resume);
  - calls, other-app focus, headset unplug, Bluetooth;
  - real decoding of corrupt files, the API 34+ foreground-service type, TalkBack, profile timings and battery.
  - The checklist is in `docs/MUSIC_PLAYER.md` §13. A device-only `integration_test` for playback is still to be written.

Phase 7 (Audio Integration, see `docs/PHASE_07_IMPLEMENTATION_REPORT.md` §9 and `docs/AUDIO_INTEGRATION.md`):
- **New acceptance IDs (Phase 7):**

| ID | Scenario | Expected |
|---|---|---|
| A01 | Silence barrier timeout | Verified fallback (mute) or cue suppressed; no overlap; timer unaffected; explicit degraded result |
| A02 | Cue asset missing / preload failure / decoder timeout | Visual fallback, no retry storm, no phase delay |
| A03 | Previous cue still running at next focus | Cue silenced before music; a stale cue callback cannot restart |
| A04 | Manual pause before a warning or interruption | Explicit Resume music only during valid focus; timer Resume does not override |
| A05 | Gain change during transient mute | Persisted gain correct, no premature unmute; cue gain independent |
| A06 | External OS Stop during focus | Music suppressed, timer not cancelled, owner gate retained |
| A07 | Duplicate init / recreation / rapid session turnover | One music engine, one cue player, one media session |
| A08 | Cold recovery with changed playlist, revoked URI, malformed snapshot, pending cleanup | Safe fallback, no autonomous playback |

- **Test doubles:**
  - `FakeCuePlayer` records plays and gains. It can make a play hang (`playGate`) or a silence hang, and can fail preload. Its overlap probe checks that music is inaudible at cue start.
  - `FakeMusicEngine` adds `pauseHangs`, `volumeHangs` and `audible`.
  - `FakeAudioFocus` adds lease tracking and `grantCue`.
  - `SessionHarness(recordCues: false)` routes real `SessionCoordinator` cues into the real `AudioCoordinator` through `CueRelay`, with the real controller and in-memory Drift.
- **Coverage:**
  - `test/app/audio/audio_coordinator_test.dart` covers T03, T07–T11, T13, T17–T19, T24, T25, T28–T30 and A01–A04, A06–A08 at application level, without real audio.
  - A05 is covered in `music_player_controller_test.dart`.
  - `test/core/audio/` covers the policy table, cue verdicts, the seeded order, the snapshot codec and the cue asset format.
  - `test/app/audio/session_music_line_test.dart` covers distinct pause wording, 48 dp targets, the disabled reason label, five themes at 200 % text and the visual warning without sound.
  - Settings cue toggle and volume are covered in `player_screens_test.dart`.
- **Not tested (needs a phone):**
  - real cue onset latency and overlap with real output;
  - background cues and music during breaks;
  - calls, Bluetooth and headset routes;
  - notification and headset buttons during a session;
  - process death and recovery with real media;
  - TalkBack, frame timings, the 60-minute session and 10 start/stop cycles.

Phase 8 (Native Focus Mode, see `docs/PHASE_08_IMPLEMENTATION_REPORT.md` §9 and `docs/NATIVE_FOCUS_MODE.md`):
- **Test doubles** (`test/helpers/fake_focus.dart`):
  - `FakeDndPort` models owned rules keyed by session identity, plus unrelated rules that must stay untouched. It records every call, supports per-method failures and gates (controlled futures), status and access events, and removal that cannot be proven.
  - `FakeKeepAwake` models an attached or missing Activity and failures.
  - Tests use the real `SessionCoordinator` and in-memory Drift. `_FlakyEffects` injects DB failures at each DND write.
- **Coverage:**
  - `test/app/focus/focus_mode_coordinator_test.dart`:
    - T22: default off; durable intent before the rule; id before activation; one activation across focus → break → pause; Stop removes only owned rules; requested vs active; no access, manual-only and unsupported; user snooze, disable and delete never reasserted; foreign rule events ignored.
    - T23: revoked access mid-session with retained obligation and blocked Start until regrant; failed intent write; failed rule-id write with compensation; late activation after Stop; stale cleanup of session A vs new session B; idempotent marker retry; unprovable removal; natural completion.
    - T13/T30: process death after activation; the crash gap before the id is stored; an orphan without a DB record; no DND after recovery Resume.
    - T26: keep-awake.
  - `test/app/focus/focus_mode_widgets_test.dart`: status wording, the explanation sheet before Settings, no forced Settings, disabled guidance on unsupported platforms, the cleanup warning with actions, truthful badges, and five themes at 200 % text with tap targets.
  - The Phase 4–7 suites still pass, including cue dedup, no overlap, manual pause, ownership and recovery.
- **Not tested (needs a device):**
  - real rule creation, activation and state on API 29–34 and 35–36;
  - user snooze and status broadcasts;
  - access revoke and regrant;
  - preexisting user modes;
  - force-stop and reboot;
  - OEM settings screens;
  - the screen timeout with the flag;
  - rotation, multi-window and tablets;
  - battery, frame and memory traces.
- **Not written:** Kotlin unit tests for `DndChannel` identity parsing. There is no JVM test setup yet; see the report's debt list.
