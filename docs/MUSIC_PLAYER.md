# FocusFlow — Standalone Music Player (Phase 6)

Status: implemented for review (2026-12-06). Unit- and widget-level verification only; every native and device behaviour below is **NOT TESTED** on a phone (none connected). Implementation report: `docs/PHASE_06_IMPLEMENTATION_REPORT.md`.

This document is the design reference for the standalone player: ownership, the command API, queue rules, concurrency, the system media session, audio focus, errors, gain, UI, and the Phase 7 handoff. Product rules come from `PRD.md` (AC04, AC07), boundaries from `Architecture.md` §4, persistence from `Database_local.md`, and safeguards from `Security.md`.

## 1. Architecture and ownership
```
UI (PlayerScreen, QueueSheet, ConnectedMiniPlayer, library/playlist rows, Settings slider)
        │ commands                        ▲ PlayerState (select)
        ▼                                 │
MusicPlayerController (Riverpod Notifier, the single coordinator)
   │ MusicEngine port      │ AudioFocusPort        │ SystemMediaPort
   ▼                       ▼                       ▼
JustAudioEngine        AudioSessionFocus       AudioServiceBridge
(one AudioPlayer)      (audio_session)         (audio_service handler, no player)
```
- **One engine.** `musicEngineProvider` creates exactly one `JustAudioEngine` (one `AudioPlayer`). `MainActivity` extends `AudioServiceActivity`, so the Activity and the media service share one cached Flutter engine: there is one Dart isolate and one player, even when the notification controls playback while the UI is gone.
- **One owner.** `PlayerState.owner` is `none | standalone | pomodoro`. Phase 6 only ever sets `none` or `standalone`; `pomodoro` exists for Phase 7.
- **audio_service exposes, it does not play.** `_FocusFlowAudioHandler` holds no player. It mirrors the coordinator's state into the media session and forwards system commands back to the coordinator (`SystemMediaCommand`).
- **Ports are pure Dart** (`lib/features/music/domain/playback_state.dart`). Tests replace them with `FakeMusicEngine`, `FakeAudioFocus` and `FakeSystemMedia` (`test/helpers/fake_player.dart`). No test touches a plugin.
- Files:
  - domain: `playback_queue.dart`, `playback_state.dart`
  - application: `music_player_controller.dart`
  - infrastructure: `just_audio_engine.dart`, `audio_session_focus.dart`, `audio_service_bridge.dart`
  - app wiring: `lib/app/providers.dart`, `lib/app/app.dart` (`playback_exclusion.dart` removed in Phase 7)
  - UI: `player_screen.dart`, `queue_sheet.dart`, `widgets/connected_mini_player.dart`, `lib/shared/widgets/app_percent_slider.dart`

## 2. Source resolution
- The queue stores **track IDs only** (app UUIDs from `tracks.id`), never URIs.
- Before **every** load the coordinator calls the Phase 5 `SourceResolver.resolve(trackId)` (timeout 5 s). It re-checks availability and returns the `content://` locator: a MediaStore URI or a SAF document URI with a persisted grant.
- just_audio opens the `content://` URI through Media3's `ContentDataSource` (read-only `ContentResolver`). No file path is read, no file is copied, cached or modified. The just_audio proxy is disabled (`useProxyForRequestHeaders: false`); there is no network source.
- Resolution results:
  - available → load;
  - missing / corrupt / unavailable → skip (§6);
  - permission denied → halt with `permissionOff` (skipping would fail for every track).

## 3. Command API and state
`MusicPlayerController` (`musicPlayerProvider`) commands:

