# FocusFlow — Phase 6 Implementation Report (Standalone Music Player)

Date: 2026-12-06 · Status: **for review. Implementation is complete, but the phase is NOT fully done.** Physical-device verification is **BLOCKED** because no phone is connected. That covers background playback, the notification and lock-screen controls, media buttons, audio focus with calls and other apps, headset unplug, real decoding, TalkBack and profiling. Do not start Phase 7 until this report has been reviewed.

Roles (AGENTS.md) were performed one after another by the primary agent: product-architect, flutter-implementer, android-platform, database-specialist, ui-accessibility-reviewer, security-reviewer, qa-performance-tester. No subagents were used.

Feature design and rules: `docs/MUSIC_PLAYER.md`.

## 1. Summary
FocusFlow now plays local music as a standalone player on Android:
- **One coordinator** (`MusicPlayerController`) owns **one engine**: one just_audio `AudioPlayer`. audio_service only mirrors it to the system media session. `MainActivity` extends `AudioServiceActivity`, so UI and service share one Flutter engine and one isolate.
- **Safe sources:** every load re-resolves the track through the Phase 5 `SourceResolver` and plays only `content://` URIs, read-only, with no proxy, cache or copy.
- **Deterministic queue:** play/pause/stop/next/previous (3 s restart rule)/seek, seeded stable shuffle, repeat off/all/one, stale-tap protection by queue revision.
- **Race prevention:**
  - generation tokens and per-load event tokens;
  - a serialised native chain with urgent pause, stop and volume;
  - a ghost-playback guard and bounded timeouts;
  - a forced-silence fallback when stop is not confirmed.
- **Errors:** bounded skip (once per traversal, at most 25 consecutive); corrupt marking only when the decoder rejects a readable file; permission-off halts.
- **Audio focus and safety:** interruptions and headphone unplug pause, and nothing auto-resumes. Volume and route are never forced.
- **Gain:** persisted in the existing `settings.music_gain`, with a live preview, a commit on release and a revert when saving fails.
- **UI:** full player, queue sheet, mini-player above the floating nav bar, Settings "Sound" slider, and Play entry points in the library and playlists.
- **Pomodoro is preserved:** a minimal temporary guard stops standalone music, clears its queue and rejects play while a session is starting, active or recovering, and never restores it. Phase 7 owns the full arbitration.

Local gates passed in Docker: format, analyze, **632 tests** (Phase 5 baseline: 548), a debug APK, and the aapt2 manifest audit.

## 2. Prerequisites (evidence-based)
| Item | Status | Evidence |
|---|---|---|
| Docker dev environment | PASSED | every command in §7 ran with `docker compose run --rm -T dev …` (Flutter 3.50.1 / Dart 3.14.0) |
| Phase 2–5 code and reports | PASSED (reviewed) | the full Phase 2–5 suite still passes. Three Phase 5 semantics expectations were changed on purpose (§8.3). |
| `docs/MUSIC_LIBRARY.md` resolve contract | PASSED (reused) | `SourceResolver.resolve` is called before every load |
| `docs/POMODORO_ENGINE.md` session states | PASSED (reused) | the guard reads `SessionState` only; the engine is unchanged |
| Schema v1 (`settings.music_gain`, `tracks.availability`) | PASSED | no schema change, no migration (`Database_local.md` Phase 6) |
| Phase 1 experiment 7 (MediaStore + MP3 playback PoC) | NOT TESTED (reference only) | `docs/TECHNICAL_FEASIBILITY.md` §5.1 |
| Phase 1 experiment 8 (interruptions) | PARTIAL (reference only) | §5.2: the focus/noisy policy was reused, but no device measurement exists |
| Physical Android device | **BLOCKED** | `adb devices -l` (container) → empty list; `flutter devices` → no device; `adb` is not on the host PATH |
| Git | PRESENT | baseline `f3a3346`. Changes are left uncommitted for review (nothing staged, committed or pushed). |

## 3. Scope
Done:
- single engine and centralised ownership (`none`/`standalone`; `pomodoro` reserved)
- just_audio + audio_service + audio_session integration with a lazy service start
- safe MediaStore/SAF URI resolution before each load
- deterministic queue, shuffle, repeat, previous, seek
- persisted music gain (existing column)
- full player, queue sheet, mini-player, Settings slider, library/playlist entry points
- background playback and system media controls (declared; device-unverified)
- audio focus, interruption and headphone safety
- bounded skip/recovery and race prevention
- temporary Pomodoro exclusion
- accessibility, deterministic tests and documentation

