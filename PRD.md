# PRD — FocusFlow

Status: proposed specification v0.1. Product owner: solo developer. Platform: Android phone first, iOS parity where public APIs allow. Proposed defaults are decisions to validate, not immutable product requirements.

## 1. Problem and outcomes
Users often switch between a timer, a music player and system notification settings. FocusFlow centralizes these activities while keeping the active screen quiet and legible from a desk. MVP succeeds when a user can configure a session offline, play locally owned music only during focus, complete cycles reliably and understand permission failures without being blocked.

Primary flow: open app → choose preset → change repeats/playlist → start → landscape timer → focus/break automatically alternate → completion → portrait setup. Secondary: Music tab → library/playlist → player; Settings tab → themes, sound, focus mode.

## 2. Scope
| ID | Priority | Requirement |
|---|---|---|
| P-01 | Must | Setup presets 50+10 and 25+5; custom work/break duration and count |
| P-02 | Must | Active timer, auto phases, pause/resume, stop confirmation, completion |
| P-03 | Must | Five-second countdown cue in every running phase, music never masks it |
| P-04 | Must | Android local MP3 discovery and manual import; iOS selected files fallback |
| P-05 | Must | Create/rename/delete playlists, add/remove/reorder tracks, search |
| P-06 | Must | Independent player: play/pause/next/previous/seek/shuffle/repeat, mini-player |
| P-07 | Must | Light, dark, high contrast light/dark, pastel; persist selection |
| P-08 | Should | Opt-in Android DND for active session, restore only app-owned changes |
| P-09 | Must | Offline, local data, lifecycle-safe timer and recoverable session |
| P-10 | Must | Adaptive layout, accessible controls and performance profiling |
| P-11 | Should | Screen-awake toggle, optional haptic cues, system media controls |
| P-12 | Later | Paid themes, store purchase/restore, optional session history/statistics, cloud sync |

No streaming, login, ads, remote API, music editing, DRM bypass, or automatic filesystem-wide access. No long-break rule in MVP. No attempt to guarantee continuous background operation under all OS constraints.

## 3. Setup screen (portrait preferred)
- Default Classic 25/5, repeat 4, playlist None, DND off, screen awake on. Persist last valid config.
- Preset cards: Classic 25/5 and Deep Focus 50/10; Custom offers numeric input with increment/decrement. Focus 1–180 minutes, break 1–60 minutes, repeats 1–20; integer minutes. Invalid values disable Start and show inline explanation. Default custom 25/5.
- One cycle means one focus plus one break. Include final break by default; completion follows it. Display total = repeats × (focus + break), plus total focus time. No hidden rounding. A later final-break toggle may be added, not in MVP.
- Playlist selection optional. Show no playlist, valid selected playlist, or missing/empty state; allow timer-only mode. DND and keep-awake controls show current capability. Start double taps are idempotent; lock configuration into an immutable session snapshot.
- Start begins first focus immediately (no initial countdown). Five-second warning at the end of breaks indicates upcoming work; at end of work indicates upcoming break; final break indicates completion. Setup never plays focus music before successful Start.

## 4. Active Focus screen (landscape preferred)
Large tabular countdown MM:SS or H:MM:SS, Focus/Break label, cycle X of N, next phase, progress, pause/resume and stop. Optional compact track name/music status and visual cue. No bottom nav, playlist browsing or full player. Both landscape directions allowed on phones; portrait/large-window fallback is mandatory. At 0 transition automatically without user action. Never display negative values or run two sessions. Use a completion screen/sheet with completed focus count and planned/actual elapsed summary; return to setup portrait preferred. Do not persist analytics/history unless separately implemented.

- Pause freezes remaining time and music; no beep while paused. Resume continues same phase and remaining duration; previously emitted cues do not replay. A pause during warning resumes silence until next eligible cue/transition.
- Stop opens confirmation without silently pausing the timer. Confirm cancels cues and playback, clears active snapshot, releases DND/awake and exits. Cancel leaves session intact. If completion occurs while dialog open, dismiss and show completion instead.
- Back gesture triggers same stop flow; lifecycle exit does not silently create a duplicate session. While active, route to player is intentionally blocked; system media actions must obey session ownership rules.

## 5. Timing and sound contract
For every focus and break phase, at 5, 4, 3, 2, 1 seconds remaining emit one short cue (< 250 ms asset, no overlap). Pause music before first cue at 5s and hold through boundary. At focus→break music remains paused; break→focus resumes from saved position if allowed and playlist is valid; final break→complete stays stopped. No separate 0s sound required. Last five seconds are a state within the phase, not an extra five seconds. Cue volume separate from music; visual fallback always; respect system volume, calls, DND/media policy, and accessibility settings. No forced audio volume, no guaranteed audibility on mute.

Example 2 × 25/5: focus 25 → break 5 → focus 25 → break 5 → completed. Total 60 min. Cue starts at minute 24:55, 29:55, 54:55, 59:55 relative to session start. At most one cue per phase/second token. If scheduler jumps from 6s to 2s, pause music immediately and emit only 2s cue, never replay missed 5/4/3. If boundary already passed, reconcile phase first; do not beep historical cues.

Background: foreground active screen is the guaranteed target. Best-effort cues and boundaries while backgrounded, with Android legitimate media service when playing and permitted local boundary reminders if enabled. If process suspended/killed, no promise of five audible ticks; on return recover correct elapsed phase. Never play music or enable DND silently on cold recovery: ask user to Resume or End. If elapsed has finished, show completed result. Force-stop/reboot is not continuous execution. Do not use silent audio as a keepalive.

