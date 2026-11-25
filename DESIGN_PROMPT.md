# DESIGN PROMPT — FocusFlow interactive mobile prototype

Copy everything below into Claude Design (or another design/prototyping agent). Attach `PRD.md` and `Design_System.md` if possible; this prompt is standalone for visual and interaction work. Do not build the production Flutter app at this stage.

---

## Role and objective
Act as a senior mobile product designer, interaction designer and accessibility specialist. Design and deliver a high-fidelity **interactive, navigable mobile app prototype** for FocusFlow (working title), an offline Pomodoro timer + local MP3 player. Prioritize the two core experiences: frictionless portrait session setup and a distraction-free landscape desk clock. Music and settings should feel part of one product, not stitched-together apps. The aesthetic is calm, modern, tactile and quietly premium, with thoughtful hierarchy, restrained transitions and accessible contrast. No generic SaaS dashboard, unnecessary onboarding, social features, ads, login, or streaming UI.

If the design tool supports executable preview, build actual interactive routes, working state, theme switching and simulated countdown; not just static mockups. Use its available prototyping stack, not production Flutter unless explicitly asked. Do not pretend browser prototype can scan phone files, change system DND, lock OS orientation, play real device music or deliver background notifications: simulate and label these behaviors. Use local mock data, no external music, API or network. If preview cannot force landscape, render the active view in a landscape device frame with responsive fallback; support both portrait and landscape preview dimensions. Do not add functionality beyond specification.

## User journey and screens
1. **Focus Setup (portrait, default 390×844 design frame)**: short welcome/header, cards Classic 25+5 and Deep Focus 50+10, Custom (work/break integer minutes), repeats stepper default 4 (1–20), total focus and planned duration, optional playlist picker (None default), DND off and screen awake on status/toggles, prominent bottom Start focus CTA. Work bounds 1–180, break 1–60. Default Classic, 4 cycles = 120 minutes including final break, 100 focus minutes. Allow direct validation, disabled CTA for invalid custom. No countdown animation on setup. Bottom nav Focus/Music/Settings; mini-player only when loaded.
2. **Active Focus (landscape, 844×390)**: Start immediately shows landscape scene, first work phase. Huge tabular numerals, phase label, understated progress, cycle X of N, next phase, controls pause/resume and stop; small track status only. No bottom nav, no settings or library. Focus mode should read easily at a distance. Include both landscape directions conceptually, portrait fallback with controls visible. At 5s before end, visually show `Break in 5s`, etc.; music pauses first and cue wins. Represent beep with optional original synthetic sound on user interaction if available; visual cue always. Focus→Break at zero, automatically; break→next focus after break. Final break included; completion sheet shows completed cycles and return to setup. Stop opens confirmation, cancel keeps running. Pause freezes timer. For demonstration add clearly labelled prototype-only controls `Jump to last 6 seconds` / `Advance phase` outside production device frame; no test controls in production UI. Countdown based on timestamps, do not run multiple timers.
3. **Music Library (portrait)**: Songs and Playlists tabs, scan/import action, searchable music rows with title, artist and duration, artwork placeholder, sort and empty/loading/permission denied/partial/missing-file states. Mock permission prompt is labelled simulation and not a fake system dialog. Use e.g. `Morning Light`, `Quiet Hours`, `After the Rain` as fictional local tracks, no copyrighted artwork/audio. Playlist list includes `Deep Work`, `Calm Morning`, plus create action. No cloud upload.
4. **Playlist Detail (portrait)**: playlist name, count, duration, play button, add tracks, reorder (drag and accessible move controls), remove, rename, delete confirmation (does not delete original file). Empty playlist state. Setup playlist selector reflects mock changes. Use simple single-select for focus playlist, optional shuffle.
5. **Full Music Player (portrait)**: simple artwork placeholder, track title/artist, interactive seek/elapsed/total, prev, play/pause, next, shuffle, repeat off/all/one, queue sheet. Mini-player appears on portrait shell when loaded and opens full player. Simulate playback status, no need for actual tracks. On starting Pomodoro, focus session takes ownership; music plays only in focus outside warning, remains paused in break, resumes allowed position at next focus, stops on completion. Standalone does not auto-resume. Block playback via player while session active. Show user-facing unavailable/error states.
6. **Settings (portrait)**: 5 theme previews with selection, music/cue volume controls, cue toggle, optional haptic, keep awake, DND toggle + permission/capability status (Android supported with access, iOS manual Focus). Include privacy/about and reset confirmation. Theme switches update all routes including landscape; do not reset timer or mock playback.

