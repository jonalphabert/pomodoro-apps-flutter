# FocusFlow — Phase 7 Implementation Report (Pomodoro & Music Integration)

Date: 2026-12-07. Status: **done for review**. All local gates pass.
**Device verification is BLOCKED**, because no phone or emulator is connected
(`adb devices -l` inside the dev container lists nothing). Nothing below claims
on-device behaviour, latency, audibility or frame timing.

## 1. Executive summary

Phase 7 connects the Phase 4 `SessionCoordinator` (the one timer) and the
Phase 6 `MusicPlayerController` (the one music engine) through a single
app-scoped `AudioCoordinator`, driven by a pure `AudioPolicy` reducer. It adds:

- exclusive `pomodoro` ownership with a gated focus queue;
- an immutable, seeded focus order;
- a preloaded 120 ms cue played at 5..1 s, but only after music silence is
  confirmed (pause acknowledgment, then mute fallback, else the cue is
  suppressed and the session is marked degraded);
- user and system holds that persist across phases;
- phase-aware OS media controls;
- action-based playback checkpoints in the existing
  `session_effects.playback_snapshot_json`;
- an active-screen music line and Settings cue controls.

There is no schema change, no new dependency, no new permission or service,
and no second engine or timer.

## 2. Prerequisites and actual results

| Check | Result |
|---|---|
| Phase 4 and Phase 6 reports read; tracker marked them done for review | ✔ |
| Docker dev container (`docker compose run --rm -T dev`) | Works. Docker Desktop had to be started first. |
| Toolchain | Flutter 3.50.1 stable, Dart 3.14.0 (container) |
| Physical device / emulator | **None** (BLOCKED) |
| Plugin APIs re-checked from the pinned sources | just_audio 0.10.6: `play()` completes when playback stops, so it is never awaited; `pause()` resolves on platform acknowledgment. audio_session 0.2.4: `setActive(true, androidAudioFocusGainType:)`. audio_service 0.18.19 |

## 3. Scope and assumptions

In scope: everything in the Phase 7 prompt §3–§11 that does not need a
device. Out of scope, per the prompt: DND, wake lock, exact alarms, new
services, backend, CI.

Reversible assumptions, documented in the PRD:

1. The standalone queue snapshot at Start is dropped, because standalone
   playback is never restored.
2. During a session, OS Pause, Stop and dismiss mean "user hold"; OS Play is
   rejected.
3. There is no transient auto-resume after an interruption.
4. Cue settings apply from the next session; there is no live change.
5. There is no cue preview button, because a preview would bypass the phase
   gate.
6. Haptic cue: deferred, with no control shown.

## 4. Implementation as executed

1. **Pure core:** `AudioPolicy` + `CueVerdict`, focus order + snapshot
   codec, `CuePlayer` port.
2. **Persistence:** `SessionConfig` v2 (`cueGain`, `shuffleSeed`; v1
   readable) and the `PlaybackSnapshotRepository` port on the Drift
   repository.
3. **Controller:** session API on `MusicPlayerController`, focus leases in
   `AudioSessionFocus`, publish `canPlay` in the bridge, remove the
   exclusion guard.
4. **Coordinator:** `AudioCoordinator` + `FocusAudioState`, `CueRelay`,
   providers, app startup wiring.
5. **Cue asset:** `tool/gen_cue_wav.dart` → `assets/audio/cue_880hz_120ms.wav`
   (pubspec asset).
6. **UI:** `SessionMusicLine` (router-injected slot) and Settings → Sound
   cue switch + cue volume.
7. **Docs:** this report, `docs/AUDIO_INTEGRATION.md` and spec updates.

## 5. Files

**New**

- `lib/core/audio/audio_policy.dart`, `focus_queue.dart`, `cue_player.dart`,
  `just_audio_cue_player.dart`
- `lib/app/audio/audio_coordinator.dart`, `focus_audio_state.dart`,
  `session_music_line.dart`
- `tool/gen_cue_wav.dart`, `assets/audio/cue_880hz_120ms.wav`
- `test/core/audio/audio_policy_test.dart`, `focus_queue_test.dart`,
  `cue_asset_test.dart`
- `test/app/audio/audio_coordinator_test.dart`, `session_music_line_test.dart`
- `docs/AUDIO_INTEGRATION.md`, this report

**Modified**

| File | Change |
|---|---|
| `music_player_controller.dart` | Session API, focus gate, transient mute, resume point, session command forwarding, `stop()` returns bool, cached logger |
| `playback_state.dart` | `FocusLease`, `SystemMediaState.canPlay` |
| `audio_session_focus.dart` | Lease set |
| `audio_service_bridge.dart` | Hide play when not allowed |
| `session_config.dart` | v2 |
| `session_repository.dart`, `drift_session_repository.dart` | Snapshot port |
| `cue_sink.dart` | `CueRelay` |
| `setup_controller.dart` | Seed + cue gain captured |
| `providers.dart` | Cue player, relay, snapshot repository |
| `app.dart` | Coordinator started before restore |
| `app_router.dart` | Music slot |
| `session_screen.dart`, `active_session_view.dart` | Slot parameter |
| `settings_screen.dart` | Cue controls |
| `pubspec.yaml` | Asset entry only |
| Tests | Helpers and 7 existing test files (§8.3) |
| Docs | Architecture, Database_local, Testing, PRD, Security, Design_System, MUSIC_PLAYER, TRACKER |

