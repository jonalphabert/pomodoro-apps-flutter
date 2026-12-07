# Audio Integration — Pomodoro × Music (Phase 7)

Status: implemented for review, 2026-12-07. Local gates passed. **Nothing in
this document has been verified on a physical device.** Device-dependent
statements are design intent until the checks in
`docs/PHASE_07_IMPLEMENTATION_REPORT.md` §11 are run.

## 1. Architecture and ownership

```
SessionCoordinator (one timer, Phase 4) ──state──▶ AudioCoordinator (app layer, one)
        │ CueEvent (via CueRelay)                    │  AudioPolicy.decide (pure)
        └──────────────────────────────────────────▶ │
MusicPlayerController (one engine, Phase 6) ◀─commands─┤  focus gate / mute / queue
CuePlayer (one preloaded cue player)        ◀─play/silence─┤
AudioSessionFocus (one audio session)       ◀─leases: music, cue
AudioServiceBridge (one media session)      ◀─published controls (via controller)
```

| Piece | File | Responsibility |
|---|---|---|
| `AudioPolicy` | `lib/core/audio/audio_policy.dart` | Pure reducer: session window + intent flags → `AudioDecision`; `cueVerdict` for each cue. No I/O. |
| `focusPlaybackOrder`, `FocusPlaybackSnapshot` | `lib/core/audio/focus_queue.dart` | Deterministic focus order (seeded shuffle) and the strict checkpoint codec. |
| `CuePlayer` / `JustAudioCuePlayer` | `lib/core/audio/` | Port + adapter for the single preloaded cue player (a second `just_audio` player instance, used only for the cue asset). |
| `AudioCoordinator` | `lib/app/audio/audio_coordinator.dart` | The only arbiter. Applies decisions, runs the silence barrier, plays cues, keeps intent, writes checkpoints, handles OS events and session-time media commands. Publishes `FocusAudioState`. |
| `MusicPlayerController` | `lib/features/music/application/` | Still the **only music engine owner**. Gained a session API: `reserveForSession`, `loadFocusQueue`, `focusPlay`, `focusSilence`, `forceMute`, `focusNavigate`, `setSessionControls`, `releaseSession`, `focusCheckpoint`. |
| `SessionMusicLine` | `lib/app/audio/session_music_line.dart` | Active-screen music line + Pause/Resume music. Injected into `SessionScreen` by the router, so the pomodoro feature does not import music. |

Owner values: `none`, `standalone`, `pomodoro`. Only the AudioCoordinator moves
the owner to and from `pomodoro`. While it is `pomodoro`, every standalone
command returns `blocked`. The controller refuses `play` unless the focus gate
is open, both before and after each await. A play that is already in flight
when the gate closes is therefore discarded and not played.

The temporary Phase 6 guard `lib/app/playback_exclusion.dart` has been removed.

## 2. Sources of truth

- **Time and phase:** the `SessionCoordinator` snapshot only. Audio never
  pauses, delays or advances the timer. Cue tokens come from the timer.
- **Session audio config:** the immutable `SessionConfig` captured at Start:
  `trackIds`, `shuffle`, `shuffleSeed`, `cueEnabled`, `cueGain`. Playlist or
  Settings edits apply from the next session.
- **Playback reality:** `PlayerState` from the controller, which reflects
  what the engine reports. The UI shows `loading` until playback is observed,
  never "playing" for a request that was only sent.
- **User intent:** `userHold` / `systemHold` flags in the AudioCoordinator,
  checkpointed with the playback position.

## 3. Policy truth table (`AudioPolicy.decide`)

Window comes from the session view (`_AudioView.window`); "queue" means the
session has focus tracks.