Not done (excluded by the phase prompt, or deferred):
- Pomodoro playlist playback, cues, focus/break transitions, the arbitration reducer (Phase 7)
- DND (Phase 8)
- CI/CD, backend, streaming, auth, sync, analytics, monetisation
- gapless playback, a persisted queue, artwork, iOS background audio

## 4. Implementation plan as executed
1. **Batch 1 — audit.** Read the mandatory docs, the Phase 1–5 reports, the schema, the native config and the prototype player states. Checked the current package versions and licences; decided on the ports and the ownership model.
2. **Batch 2 — pure domain.** `PlaybackQueue`/`PlaybackRules` and `PlayerState`/ports, with 17 domain tests. Gate: analyze clean.
   - Fix: `RepeatMode` clashed with a Flutter type and was renamed `PlaybackRepeat`.
3. **Batch 3 — coordinator.** `MusicPlayerController` with fakes and 55 tests. First runs had expectation errors in the tests, not in the product, all fixed:
   - pause-before-load ordering;
   - retry re-resolves the last attempted entry;
   - a disposed-container read in a failing-settings wrapper.
   - In addition, a `fireImmediately` settings listener in `build()` was removed: it touched state before initialisation.
4. **Batch 4 — adapters and native.** `JustAudioEngine`, `AudioSessionFocus`, `AudioServiceBridge`, the manifest service/receiver/permissions, `MainActivity` → `AudioServiceActivity`, and `MediaLibraryChannel` attach/detach so that a service-only engine survives the Activity. Gate: debug APK built plus aapt2.
5. **Batch 5 — UI.** Player, queue sheet, mini-player, slider, entry points and 12 widget tests. Fixes:
   - the mini toggle is found by tooltip;
   - at 200 % text, playback in tests starts through the controller.
6. **Batch 6 — regression, build and docs.** Full regression, coverage, APK + aapt2, benchmark (3 runs), security review (a log-redaction test was added), docs.

## 5. Files
New (production):
- `lib/features/music/domain/`: `playback_queue.dart`, `playback_state.dart`
- `lib/features/music/application/music_player_controller.dart`
- `lib/features/music/infrastructure/`: `just_audio_engine.dart`, `audio_session_focus.dart`, `audio_service_bridge.dart`
- `lib/features/music/presentation/`: `player_screen.dart`, `queue_sheet.dart`, `widgets/connected_mini_player.dart`
- `lib/app/playback_exclusion.dart`, `lib/shared/widgets/app_percent_slider.dart`

New (tests):
- `test/helpers/fake_player.dart`
- `test/features/music/domain/playback_queue_test.dart`
- `test/features/music/application/music_player_controller_test.dart`
- `test/features/music/presentation/player_screens_test.dart`

Modified:
- `pubspec.yaml` / `pubspec.lock`: three exact pins (§6).
- `lib/app/providers.dart`: engine, focus, system-media and `Random` providers.
- `lib/app/app.dart`: activates the exclusion guard after session restore.
- `app_router.dart`: `/player`. `app_shell.dart`: mini-player above the nav bar.
- `music_widgets.dart`: `MiniPlayerBar` gained status, Next and progress.
- `music_library_screen.dart`: row tap plays, with a now-playing status and a blocked SnackBar.
- `playlist_detail_screen.dart`: Play button (with a disabled reason) and playable member rows.
- `settings_screen.dart`: "Sound" section with Music volume.
- `app_settings.dart`: rejects non-finite gain.
- `track_repository.dart` / `drift_track_repository.dart`: `orderedIds` (an ID-only read).
- `AndroidManifest.xml`: permissions, the non-exported service and receiver.
- `MainActivity.kt`: `AudioServiceActivity`; the clock handler uses the application context.
- `MediaLibraryChannel.kt`: engine-scoped channel with Activity attach/detach.
- `test/features/music/presentation/music_screens_test.dart`: Play semantics.

Docs:
- new `docs/MUSIC_PLAYER.md` and this report;
- Phase 6 sections in `Architecture.md`, `Database_local.md`, `Testing.md`, `Security.md`, `Design_System.md`;
- implementation clarifications in `PRD.md`; dependency note in `README.md`; `TRACKER.md`.

## 6. Dependencies
| Package | Version (exact pin) | Licence | Why | Notes |
|---|---|---|---|---|
| just_audio | 0.10.6 | MIT | the one decoder/player (Media3/ExoPlayer 1.4.1 on Android) | `play()` future semantics handled (§9) |
| audio_service | 0.18.19 | MIT | media session, notification, media buttons, foreground service | handler holds no player; lazy init |
| audio_session | 0.2.4 | MIT | audio focus, interruptions, becoming-noisy | just_audio's own handling disabled |

- All three are by the same maintainer and are the de-facto Flutter audio stack. The alternatives were weighed against it:
  - `audioplayers` has no media-session integration;
  - a custom Media3 Kotlin service would mean much more native code to maintain.