**Deleted:** `lib/app/playback_exclusion.dart`. This is a plain file
deletion; nothing was staged.

## 6. Versions and licences

No dependency was added, and `pubspec.lock` is unchanged by this phase. The
cue player reuses `just_audio` 0.10.6 (MIT). The cue asset is original
synthetic audio generated in the repository, with no licence obligations.

## 7. Cue metadata

The cue is a 880 Hz sine: 120 ms, 16-bit PCM, mono, 44.1 kHz, amplitude 0.6,
8 ms raised-cosine fades, 10 628 bytes. Its sha256 is
`7fd933c7094c02e26287d8ff28007d67a19f33eb07ca0395600f86d3234b65df`, identical
to the Phase 1 PoC asset. The format and the < 250 ms duration are checked by
`test/core/audio/cue_asset_test.dart`. **Audible onset latency has not been
measured.**

## 8. Schema and persistence

There is no schema change (v1, no migration). `config_json` v2 and the
`playback_snapshot_json` content are documented in `Database_local.md`
"Implementation status (Phase 7)". Covered by repository tests: the write
needs a live session, a stale seq is refused, terminal sessions are not
resurrected, DND and reminder obligations are preserved, the snapshot is
cleared at end, an obligation-free row is deleted with the session, and an
unreadable stored snapshot is replaced.

## 9. Acceptance traceability

| ID | Evidence (test file → test) | Level | Device |
|---|---|---|---|
| T03 | audio_coordinator_test "Start takes over from standalone…", "rapid Start/Stop/Start" | app | BLOCKED |
| T07 | "focus 6→0: music paused before each of five cues, no overlap…" | app (fake audio) | BLOCKED |
| T08 | "break 5..1 → focus: five cues, then the saved entry resumes…", "final break…" | app | BLOCKED |
| T09 | "T09 duplicate cue tokens never sound twice…" | app | — |
| T10 | "T10 scheduler jump 6→2 emits one cue only" | app | — |
| T11 | "Stop during a cue dispatch…", "stale native completion of the old session…" | app | BLOCKED |
| T13 / T30 | "cold recovery: silent until consent…", session_flow recovery tests | app/widget | BLOCKED |
| T17 | T17 group (unavailable media) | app | BLOCKED |
| T18 | Start handoff, immutable snapshot, seeded shuffle | app/domain | BLOCKED |
| T19 | "interruption: music held…", "headphones unplugged in a warning…" | app (fake focus events) | BLOCKED |
| T20 | session_music_line_test five themes × 200 % text; session_flow T20/T21 | widget | BLOCKED (TalkBack) |
| T24 | "T24 timer-only session without media access: cues only" | app | — |
| T25 | "OS commands in break/warning/paused…", "OS next in eligible focus…" | app | BLOCKED (real buttons) |
| T28 | snapshot codec + repository tests, config v1/v2 strictness | domain/repo | — |
| T29 | "T29 cue disabled or gain zero…", widget visual warning without sound | app/widget | BLOCKED |
| A01 | "A01 pause not acknowledged: mute fallback…", "A01 neither pause nor mute…" | app | BLOCKED |
| A02 | "A02 cue preload fails…" | app | BLOCKED |
| A03 | "A03 stuck cue at the next focus keeps music held" | app | BLOCKED |
| A04 | "manual pause survives break, timer pause/resume and next focus…" | app | — |
| A05 | music_player_controller_test (gain change while muted) | controller | BLOCKED |
| A06 | "A06 OS Stop during focus: music held, timer not cancelled" | app | BLOCKED |
| A07 | "A07 single instances" | app | BLOCKED (activity recreation, service reconnect) |
| A08 | recovery group + focus_queue_test mismatched/malformed snapshots | app/domain | BLOCKED |

**What the tests do not prove:** real audio output, real platform
acknowledgment timing, OS focus behaviour, background execution, the
notification and lock screen, Bluetooth routes, TalkBack and performance.

### 9.1 Changed existing tests

| Test file | Change |
|---|---|
| `music_player_controller_test.dart` | The exclusion group was replaced by "session reservation" and "focus queue (owner pomodoro)" groups, because the guard no longer exists. |
| `pomodoro_config_test.dart`, `value_semantics_test.dart` | Use config v2. v1 legacy reading is still tested. |
| `drift_session_repository_test.dart` | Phase 7 snapshot group added. |
| `session_flow_test.dart` | Fake cue player and focus overrides (no plugin timers); timer-only music line assertion. |
| `player_screens_test.dart` | The first slider is the music slider; cue settings test added. |
| `test/helpers/session_harness.dart` | Raw fixtures default to the current config version. |

No test was weakened or skipped.

## 10. Local commands and actual results