## Visual system
Use semantic tokens; values listed in order Light / Dark / HC Light / HC Dark / Pastel:

| Token | Light | Dark | HC Light | HC Dark | Pastel |
|---|---|---|---|---|---|
| background | #F7F7F3 | #121612 | #FFFFFF | #000000 | #F8F2F8 |
| surface | #FFFFFF | #1C231E | #FFFFFF | #101010 | #FFF9FD |
| surfaceAlt | #EDF0EA | #27332B | #F2F2F2 | #202020 | #F0E5F2 |
| textPrimary | #202B23 | #EDF4EE | #111111 | #FFFFFF | #392C40 |
| textSecondary | #506054 | #BAC9BD | #282828 | #E8E8E8 | #66556E |
| primary | #365D45 | #B0D7B7 | #004D2B | #A8FFBF | #654A88 |
| onPrimary | #FFFFFF | #172A1D | #FFFFFF | #000000 | #FFFFFF |
| outline | #78877B | #83968A | #333333 | #E8E8E8 | #8B7693 |
| focus | #365D45 | #B0D7B7 | #004D2B | #A8FFBF | #654A88 |
| break | #345A87 | #B2D3FF | #003C80 | #96D4FF | #365C7A |
| warning | #855000 | #FFD28A | #6C3500 | #FFDA60 | #815000 |
| error | #A12C34 | #FFB4B5 | #850000 | #FF9D9D | #A12C43 |

Theme IDs: light, dark, high_contrast_light, high_contrast_dark, pastel. All free at MVP. Future premium theme extensibility is a handoff note, not a checkout design. Use system sans, display digits tabular and responsive 64–160sp, page title 28/34, heading 20/26, body 16/24, labels 14/20. Grid spacing 4/8/12/16/20/24/32/40/48, card radius 16, min hit area 48×48dp. Screen padding 20 portrait/24 landscape, adapt compact widths. Distinguish states via labels/icons, not color alone; normal text contrast 4.5:1, large text and non-text controls 3:1, high contrast primary text target 7:1. Verify actual color pairs, propose corrected tokens if needed. Safe areas, keyboard focus, reduced motion and 200% text zoom/scale. High contrast must visibly differ from ordinary dark/light, not just palette tweak.

## Interaction and motion
Use 100–150ms press feedback, 180–240ms route transition, ≤300ms sheet. No large decorative particles, excessive glass/blur, flashing or animation on every tick. Stable timer width. Smooth phase crossfade and visible warning, no motion overload. Preserve selected preset, playlist, theme and simulated player state when navigating. Include accessible focus states, disabled controls, empty/error/loading states, and confirmation sheets. Provide responsive previews 320–430px portrait, 640–950px landscape, plus large-screen adaptive sample. Test small layout and text expansion. Use real functional state rather than hardcoded buttons; every visible primary action has a meaningful interaction or documented prototype limit.

## Deliverables and review
- Interactive prototype with all routes above; ready-to-open preview or tool's native shareable artifact if supported.
- Screen/state inventory (default, custom/invalid, running focus, warning, break, paused, completed, confirmation, denied/empty, music player, all five themes).
- Component and design token handoff to Flutter (semantic color names, dimensions, typography, motion, layout constraints, accessibility labels, state variants).
- Explain any assumption, deviation or simulated OS capability; do not claim production permissions, audio, performance or native rotation are working.
- Verify journey Start→Focus→Warning→Break→Focus→Complete, playlist creation/selection, theme switching, pause/stop and player controls. Provide a concise QA checklist and any limitations. Prioritize coherent product design and actual interactions over decoration. If tool can generate only static screens, disclose and deliver annotated state/navigation map rather than calling it interactive.
