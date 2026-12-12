# Design System — FocusFlow

## 1. Direction
Calm, modern, tactile and quietly premium; desk-clock meets minimal music player. Content-first, generous spacing, clear hierarchy, restrained motion. No mandatory illustration, glassmorphism, noisy gradients or decorative particles. Product UI language: English for MVP, strings externalized for Indonesian later. Working name FocusFlow. Native Material 3 semantics with custom ThemeExtension tokens; no theme-specific screen forks.

## 2. Semantic color tokens
All values sRGB hex, proposed baseline. Validate actual adjacent combinations with contrast checker; do not assume every combination passes. `onPrimary` is only for primary fill; phase color on background only, not body text. If surface contrast fails, adjust tokens and record change.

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
| divider (v0.2, decorative only) | #DCE1D9 | #2F3B33 | = outline | = outline | #E8D9EA |

Focus and break distinguish with text/icon as well as hue. Warning changes outline/label or progress color, not flashing full screen. Disabled uses explicit contrast-checked text/outline, not opacity alone. HC variants use 2dp outlines, strong focus ring and no subtle shadow as sole boundary. All 5 themes free. Registry IDs: `light`, `dark`, `high_contrast_light`, `high_contrast_dark`, `pastel`. Default light. Future theme cards support locked preview but not fake purchase; MVP show no store.

## 3. Typography / geometry
Use system sans (Android Roboto, iOS system) initially to avoid font weight and load issues. Timer tabular figures (`FontFeature.tabularFigures`) with fixed baseline and no width jump. Sizes sp: display timer responsive 64–160 (fit available safe area, support H:MM:SS), page title 28/34 semibold, heading 20/26 semibold, body 16/24, label 14/20 medium, caption 12/18 (not for critical status). Honor OS text scaling, wrap controls, scroll portrait fallback. Avoid truncating essential labels. Spacing tokens 4,8,12,16,20,24,32,40,48. Default screen padding 20; landscape 24; compact 16. Radii 8/12/16/20/24/28 (v0.2: cards 20, hero/desk-clock plate/floating nav 28; buttons are pills, radius = height/2; fields and step buttons 12). Touch target >=48×48dp, not just visual icon. Icon sizes 20/24. Subtle elevation only where needed, high contrast uses outlines. Elevation (v0.2): card `0 1 2 /5% + 0 4 14 /5%` (tint rgb 20,30,20), raised `0 2 4 /5% + 0 12 32 /10%`; dark: no card shadow, raised `0 10 30 black/45%`; high contrast: no shadows, 2dp outline. Disabled state (v0.2): surfaceAlt fill, textSecondary text, 2dp dashed outline and a visible reason, never opacity alone.

## 4. Components / states
- Preset card: title, durations, selected radio/check indicator, keyboard/accessibility state; custom expands validated fields.
- Number stepper: minus/value/plus, disabled bounds, numeric editor for direct input, errors below.
- Primary CTA: Start focus / Resume, loading lock, disabled explanation. Secondary outlined action, destructive Stop confirmation.
- Phase label: Focus / Break / Complete with icon and next phase; compact cycle dots optionally only up to 8, numeric count always.
- Countdown: centered large numerals, linear progress track, phase context, stable controls; at 5s use visible label `Break in 5s`, `Focus in 5s`, or `Complete in 5s`.
- Music rows: 48dp min, thumbnail placeholder, title/artist/duration, overflow action; accessible reorder via buttons as alternative drag. Mini-player has title, pause/play and open player, no nested gesture conflicts.
- Full player: artwork placeholder, title/artist, seek slider with elapsed/total, prev/play/next, shuffle/repeat, queue sheet. Error/status banner rather than modal for unavailable track.
- Theme preview card: miniature portrait + landscape sample, selected check, label, contrast indicator where applicable. Permission card with explanation and retry/settings, never a fake system dialog.
- Each interactive component: default, pressed, focused, selected, disabled, loading, error where relevant. Screen empty states actionable; preserve scrolling position.

## 5. Screen layout
Portrait shell: bottom nav Focus / Music / Settings; optional mini-player above nav. Setup: header and short supportive copy, preset cards, custom duration if selected, repeat stepper, total duration summary, playlist selector, DND/awake status, sticky Start within safe area. Music Library: header + Scan/Import, search, Songs/Playlists tabs, list and empty/loading/denied states. Playlist Detail: title, count/duration, play, add/reorder/remove, delete confirmation. Full Player: portrait pushed route, close/back. Settings: themes preview, music/cue volume, cues/haptic, awake, DND and permission status, reset/about.

Landscape Active: no bottom nav, safe area, phase label top, countdown dominant center, progress and cycle/next, pause/resume + stop below, small music indicator only. On wide screen may split countdown and controls, but never overwhelm clock. Portrait fallback when OS prevents rotation: stack vertically and keep controls visible/scrollable. Completion sheet with completed cycles and Return to setup. Stop confirmation clearly labels action and impact.

## 6. Motion and accessibility
Motion tokens: 100–150ms press, 180–240ms transitions, <=300ms sheet; ease-out entry, ease-in exit. Phase crossfade only, no moving digits or animation every tick, no animation competing with cue. Reduced motion uses instant state changes. No flashing; screen reader announces phase and completion once, not every second; manual accessible time label remains queryable. Contrast normal text >=4.5:1, large >=3:1, controls/focus indicators >=3:1 against adjacent colors; high contrast aim >=7:1 for primary text. Test actual states, color-blind and text 200%, dark/light system bars, orientation changes. Avoid clipped text and controls under notch/system navigation. All screen controls must have accessible names and predictable focus traversal.