All commands were run in the Docker dev container
(`docker compose run --rm -T dev bash -lc '…'`).

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test tool` | 150 files, 0 changed, exit 0 |
| `flutter analyze` | No issues found |
| `flutter test --coverage` | **719 passed**, 0 failed |
| `flutter test` (second run, flakiness check) | 719 passed |
| `flutter build apk --debug` | ✓ Built `app-debug.apk` |
| `aapt2 dump permissions` | Same set as Phase 6 (READ_MEDIA_AUDIO, READ_EXTERNAL_STORAGE max 32, WAKE_LOCK, FOREGROUND_SERVICE, FOREGROUND_SERVICE_MEDIA_PLAYBACK, ACCESS_NETWORK_STATE, debug INTERNET) |
| `unzip -l` on the APK | `assets/flutter_assets/assets/audio/cue_880hz_120ms.wav` (10 628 bytes) present |
| `adb devices -l` | Empty list |

Line coverage from `coverage/lcov.info` (host test run, not device evidence):

| File | Coverage |
|---|---|
| `audio_policy.dart` | 100 % |
| `focus_queue.dart` | 100 % |
| `audio_coordinator.dart` | 93.4 % |
| `session_music_line.dart` | 100 % |
| `music_player_controller.dart` | 89.9 % |
| `drift_session_repository.dart` | 98.6 % |
| Project (excluding `.g.dart`) | 88.6 % |

Plugin adapters (`just_audio_cue_player.dart`, `just_audio_engine.dart`,
`audio_service_bridge.dart`, most of `audio_session_focus.dart`) are at 0–7 %:
they can be tested only on a device.

Issues found and fixed during verification:

- A test-scheduling mistake in T10: the late tick never fired in the fake.
- Late engine or cue acknowledgments used a disposed Riverpod `Ref` after a
  test (or the app) tore down the container. The fix caches the logger and
  focus port at build and adds `ref.mounted` guards after awaits.
- Loading a focus queue cleared a `stopUnconfirmed` issue.
- Focus navigation was blocked by `blockedBySession`.

## 11. Device / OS matrix

| Check | Status |
|---|---|
| Cue onset ≤ 250 ms, no music overlap (recorded output) | BLOCKED (no device) |
| Five cues per uninterrupted phase on a real session (25/5 ×2) | BLOCKED |
| Music continues in background focus; silent in break; no keepalive | BLOCKED |
| Background cue delivery (screen off) | BLOCKED; expected to be best effort |
| Call / other-app focus / headset unplug / Bluetooth during focus, warning and break | BLOCKED |
| Notification and headset buttons during focus, warning, break and pause | BLOCKED |
| Process death → recovery with real media; revoked URI | BLOCKED |
| Activity recreation / service reconnect (A07) | BLOCKED |
| TalkBack on the music line and the Settings cue controls | BLOCKED |
| 60-minute session, 10 start/stop cycles, profile frame timings, memory, battery | BLOCKED |

No audio recordings, instrumentation traces, latency, overlap or frame
measurements exist for this phase.

## 12. Security and accessibility review

**Security** (`Security.md` Phase 7):

- no new permission, service, dependency or network use;
- no forced volume or route;
- the mute is app-local;
- the checkpoint stores ids and positions only;
- logs carry no titles or URIs.

**Accessibility:**

- distinct labels for timer Pause and Pause music;
- the disabled button has a spoken reason;
- the music line is a live region that is not rebuilt per tick;
- 48 dp targets are checked;
- five themes at 200 % text pass without overflow (widget tests);
- the visual warning works without sound.

TalkBack is unverified.

## 13. Known limitations, blockers and debt

- **Blocker:** every device check in §11.
- Background cues depend on the Dart isolate running. Android may suspend
  the process in breaks, when no media is playing, so cues in the background
  are not guaranteed. The timer reconciles on resume.
- `silenceUnconfirmed` keeps music blocked for the rest of the session. This
  is conservative; it could be relaxed after device data.
- `ACCESS_NETWORK_STATE` (Media3) is still merged, unchanged from Phase 6.
- Plugin adapters are untested on the host.
- `PlaybackIssueKind.engineFailed` is still unused (Phase 6 debt).
- Checkpoint position is captured at actions only. After a crash during long
  uninterrupted playback, recovery resumes from the last action's position.
  This is by design (no per-tick writes).
- `PHASE_07_IMPLEMENTATION_PROMPT.md` remains untracked (the user's file;
  not touched).

## 14. Definition of done

| Item | Status |
|---|---|
| Format, analyze, tests, debug build | ✔ (actual results in §10) |
| Docs (AUDIO_INTEGRATION, this report, specs, tracker) | ✔ |
| Physical-device verification | ✘ BLOCKED |
| Staging, commits, pushes | None made |

## 15. Phase 8 recommendations

1. Run the §11 checks on a phone first, especially cue latency and overlap,
   background behaviour and the media buttons, before starting DND work.
2. Feed DND and capability state into `AudioPolicyInput` as a safety input,
   never as direct controller calls (`docs/AUDIO_INTEGRATION.md` §15).
3. Any boundary reminder should read `SessionCoordinator` deadlines, not run
   a second timer.

Stop here: Phase 8 waits for developer review.
