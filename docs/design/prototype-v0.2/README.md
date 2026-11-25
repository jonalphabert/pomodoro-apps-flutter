# FocusFlow design baseline — prototype v0.2

Status: design baseline approved by the product owner on 2026-11-25 as the visual reference for the Flutter app.
Live canvas (private until shared): https://claude.ai/artifact/A3q16Xw8ZMCZtLspY6wa8R

These files are a snapshot of the Claude Design canvas. They are reference material, not production code. Implement the app in Flutter using the semantic tokens from `Design_System.md`; do not port this HTML.

## Files

| File | Content |
|---|---|
| `Main.dc.html` | Interactive prototype of every route: Focus home with Quick start, setup, active landscape timer (+ portrait fallback and large split layout), completion, Progress, Music library, Playlist detail, Full player, Settings, all sheets. Includes a grey "simulation controls" panel that is **not** app UI. |
| `Themes.dc.html` | The five themes (`light`, `dark`, `high_contrast_light`, `high_contrast_dark`, `pastel`) on the home, active warning state and activity map. |
| `Handoff.dc.html` | Flutter handoff: colour token table with getters, live WCAG contrast check, type, spacing, radii, elevation, motion, component catalogue with states and semantics labels, layout rules, engine contracts the UI relies on. |
| `Inventory.dc.html` | Navigation/session state map, screen-state inventory (with how to reach each state in the prototype), QA checklist, simulated capabilities, assumptions. |
| `canvas.json` | Canvas index (artboard positions/sizes). |

**Viewing:** `.dc.html` files need the Design canvas runtime (`support.js`), so they won't render correctly when opened directly from disk. Open the live canvas link above (or re-import these files into a Design canvas). Plain text is readable in any editor; `Main.dc.html` contains the full interaction logic in its `<script type="text/x-dc">` block.

## What the baseline fixes visually

- **Colours:** unchanged from `Design_System.md`. All required text and control pairs pass WCAG (calculated in `Handoff.dc.html`). The lowest is `outline` on `surfaceAlt` in Light/Pastel at ≈3.3:1, so keep control borders on `surface`.
- **Proposed token `divider`:** decorative separators only (Light `#DCE1D9`, Dark `#2F3B33`, Pastel `#E8D9EA`, HC = `outline`).
- **Shape:** radii 8/12/16/20/24/28; cards 20, Quick start card 28; pill buttons (radius = height/2).
- **Elevation:** card `0 1 2 /5% + 0 4 14 /5%`, raised `0 2 4 /5% + 0 12 32 /10%`. Dark uses no card shadow. High-contrast themes use no shadows, only 2dp outlines.
- **Key components:** Quick start card, 3-up preset cards, cycle markers + to-scale session bar, raised "desk clock" plate, floating 4-tab nav, stat cards, focus bar chart, 12-week activity map, icon-tile settings rows.
- **Countdown:** tabular figures, sized to fit the safe area (64–160), not text-scaled. Warning label sits in a reserved slot so the layout never jumps.

## Owner decisions in v0.2 that the specs do not yet reflect

The documents below still describe v0.1 and must be updated before implementing these features (per `CLAUDE.md`: PRD for behaviour, Database_local for schema, Testing for verification).

| Decision | Conflicts with | Needed update |
|---|---|---|
| On-device session history + statistics are **MVP** (Progress tab, "Save session history" toggle, Clear history) | `PRD.md` P-12 lists history/statistics as *Later*; `PRD.md` §4 says "Do not persist analytics/history unless separately implemented" | Move to a new Must/Should requirement with acceptance criteria; define what counts (proposed: completed focus blocks + partial current block, saved on completion or stop, sessions < 1 min ignored) |
| History needs persistence | `Database_local.md` §(line ~89): "No session history … tables until corresponding PRD exists" | Design a `session_history` table (or equivalent) + migration and snapshot tests. **No schema was invented here.** |
| Bottom nav has 4 tabs (Focus / Progress / Music / Settings) | `Design_System.md` §5: "bottom nav Focus / Music / Settings" | Update shell layout |
| Quick start card on app open; OS app shortcut / iOS Quick Action "Start last focus" | Not in PRD | Add requirement; shortcut must respect idempotent Start and immutable snapshot |
| Card radius 20 (was 16), new elevation + `divider` tokens | `Design_System.md` §2–3 | Record token changes |
| New test scenarios (history save/clear/off, Quick start, chart/map rendering at 200% text) | `Testing.md` | Add test IDs |

## Simulated in the prototype (not proof of platform behaviour)

MediaStore scan, permission dialogs, iOS document picker, DND access/state, orientation lock, audio playback, background execution, process death, headset/media-key events and haptics are simulated, and labelled that way. The cue beep is a Web Audio sine tone. Nothing persists across a page reload. No performance or timing accuracy is claimed; verify on a physical Android device.