| Command | Behaviour |
|---|---|
| `playFromLibrary(trackId, query)` | Queue = the full displayed song list (`TrackRepository.orderedIds(query)`, same order as the screen), starting at the tapped track |
| `playPlaylist(id, startTrackId?)` | Queue = playlist order, from the start or from the tapped member |
| `playQueue(ids, startIndex)` | Generic entry point used by the two above |
| `play` / `pause` / `togglePlayPause` | Resume / pause the current entry; pause is urgent (§5) |
| `stop` | Stop the engine, release focus, **clear the queue**, owner → `none` |
| `next` / `previous` | §4 rules |
| `selectEntry(revision, entryId)` | Jump to a queue row; ignored if the queue revision changed |
| `seek(position)` | Clamped to `[0, duration]`; ignored when duration is unknown |
| `setShuffle` / `setRepeat` / `cycleRepeat` | §4 rules |
| `previewGain` / `commitGain` | §8 |
| `dismissIssue` | Clears the visible issue |
| `setSessionExclusion(bool)` | Temporary Pomodoro guard (§10) |

Play commands return `PlayCommandResult`: `accepted`, `blocked` (session active), `empty` (no playable tracks) or `ignored`.

`PlayerState` separates **intent** from **observation**:
- `intent` (`PlaybackIntent`) is what the user asked for. `observedPlaying` and `processing` come from engine events.
- `showsPause` follows intent, so the button flips immediately, while `isAudible` follows observation.
- Other fields: `queue`, `currentTrack`, `duration`, `shuffle`, `repeat`, `gain`, `issue` (`PlaybackIssue` with a kind: `skipped`, `allUnavailable`, `permissionOff`, `focusDenied`, `interrupted`, `blockedBySession`, `stopUnconfirmed`, `gainNotSaved`; `engineFailed` reserved, see §6), `blockedBySession` and `sourceLabel`.
- Position is **not** in `PlayerState`. `playerPositionProvider` (autoDispose stream, 200–500 ms) feeds only the seek bar and mini progress, so position ticks never rebuild the whole tree.

## 4. Queue, shuffle, repeat, previous, seek
`PlaybackQueue` (pure, immutable):
- Built from a snapshot of track IDs. Duplicates are dropped (the first occurrence wins), an empty list gives no queue, and the start index is clamped.
- Each entry has a stable `entryId` (its canonical index). `revision` identifies the snapshot, so stale UI taps (`selectEntry`) are ignored.
- The queue is a snapshot: later library or playlist edits do not mutate it. A removed track is skipped when reached (resolve fails).

Rules:
- **Shuffle** (default off, runtime only, not persisted): Fisher–Yates with the injected `Random` (`playbackRandomProvider`; seeded in tests). The current entry is placed first.
  - The shuffled order is stable across position and repeat changes. Turning shuffle on while it is already on does nothing.
  - Turning it off restores canonical order at the current entry.
- **Repeat** (default off, runtime only): `off`, `all`, `one`.
  - `off`: a natural end at the last entry stops (the queue is kept, paused at the end). Manual next on the last entry does nothing.
  - `all`: wraps in both directions, reusing the same shuffle order.
  - `one`: a natural end replays the entry. Manual next/previous still navigate.
- **Previous:** position > 3000 ms restarts the track. At ≤ 3000 ms it goes to the previous entry; on the first entry it restarts, unless repeat-all wraps. Boundary tests cover 2999 / 3000 / 3001 ms.
- **Seek:** clamped; disabled (`canSeek == false`) when the duration is unknown or zero.
- **Advancement is Dart-controlled:** one source per load, not a just_audio `ConcatenatingAudioSource`. That keeps one resolve per track and one decision point for skips and the Pomodoro guard. The cost: playback is **not gapless**.
- A 10 000-track queue builds and shuffles in 11–12 ms over 3 runs (synthetic `BENCH queue10k_build_shuffle_ms`, host/container, not a device measurement).