| Window | Music gate | Block reason | Cue window | Pause music | Resume music |
|---|---|---|---|---|---|
| none (no session) | closed | noSession | no | no | no |
| reserved (Start in progress) | closed | starting | no | no | no |
| recovery (cold, awaiting choice) | closed | recovery | no | no | no |
| focus > 5 s, queue, no holds | **open** | none | no | yes | no |
| focus > 5 s, user hold | closed | userHold | no | no | yes |
| focus > 5 s, system hold | closed | systemHold | no | no | yes |
| focus > 5 s, all tracks unavailable | closed | unavailable | no | no | yes (retry) |
| focus > 5 s, restoring checkpoint | closed | restoring | no | no | no |
| focus > 5 s, silence unconfirmed | closed | silenceUnconfirmed | no | no | no |
| focus 5..1 s | closed | warning | **yes** | no | no |
| break (non-final) > 5 s / 5..1 s | closed | breakPhase | 5..1 s only | no | no |
| final break | closed | finalBreak | 5..1 s only | no | no |
| timer paused | closed | timerPaused | no | no | no |
| any, no queue | closed | timerOnly | warning only | no | no |
| terminal | closed, release | terminal | no | no | no |

Priority when several apply: OS safety (interruption, noisy route, unconfirmed
silence) > phase (warning/break/paused) > user hold > unavailable. Cues are
allowed only in a cue window and never while a safety hold or
`silenceUnconfirmed` is active.

## 4. Start, handoff and queue snapshot

1. Session enters `starting` → the coordinator calls `reserveForSession()` on
   a serialised owner chain. Standalone playback is stopped (pause + clear
   queue), the owner becomes `pomodoro` and the gate stays closed. Standalone
   music is **never restored** later.
2. Session becomes active → `focusPlaybackOrder(trackIds, shuffle, seed)`
   (dedup, xorshift32 Fisher–Yates; seed drawn at setup when shuffle is on and
   there is more than one track) → `loadFocusQueue(order)` with repeat-all and
   no runtime reshuffle. The cue is preloaded at the same time.
3. Focus > 5 s with an open gate → `focusPlay()`. The queue starts at its own
   first entry even if standalone was playing the same playlist.
4. The order is fixed for the session. Library changes (a track going
   missing) do not rebuild it. Unplayable entries are skipped by the Phase 6
   bounded skip.

Rapid Start/Stop/Start: owner operations run on one chain. Each session id
invalidates the effects of the previous one. Test: "rapid Start/Stop/Start".

## 5. Cue asset

| Property | Value |
|---|---|
| File | `assets/audio/cue_880hz_120ms.wav` (declared in `pubspec.yaml`) |
| Format | RIFF WAV, PCM 16-bit, mono, 44.1 kHz, 10 628 bytes |
| Content | 880 Hz sine, amplitude 0.6, 8 ms raised-cosine fades, 120 ms |
| sha256 | `7fd933c7094c02e26287d8ff28007d67a19f33eb07ca0395600f86d3234b65df` (identical to the Phase 1 PoC asset) |
| Provenance / licence | Generated by `tool/gen_cue_wav.dart` (repo source); no third-party audio |

The cue is preloaded once per session (`preload`, 3 s budget) and re-armed
after each play. Ticks cause no disk reads. Cue gain is the session's
`cueGain`, applied to the cue player only. Music gain and system volume are
never touched.

## 6. Silence barrier and cue token protocol

For each `CueEvent(token = sessionId/phaseOrdinal/secondsRemaining, revision)`:

1. Re-sync the session view, then validate the session id, ordinal and
   revision. Deduplicate by token (`_cueSeen`). Duplicate tokens never sound
   twice (T09).
2. `cueVerdict` precheck: `stale` (not the current revision/phase), `disabled`,
   `muted` (gain 0), `unsafe` (interruption or noisy route), `late` (the
   displayed second moved on, or less than `cueDuration` is left in the
   second).