## 6. Music library / player
- First visit shows explanation and user-triggered Scan or Import; denied permission yields retry/open settings and timer-only/manual import where available. Scan indexed shared MP3s, including removable volumes where accessible. Use MediaStore, not recursive storage traversal; iOS document picker for user-selected MP3s/folders. Unsupported/cloud-only inaccessible files report status.
- Display title (filename fallback), artist (Unknown fallback), duration, optional artwork; searchable list, sorted by title with deterministic ties; refresh explicit. No duplicate entries for same source identifier. Missing/invalid files never crash; mark unavailable and skip boundedly, retain playlist references for relink. No deletion of original files.
- Playlist name 1–80 chars, trim, case-insensitive unique proposed. Add multiple tracks, reorder, remove tracks, delete playlist with confirmation (does not delete audio). Empty playlists allowed but not playable. MVP one track once per playlist.
- Player: progress/seek, play/pause, previous (restart current if >3 seconds), next, repeat off/all/one, shuffle with stable queue, playback error states. Mini-player on portrait tabs when track loaded; collapse when none. Local metadata only. Standalone playback can continue while app backgrounded if OS allows.
- Phase 6 implementation clarifications (no scope change, `docs/MUSIC_PLAYER.md`):
  - A song tap queues the full displayed list (current search) starting at that song. A playlist Play queues the playlist order.
  - Stop clears the queue. Shuffle and repeat are runtime only, default off.
  - Interruptions never auto-resume (the conservative default below).
  - Phase 7 decision: starting a session stops standalone playback and clears its queue. The standalone queue-position snapshot in the rule below is **dropped**: standalone never auto-resumes, and an explicit "resume standalone" feature is not in scope.
  - Phase 7 clarifications of the rule below:
    - During a session, system or notification **Pause, Stop or dismiss** pauses focus music as a user pause. It never cancels the timer.
    - System **Play** is not offered during a session; the user resumes music in the app ("Resume music").
    - After a call, focus loss or headset unplug, music stays paused until the user resumes it. There is no transient auto-resume (the conservative default).
    - Cue enabled and cue volume are captured at Start and apply from the next session (`docs/AUDIO_INTEGRATION.md`).
- Starting Pomodoro stops standalone ownership, snapshots queue position, loads selected focus playlist at start (even if same playlist). Standalone playback does not auto-resume when session ends. Focus default repeat-all to cover long sessions; shuffle uses config if enabled. User/media pause during focus suppresses auto-resume until explicit in-app resume-music; break/warning blocks play/seek/next/previous that could initiate playback (non-play actions no-op during blocked window). Calls/headset disconnect/audio focus loss: pause; no automatic restart after unsafe interruption unless verified transient and focus state permits, with conservative default requiring user resume.

## 7. Settings
Five theme cards with preview and immediate application; persist selected theme. Music and cue gain controls (0–100%), cue enabled, haptic optional, keep awake default on, DND default off. DND opt-in explains OS permission and scope; default applies across running focus and break including user pause until session ends (clear UX explanation). Never disable user's existing DND or bypass critical exceptions. If denied/revoked, timer continues; show unobtrusive status. iOS show manual Focus guidance, no fake toggle success. Do not request media or DND at launch. About/privacy, reset app settings (does not delete media), permission help.

- Phase 8 clarifications (`docs/NATIVE_FOCUS_MODE.md`):
  - DND uses one FocusFlow-owned session rule (Priority; alarms and media allowed; other categories follow the user's own settings). Android 8–9: manual guidance only.
  - The active-screen status shows "Do Not Disturb on" only when Android confirms it (Android 15+). On Android 10–14 they show "requested".
  - If the user turns the rule off, or revokes access, during a session, FocusFlow does not turn it back on for that session.
  - After cold recovery, Resume continues the timer without DND; DND returns with the next session.
  - If FocusFlow cannot confirm that its rule was removed, a warning with Try again / Open settings is shown, and a new session cannot start until it is resolved.
  - DND and keep-awake choices apply from the next session.
  - Optional boundary reminders are deferred (no notification permission requested).

## 8. Accessibility and nonfunctional criteria
Use Design_System.md; readable countdown from distance, 48dp touch targets, labels not color-only, screen reader phase announcements without per-second spam, reduced motion, 200% text-scale fallback. Theme changes should not rebuild audio/timer engines. No network needed for MVP. Target 60fps on documented reference Android device; performance thresholds in Testing.md are proposed release gates. Avoid unnecessary background battery use.

## 9. Acceptance / success definition
- AC01 presets/custom/repeat validation, totals and final break correct.
- AC02 focus→break→focus→completion automatic; pause/resume/stop/back deterministic, no duplicate start.
- AC03 five cue events per uninterrupted phase, no overlapping music; recovery never replays old cues.
- AC04 local library/playlist persists across restart, handles missing/corrupt audio/permission denial.
- AC05 all five themes render all screens, rotate safely, accessible at high text scale.
- AC06 DND only app-owned, cleaned after normal end and reconciled on next launch after abnormal end; no promise OS allows immediate cleanup after force-stop.
- AC07 timer works offline/no media/no DND; audio interruptions respected; foreground timing and performance measured on device.

See Testing.md for scenarios and Architecture.md for implementation contracts. Changes to these decisions require updating all relevant specs and tests.