## 5. Concurrency and race prevention
- **Generation token.** Every user command that replaces or ends playback bumps a generation. Each async continuation (resolve, load, focus, system publish) re-checks it and drops itself when stale. Late `play()` futures can therefore never restart music after stop, a newer command, or the session guard.
- **Native op chain.** Load, play and seek are serialised on one chain, so they cannot interleave. **Pause, stop and volume are urgent**: they bypass the chain and reach the engine immediately.
- **Load tokens.** `JustAudioEngine` tags every event with the token of the load that produced it. Completion and failure are handled at most once per token; events from an older source are ignored.
- **`play()` is never awaited.** In just_audio its future completes only when playback stops. The adapter also pauses before each load, because just_audio's `playing` flag survives a source change.
- **Ghost-playback guard.** If the engine reports playing while intent is not `play`, or no owner exists, the coordinator pauses it.
- **Idempotent start.** Repeated play taps for the same request do not create a second load.
- **Bounded waits** (`PlayerTimeouts`, injectable): resolve 5 s, load 15 s, stop 2 s, focus 3 s, system publish 3 s.
  - If stop is not confirmed in time, the engine volume is forced to 0 and `stopUnconfirmed` is shown. Silence is guaranteed even if the decoder hangs.

## 6. Errors, skips and recovery (T17)
- **Skip semantics:** an unavailable entry is skipped, at most once per traversal, and at most 25 consecutive skips (`maxConsecutiveSkips`).
  - If no entry in the traversal plays, the player stops with `allUnavailable`.
  - A single skip shows `skipped` (live region, not modal).
- **Decoder failure** (`PlayerException.code` 0 source / 1 renderer → `EngineFailure.decoder`): the source is resolved again.
  - If it still resolves as available, the file is treated as corrupt: the track is marked `corrupt` through the existing repository API (no new column) and skipped.
  - Otherwise the resolver's state (missing/denied) applies.
- **Transient/unexpected failure** (other codes, load timeout): the entry is skipped like an unavailable one but is **not** marked in the database (the file may be fine).
- Error skipping ignores repeat-one (a corrupt entry cannot trap the player) and wraps only with repeat-all.
- **Permission revoked:** halt with `permissionOff` without walking the queue or marking rows. The library screen offers the Phase 5 recovery (Try again / Open settings).
- **Try again** (issue banner) is an explicit `play()`: after an error or `allUnavailable` it resets the skip budget and re-resolves the current (last attempted) entry. There is no automatic retry loop.
- `PlaybackIssueKind.engineFailed` is declared but not emitted in Phase 6 (transient failures skip instead); it is kept for Phase 7 and listed as debt.
- **Process death:** the queue is runtime only; nothing is restored after a cold start (no persisted queue, no schema change).

## 7. Audio focus, interruptions, headphones (T19) and system media
- `audio_session` is configured once with `AudioSessionConfiguration.music()` plus `androidWillPauseWhenDucked: true`.
  - just_audio's own handling is off (`handleInterruptions: false`, `handleAudioSessionActivation: false`), so the coordinator alone decides.
- **Focus is requested on play,** after the media-session state is published (API 35 ordering). Focus denied leads to no playback and `focusDenied`.
- **Interruption begin** (call, other app, duck): pause and set `interrupted`.
  - **Interruption end: no automatic resume.** This is a conservative choice; the user presses Play.
- **Becoming noisy** (headphones unplugged / Bluetooth disconnected): immediate pause. Never resumes or switches to the speaker on its own.
- Focus is released on stop and on halt. Volume and audio route are never forced.
- **audio_service** (initialised lazily on the first accepted play, not at app start):
  - notification channel `dev.focusflow.focusflow.music` ("Music playback");
  - compact actions previous / play-pause / next, plus stop; seek is offered as a system action;
  - `androidStopForegroundOnPause: true`: the foreground service ends when paused, so there is no indefinitely held paused foreground service;
  - `androidNotificationOngoing: false`;
  - `androidResumeOnClick: false`: a media button cannot cold-start playback without the UI.