3. **Silence barrier:** wait for the music pause acknowledgment for up to
   150 ms. If none arrives, use the app-local mute (`forceMute`, volume 0,
   persisted gain untouched) for up to 100 ms. If that is not acknowledged
   either, suppress the cue, mark `silenceUnconfirmed`, show the status
   `degraded` with `CueIssue.silenceUnconfirmed`, and keep music blocked for
   the rest of the session (A01).
4. Cue focus lease (`FocusLease.cue`, `gainTransientMayDuck` unless the music
   lease already holds focus), 300 ms budget. If it is refused, the result is
   `CueIssue.blockedBySystem` and the warning is shown visually only.
5. Recheck the verdict after the awaits, then `cue.play(gain)` (150 ms
   dispatch budget, never awaited to completion).
6. If the session or phase changed during dispatch, silence that cue
   (compensation, T11). Leaving the cue window always silences the cue before
   music may resume (A03).

A scheduler jump (6 → 1.5 s) emits only the current second. Historical cues
are never replayed (T10). The visual warning in the countdown is independent
of all of the above (T29).

## 7. Concurrency

- **Owner chain** (`_owner`): reserve / load / restore / release run strictly
  in order.
- **Gate epoch:** each open or close decision supersedes the previous one. A
  close stores its `focusSilence()` future (`_silence`) so that the cue
  barrier waits on the same acknowledgment.
- **Controller generations** (Phase 6): load/play tokens drop stale native
  completions. A natural track end while the gate is closed only advances the
  position and never starts playback.
- **Checkpoint chain** (`_snapTail`): writes are serialised and carry a
  monotonically increasing `seq`. The repository refuses a lower seq.
- After every await: `ref.mounted` and session-id checks. Loggers and the
  focus port are cached at build, because late engine acknowledgments may
  arrive after the provider was disposed.

## 8. Manual pause, system interruptions, media controls

| Event | Effect |
|---|---|
| In-app **Pause music** (focus only) | `userHold`, survives warnings, breaks, timer pause/resume and later focus phases. Only **Resume music** in an eligible focus clears it (A04). Timer Resume never clears it. |
| Interruption began (call, other app, transient loss) | `systemHold` + cues suppressed until the interruption ends. Music does **not** auto-resume; the user taps Resume music (T19). |
| Becoming noisy (headset unplugged) | `systemHold`. No cue through the speaker for the rest of that phase. |
| Music focus denied | `systemHold` with reason text. |
| OS / notification / headset **Pause, Stop, dismiss** during a session | Treated as `userHold`. The timer is never cancelled and the owner gate is kept (A06). |
| OS **Play** during a session | Rejected. The play control is hidden (`SystemMediaState.canPlay = false`); the app UI is the place to resume. |
| OS next / previous / seek | Only when `navigationAllowed` (eligible focus, music available). Otherwise ignored. Intent is kept: a held queue moves without playing. |
| Task removed | No change to session audio. |

## 9. Settings

- `settings.cue_enabled`: Settings → Sound → "Countdown cue" switch.
- `settings.cue_gain`: "Cue volume" slider. Previewed locally while dragging,
  saved once on release, disabled while the cue is off.
- Both are captured into `SessionConfig` at Start. A running session keeps
  its values; there is no live change.
- There is no cue preview button, because a preview would bypass the phase
  gate.
- Temporary silence (gate, mute) is runtime state only and never writes
  settings. A music gain change while muted is stored but not applied to the
  engine until the mute lifts (A05).

## 10. UI (`FocusAudioState` → `SessionMusicLine`)

| Status | Line (prototype v0.2 wording) | Button |
|---|---|---|
| timerOnly | Timer only · no playlist | — |
| starting / loading | Starting music… / *title* · starting | per policy |
| playing | *title* | Pause music |
| pausedForCue | Music paused for cue | Music off (disabled) |
| pausedForBreak | *title* · paused for break | Music off |
| finished (final break) | Music finished for this session | Music off |
| pausedWithTimer | *title* · paused with timer | Music off |
| pausedByUser | *title* · paused by you | Resume music |
| pausedBySystem | *title* · paused by system + reason caption | Resume music |
| recoveryPending | *title* · waiting for you | Music off |
| unavailable | reason (e.g. "Music access is off.") | Resume music (retry) |
| degraded | Music muted · audio could not be confirmed | Music off |