- Transitive additions: `flutter_cache_manager`, `http`, `rxdart`, `sqflite*`, `synchronized`, `js`, plus the plugins' platform-interface and web packages. These come from audio_service and just_audio. The app does not use the cache manager or HTTP, and no network source exists.
- The licence checks used pub.dev metadata.

## 7. Verification (commands and actual results)
All commands ran in `docker compose run --rm -T dev …`.

| Command | Exit | Result |
|---|---|---|
| `dart format --output=none --set-exit-if-changed lib test integration_test` | 0 | 140 files, 0 changed |
| `flutter analyze` | 0 | No issues found |
| `flutter test --coverage` | 0 | **632 passed**, 0 failed (Phase 5: 548; +84 Phase 6) |
| Phase 6 files only (`-r expanded`) | 0 | 84 passed (17 domain + 55 controller + 12 widget) |
| coverage (lcov, excluding `*.g.dart`) | — | total **88.5 %** (5842/6601). See the notes below the table. |
| `flutter build apk --debug` | 0 | `app-debug.apk`, 202 912 170 bytes. Built after the last production change; only a test was added afterwards. |
| `aapt2 dump permissions` / `xmltree` | 0 | See the notes below the table. |
| `BENCH queue10k_build_shuffle_ms` (3 runs) | 0 | 11 / 11 / 12 ms. Container figure, not a device measurement. |
| `adb devices -l` | 0 | empty list → device steps **BLOCKED** |

Coverage details:
- Phase 5 total was 91.3 %.
- Per file: `music_player_controller` 88.3 %, `playback_queue` 91.6 %, `playback_state` 83.0 %, `player_screen` 80.0 %, `queue_sheet` 93.4 %; `playback_exclusion`, `connected_mini_player` and `app_percent_slider` 100 %.
- The three plugin adapters are 0 % (§8.2), which is the main reason for the drop.

aapt2 details:
- Permissions:
  - `READ_MEDIA_AUDIO` and `READ_EXTERNAL_STORAGE` (maxSdk 32);
  - `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`;
  - `ACCESS_NETWORK_STATE` (from Media3);
  - `INTERNET` (debug-only Flutter tooling).
- Components: `AudioService` is `exported=false` with `foregroundServiceType=0x2` (mediaPlayback); `MediaButtonReceiver` is `exported=false`.

Earlier failing runs during development are described in §4. No test was weakened or skipped to pass.

## 8. Tests
### 8.1 Acceptance coverage (Testing.md IDs)
| ID | Level reached | Where |
|---|---|---|
| T18 (shuffle/repeat/seek/previous, standalone→focus not restored) | unit + widget **PASSED** | `playback_queue_test`, controller `controls`, `natural end / repeat`, `shuffle`, `temporary session exclusion` (release never restores), widget exclusion test through the real `SessionCoordinator` |
| T17 (removed/corrupt file, permission revoked) | unit **PASSED** with fake engine/resolver; device **BLOCKED** | controller `T17 unavailable media` (7 tests, including bounded all-invalid with repeat-all and the repeat-one trap) |
| T19 (calls, external focus, unplug) | unit **PASSED** with fake focus events only; device **BLOCKED** | controller `T19 interruptions` |
| T03 / T11 style (idempotent start, late play future) for standalone playback | unit **PASSED** | controller `startup / ownership`, `command races` |
| T20 (themes, 200 % text) | widget **PASSED**; TalkBack **BLOCKED** | `player_screens_test` (five themes, tap-target and labelled-target guidelines) |
| T21 (landscape) | widget **PASSED**; device rotation **BLOCKED** | `player_screens_test` landscape |
| T07 / T08 / T11 / T25 Pomodoro audio | **NOT IN SCOPE** (Phase 7) | — |

Other covered behaviour:
- system media command routing; task removed while paused vs playing;
- the published `MediaItem` uses the app ID and never the locator;
- gain commit/preview/rapid commits/failed save; stuck stop with a muted fallback;
- library-tap snapshot order; a later catalogue change does not rebuild the queue;
- log redaction (no titles, keys or URIs).

### 8.2 What the tests do not prove
- The three adapters (`just_audio_engine.dart`, `audio_session_focus.dart`, `audio_service_bridge.dart`) are thin plugin wrappers. They are not unit-tested: they would only exercise mocked plugin channels. Their correctness, including the `PlayerException.code` → failure-kind mapping, needs the device checklist.
- Real notification behaviour, foreground-service start rules on API 34+, and media-button cold-start prevention are unproven.