- System commands (notification, lock screen, headset buttons, Bluetooth) go through the same coordinator methods as the UI, so they get the same guards, including the session guard.
- Notification deleted (swipe while paused) leads to stop. Task removed (swiped from recents) keeps audible playback running in the media service, like other music apps; if nothing is audible it stops and releases the service.
- `MediaItem.id` is `track:<uuid>`. Title and artist (fallbacks "Untitled track" / "Unknown artist") and the duration are published; there is no artwork and no URI.
- Only the current item is published, not the whole queue.
- The audio_service silence keep-alive track is never used (`androidForceEnableMediaButtons` is not called).
- If `ensureReady` fails or times out, playback still works in the foreground. Background playback and system controls are then unavailable (logged under category `player`, no metadata).

## 8. Gain
- Music gain is the existing `settings.music_gain` column (finite 0..1, validated in `AppSettings`; NaN/∞ rejected). No schema change.
- `previewGain` sets the engine volume live while dragging. `commitGain` persists once on release through `SettingsController.change`.
  - If saving fails, the volume reverts to the stored value and `gainNotSaved` is shown.
- The gain is app-relative (`AudioPlayer.setVolume`). It never changes the system volume.
- The same `AppPercentSlider` is used in Settings ("Sound" → Music volume) and on the player. Both read the same state.

## 9. UI
- **Full player** (`/player`, pushed above the shell):
  - header (Close player, "Now playing", source label, Open queue);
  - placeholder artwork tile; issue banner (live region, Try again / Dismiss);
  - title/artist; seek bar (local drag preview, commit on release, reset on track change; disabled for unknown duration);
  - transport (Previous, Play/Pause, Next); Shuffle and Repeat pills (labels "Shuffle on/off", "Repeat off/all/one");
  - volume slider; "Stop and clear queue".
  - Landscape uses two columns. With nothing queued it shows "Nothing playing" with **Go to Music**.
- **Queue sheet:**
  - meta line "N in queue · shuffle x · repeat y";
  - a lazy list in effective order, current entry marked; metadata is loaded per visible row (`queueTrackProvider`), so 10k entries are cheap;
  - tap = `selectEntry`. Portrait shows a sheet; landscape shows a centred dialog (≤ 460 dp), as in Phase 5.