The disabled button's accessible name is "Music unavailable during break, cue
or pause". `CueIssue` adds a caption such as "Countdown sound unavailable ·
visual only". The line is a polite live region that rebuilds only on audio
state changes, not on timer ticks. Timer Pause and Pause music have distinct
labels.

## 11. Persistence and recovery

No schema change: still v1, no migration.

- `active_session.config_json` / `config_version` **2** adds `cueGain` and
  `shuffleSeed`. Version 1 rows remain readable (cue gain 1, no seed). The
  JSON `v` must equal the column version.
- `session_effects.playback_snapshot_json` stores `FocusPlaybackSnapshot` v1:
  `{v, sessionId, entry, trackId, positionMs, userHold, systemHold, seq, atMs}`.
  It is written only for the live running/paused stored session, never with a
  lower seq, and never touches the DND or reminder columns. It is set to NULL
  at session end. An obligation-free row is deleted together with the session.
- Checkpoints are written at actions (gate close acknowledged, entry change,
  hold changes, release), **never per position tick**. A failed write sets
  `checkpointUnsaved` and does not affect the timer.
- **Cold recovery:** the session waits for Resume/End with music silent. On
  Resume the snapshot is decoded strictly against the session id and the
  recomputed order: entry and trackId must match, and the position is capped
  at 24 h. A valid snapshot loads the saved entry and position and keeps its
  holds. A missing, malformed or mismatched snapshot loads the queue from
  entry 0 with `userHold` set, so the user decides (A08). Revoked or missing
  URIs fall into the bounded skip and the `unavailable` status. No sound
  plays before consent (T13/T30).
- Standalone queue state is not persisted (unchanged from Phase 6).

## 12. Cleanup

At terminal or session end: silence the cue, release the cue lease, then on
the owner chain `releaseSession()` (stop with one retry, unmute, unblock, owner
`none`), `cue.release()`, clear the snapshot. Standalone music is never
auto-restored.

## 13. Failure modes

| Failure | Behaviour |
|---|---|
| Pause not acknowledged in 150 ms | Mute fallback, cue plays (A01). |
| Pause and mute both unacknowledged | Cue suppressed, degraded, music blocked for the session, timer unaffected (A01). |
| Cue preload fails / times out | Visual warning only, one preload per session, no retry storm (A02). |
| Cue still sounding at next focus | Silenced before music resumes; a stale callback cannot restart it (A03). |
| Stop confirmation unacknowledged | `stopUnconfirmed` issue kept; `focusPlay` refuses. |
| Snapshot write fails | `checkpointUnsaved`; next action retries with a higher seq. |

## 14. Platform limitations (unverified on device)

- Background: music plays in the background only through the existing Phase 6
  media service while the focus gate is open. During breaks and warnings no
  audio plays. No silent keepalive is used, so Android may suspend the
  process. The timer reconciles on resume. Cues are emitted only while the
  Dart isolate runs ticks; **background cue delivery is not guaranteed** and
  needs device measurement.
- No exact alarms or new services were added. The manifest permissions are
  unchanged from Phase 6.
- Cue onset under 250 ms and the absence of overlap are design budgets until
  measured with real audio output.

## 15. Phase 8 integration points

- **DND / capability changes** should arrive as additional inputs to
  `AudioPolicyInput` (for example an `osSafetyHold`) or as focus events
  handled by the AudioCoordinator. They must never call the music controller
  directly or bypass the gate.
- **Lifecycle reminders** should read the session deadline from the
  `SessionCoordinator` snapshot, not run a second timer.
- **Wake lock / awake** stays outside the audio layer.