## Implementation status (Phase 3)
Implemented in Flutter (see `docs/DESIGN_SYSTEM_IMPLEMENTATION.md`, `docs/PHASE_03_IMPLEMENTATION_REPORT.md`): all tokens above as `FocusFlowTokens` (`ThemeExtension`) + Material 3 `ColorScheme`/component themes, five registry themes, typography, spacing/radius/motion tokens, theme selection page, shared components and a developer-only gallery. The v0.2 token changes recorded in §2–3 (`divider`, radii 20/28, elevation, disabled state) were owner-approved on 2026-11-25 (CLAUDE.md design baseline). Every pair the UI uses was checked with the WCAG formula in tests for all five themes; no colour value needed correction. Not yet implemented because the specs do not cover them: Quick start card, Progress tab/4-tab nav, session history UI.

## Implementation status (Phase 4)
Setup (3-up preset cards, custom steppers with inline errors, repeats, total/focus summary, truthful "Timer only" note instead of playlist/DND/awake controls, sticky pill Start with loading/disabled reason), Active (desk-clock plate, phase chip as live region, countdown with reserved warning slot, to-scale session bar, cycle markers, Pause/Resume + Stop), Stop confirmation (sheet in portrait, centred dialog in landscape), Recovery and Completion views are built from the Phase 3 components and tokens; no new tokens. Recovery and Completion are portrait-preferred full views rather than sheets over the clock. Widget tests assert tap targets, labels and text contrast for setup in all five themes, and no overflow at 200 % text on 320×568, 640×360, 844×390, 390×844 and 1280×800. Quick start card and the Progress tab remain out of scope (spec gap).

## Implementation status (Phase 5)
These screens are built only from existing tokens and components; no new tokens:
- **Music Library:** header with Refresh and Import, live-region notices (scanning with Cancel, access off with Try again / Open settings / Import, scan and import results), first-use explanation, a Songs / Playlists segmented control, search with clear, a lazy song list, and an unavailable banner.
- **Playlist detail:** Add songs / Rename / Delete; drag handles plus Move up / Move down / Remove buttons, so drag is optional.
- **Add songs picker**, and the **name, add-to-playlist and delete sheets.** Sheets appear in portrait; in landscape they become a centred dialog of at most 460 dp.
- **Focus music tile on Setup.** It replaces the Phase 4 "Timer only" note and still says playback, cues and DND come later.

In Phase 5, song rows had no play action. Their semantics do not promise playback, and they announce unknown length and the reason a song is unavailable. Widget tests cover all five themes at 200 % text on 320×568, with Android tap-target and labelled-target guidelines.

## Implementation status (Phase 6)
Standalone player screens (`docs/MUSIC_PLAYER.md` §9). One new shared component; no new tokens:
- **`AppPercentSlider`** (`lib/shared/widgets/`): a labelled 0–100 % slider. It previews while dragging and commits on release, and its semantics read "<label> N%". It is used for Music volume in Settings ("Sound") and on the player.
- **Full player (`/player`):**
  - header with Close / Now playing / source label / Open queue;
  - placeholder artwork tile (radius 28, no artwork pipeline); issue banner as a live region;
  - seek bar with a local drag preview, disabled for unknown duration;
  - Previous / Play-Pause / Next; Shuffle and Repeat pills whose state is in the label;
  - volume; "Stop and clear queue".
  - Landscape uses two columns, and there is an empty state.
- **Mini-player:** the existing `MiniPlayerBar` gained a status line, a Next button ("Next track") and a thin progress line excluded from semantics. It sits above the floating nav bar in the shell's bottom column and is shown only while a standalone queue exists.
- **Queue sheet:** a lazy list in effective order with the current entry marked. It is a sheet in portrait and a centred dialog (≤ 460 dp) in landscape.
- **Playlist detail:** a primary Play button (disabled with a reason when empty); "Add songs" became secondary; member rows play on tap.
- Widget tests cover five themes at 200 % text with tap-target and labelled-target guidelines, plus landscape. TalkBack is not tested on a device.

## 7. Deliverables
Design prototype must map all tokens to semantic names, show five themes across main screens, responsive layouts and interaction states. Handoff includes component catalog, token table, navigation and state map. Implement visual choices only after reviewing against PRD; no new features via visual design alone.

**Phase 7 note:** the active-screen music line (`SessionMusicLine`) and Settings → Sound ("Countdown cue" switch, "Cue volume" slider) use existing components only: `CompactMusicStatus`, a secondary `AppButton`, `AppSettingsTile.toggle` and `AppPercentSlider`. No new tokens were added. The wording follows prototype v0.2 (`Main.dc.html`). A disabled "Music off" button carries the accessible name "Music unavailable during break, cue or pause".

**Phase 8 note:** Settings → "Focus mode" (`FocusModeSettingsSection`) uses existing components only: `AppSettingsTile.toggle`, a chevron tile, `showAppSheet` and `AppButton`. The cleanup warning is a bordered surface using the existing `warning` token. Active-screen badges ("Do Not Disturb on", "Do Not Disturb requested", "Screen stays on", and others) are caption text in the session status slot. No new tokens were added. The wording follows prototype v0.2 (`dndStatus`, `dndSheet`, badges).