### 8.3 Changed existing tests
`music_screens_test.dart`: three semantics expectations now include "Play …", because Phase 5 rows deliberately had no play action and Phase 6 adds one. This is an intended behaviour change, not a weakened test.

## 9. Decisions and deviations
1. **Dart-controlled advancement** instead of `ConcatenatingAudioSource`: one resolve and one guard decision per track. The trade-off is that playback is not gapless.
2. **`play()` is never awaited**, and the adapter pauses before each load (just_audio semantics).
3. **The queue is a runtime snapshot of IDs**, not persisted, so there is no schema change. Library edits do not mutate a running queue.
4. **No auto-resume** after an interruption ends (the conservative PRD default).
5. **Task removed:** audible playback continues in the media service; a paused or idle player stops. **Notification dismissed** → stop.
6. **Lazy audio_service init** on the first accepted play. If it fails, playback still works in the foreground only.
7. **Only the current item is published** to the system session, not the whole queue (cost with 10k entries).
8. **Prototype vs spec:** prototype v0.2 restores the standalone track after a session. T18 and the PRD say it is not auto-restored, so Phase 6 follows the spec.
   - The PRD also says the session "snapshots queue position". Phase 6 clears the queue instead, because the snapshot belongs to Phase 7 arbitration. This is recorded as an implementation clarification in `PRD.md`, for decision in Phase 7.
9. **`MediaLibraryChannel` became engine-scoped** with Activity attach/detach. A service-only engine (UI closed, notification playing) can still resolve sources; permission requests and pickers report "unavailable" without an Activity.

## 10. Security and privacy review
See `Security.md` → Implementation status (Phase 6).
- Normal permissions only; components not exported; no `POST_NOTIFICATIONS` request.
- Read-only `content://` sources.
- The lock screen shows title/artist/duration only.
- App logs are redacted (tested).
- Open items:
  - plugin logcat output is not audited on a device;
  - `ACCESS_NETWORK_STATE` from Media3 is kept until a device test confirms that removing it is safe.

## 11. Accessibility
- Every control is labelled and has a 48 dp target. State is in the labels ("Pause", "Shuffle on", "Repeat all").
- The issue banner is a live region. Mini-player progress is excluded from semantics. Slider semantics read "<label> N%".
- Five themes at 200 % text with Android tap-target and labelled-target guidelines; landscape layout.
- TalkBack on a device: **BLOCKED**.

## 12. Device verification matrix
| Check (`docs/MUSIC_PLAYER.md` §13) | Status |
|---|---|
| Playback from library/playlist, controls, sync | BLOCKED (no phone) |
| Background / lock screen / notification controls | BLOCKED |
| Foreground service stops on pause; dismiss stops | BLOCKED |
| Recents swipe while playing / paused | BLOCKED |
| Media buttons, no cold-start resume | BLOCKED |
| Calls, other-app focus, duck | BLOCKED |
| Headset unplug / Bluetooth disconnect | BLOCKED |
| Deleted / corrupt file, permission revoked mid-queue | BLOCKED |
| Session start stops music within ~1 s, no restore | BLOCKED (unit/widget level PASSED) |
| Volume persistence, system volume untouched | BLOCKED (unit level PASSED) |
| TalkBack, 200 % font, rotation | BLOCKED (widget level PASSED) |
| Profile timings, memory, battery | BLOCKED — no performance claim is made |
| Plugin logcat privacy | BLOCKED |

## 13. Debt and risks
- **Device risk (highest):**
  - the API 34+ foreground-service start from the background;
  - OEM battery killers;
  - the media-button behaviour of audio_service 0.18 with Media3 1.4.1.
  - All of these are unverified.
- **Adapters are untested** (0 % coverage); errors in the failure mapping would show up only on a device.
- `PlaybackIssueKind.engineFailed` is declared but unused (transient failures skip). Remove it, or use it in Phase 7.
- Not gapless; no persisted queue; no artwork; the system queue is not published.
- `ACCESS_NETWORK_STATE` is still merged (decision pending a device test).
- Still to be written: a device-only `integration_test` for playback.
- The debug APK is about 203 MB (debug build; release size not measured).

## 14. Definition of done
- [x] Format, analyze, full test suite and debug APK succeed (Docker)
- [x] Changed-file diff reviewed; nothing committed or pushed
- [x] Docs updated where the verified decisions required it; no schema change
- [x] Pomodoro behaviour preserved (full Phase 4 suite passes; exclusion guard tested)
- [ ] Device, performance and TalkBack verification — **BLOCKED** (no phone)

## 15. Next step
Review this report and `docs/MUSIC_PLAYER.md`. When a phone is available, run the §13 checklist (start with items 2–5: background, notification, recents, media buttons). Phase 7 (audio integration) starts only after this review.