- **Mini-player** (`ConnectedMiniPlayer`, in the shell's bottom column above the floating nav bar):
  - shown only while a standalone queue exists and no session blocks;
  - title, status, Play/Pause, Next ("Next track") and a thin progress line excluded from semantics;
  - tap opens `/player`.
- **Entry points:** Music library song rows ("Play <title>…"), playlist detail Play button (with a disabled reason when empty) and member rows.
- Closing the player or navigating back never stops playback. Only Stop, the session guard, a notification dismissal, or task removal while nothing is audible stops it.
- Accessibility:
  - 48 dp targets and labelled controls;
  - state is in labels ("Pause", "Shuffle on");
  - the issue banner is a live region;
  - the countdown-style text scaling rules do not apply (normal text scaling);
  - tested in all five themes at 200 % text with Android tap-target and labelled-target guidelines.

## 10. Temporary Pomodoro exclusion (Phase 6 only)
> **Superseded in Phase 7.** The guard and `lib/app/playback_exclusion.dart` were removed. Session arbitration now lives in the `AudioCoordinator` (`docs/AUDIO_INTEGRATION.md`). This section is kept as Phase 6 history.

- `standaloneExclusionGuardProvider` (`lib/app/playback_exclusion.dart`, read in `appStartupProvider` after session restore) watches the session.
- `sessionExcludesStandalone` returns true while a session is starting, loading, active (any phase, paused included) or in recovery.
- When the guard engages:
  - the player stops (confirmed stop), focus is released, the queue is cleared and `blockedBySession` is set;
  - play commands from any source, UI or system, return `blocked`;
  - the library shows a SnackBar and the mini-player hides.
- When the session ends, the exclusion lifts but **nothing is restored**. This matches T18 ("standalone not auto-restored").
- This is deliberately minimal. Phase 7 replaces it with the full arbitration reducer (`Architecture.md` §4): focus playlist playback, warning-window pause, cues, and resume rules.

## 11. Phase 7 handoff
- Reuse `MusicPlayerController` as the single music coordinator.
  - Add a `pomodoro` owner path instead of a second engine; replace the exclusion guard with the reducer.
- Already in place:
  - generation and load tokens, urgent pause with a forced-silence fallback (the T07/T11 building blocks);
  - focus/interruption handling;
  - the system-command funnel.
- Missing for Phase 7:
  - cue player;
  - a confirmed-pause-before-cue contract with a deadline;
  - focus-playlist snapshot playback;
  - resume position cache / user-suppressed intent;
  - break silence.
- Prototype discrepancy: prototype v0.2 restores the standalone track after a session. The spec (T18) says not to restore. Phase 6 follows the spec. If the owner wants the prototype behaviour, it needs a PRD change in Phase 7.

## 12. Known limits
- Not gapless (Dart-controlled advancement).
- No persisted queue, position, shuffle or repeat: they are runtime only by design, with no schema for them.
- The system queue is not published; only the current item is.
- No artwork (no artwork pipeline in MVP).
- Media3 1.4.1 adds `ACCESS_NETWORK_STATE` (normal permission, no runtime prompt). It is kept until a device test shows that removing it is harmless (`tools:node="remove"` option).
- Plugin-level logcat output (just_audio/ExoPlayer, audio_service) is outside app control. It may include URIs in debug builds; release logging is not yet audited on a device.
- iOS is not configured (Android-first). An iOS build would need `UIBackgroundModes audio` and verification.

## 13. Device verification checklist (all NOT TESTED)
Run on a physical phone (API 33+ preferred, plus one API ≤ 32):
1. Play from the library and from a playlist; next, previous at under and over 3 s, seek, shuffle, repeat all/one; the mini-player and the full player stay in sync.
2. Lock the screen and background the app: playback continues, the notification shows title/artist, and its controls work.
3. Pause from the notification and wait: the foreground service stops and the notification can be dismissed; dismissing it stops playback.
4. Swipe the app away from recents: while playing, playback continues with working notification controls; while paused, the service stops and nothing lingers (`adb shell dumpsys activity services dev.focusflow.focusflow`).
5. Headset button / Bluetooth play-pause; after the app is killed, a media button must **not** cold-start playback.
6. Incoming call, and another app taking focus (e.g. a video app): pause, no auto-resume. Navigation-prompt duck: pause.
7. Unplug wired headphones / disconnect Bluetooth: immediate pause, no speaker blast.
8. Delete a playing file / revoke media permission / play a corrupt MP3: skip or halt with the correct message; the track is marked as in Phase 5.
9. Start a Pomodoro while music plays: music stops within about 1 s, the notification goes away, play is refused during the session, and nothing resumes afterwards.
10. Music volume slider: live preview, persisted after restart, system volume untouched.
11. TalkBack across the player, queue and mini-player; 200 % font; landscape.
12. Profile mode: scroll the library while playing, open a 1000+ entry queue; frame timings, CPU, memory, battery over 30 min.
13. `adb logcat` during playback: check what the plugins log (URIs/titles) in debug vs release.

## 14. Troubleshooting
- **No notification / background stops:** `ensureReady` failed (log category `player`: "system media controls unavailable"). Check `POST_NOTIFICATIONS` on API 33+ (not requested by the app in Phase 6; the media notification may be hidden if the user denied notifications, while playback continues) and battery restrictions.
- **"Couldn't play" right away:** check the media permission (Library → Try again) and that the file still exists; run a rescan.
- **Music stops when a session starts:** this is intended (§10) until Phase 7.
- **Volume did not save:** a `gainNotSaved` banner appears; the database write failed. Retry by moving the slider again.
