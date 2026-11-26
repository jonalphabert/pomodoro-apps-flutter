# FocusFlow — Phase 3 Implementation Report (Design System)

Date: 2026-11-26 · Status: **for review** (do not start Phase 4 until reviewed) · Roles performed by the primary agent (AGENTS.md): product-architect, flutter-implementer, ui-accessibility-reviewer, security-reviewer, qa-performance-tester. No specialist subagents were used.

## 1. Executive summary
The design system is implemented: semantic tokens as a Material 3 `ThemeExtension`, five free built-in themes in a central registry, typography/spacing/radius/motion tokens, a theme controller persisted through the existing settings repository (`settings.theme_id`), a working theme selection page, 20+ reusable components, an adaptive Active-screen skeleton with a display-only countdown, and a developer-only gallery. All local gates pass in Docker: format (0 changed), analyze (**No issues found**), **263/263 tests** (incl. 6 golden images), coverage 94.8 % excluding generated code, debug APK built. **Physical-device, TalkBack and performance verification are BLOCKED** (no phone connected), so Phase 3 is implementation-complete but not fully done.

## 2. Phase 2 prerequisite review
Verified by reading the code and re-running its tests (all 41 Phase 2 tests still pass, adapted where the UI changed).

| Prerequisite | Status | Evidence |
|---|---|---|
| Flutter project foundation | PASSED | Flutter 3.50.1 / Dart 3.14.0 in `focusflow-dev:flutter-3.50.1` |
| Docker development environment | PASSED | every command below ran via `docker compose run --rm -T dev` (Docker Desktop had to be started; 29.9.3) |
| Riverpod | PASSED | provider tests, `ProviderScope` composition root |
| go_router | PASSED | shell/route tests |
| Application bootstrap | PASSED (widget-level) | loading/error/retry tests; `bootstrap()` hooks still only exercised by the unrun integration test |
| Drift database | PASSED | 17 DB tests |
| Settings repository | PASSED | persistence tests + new serialisation tests |
| Navigation shell | PASSED | now the v0.2 floating nav (3 tabs) |
| Error handling / logging | PASSED | unchanged, tests pass |
| Local testing infrastructure | PASSED | `flutter_test`, in-memory/temp-file DB helpers |
| Physical device | BLOCKED | `adb devices -l` → empty; `flutter devices` → "No authorized devices detected" |
| On-device integration test | NOT TESTED | updated for the new Settings flow, compiles under analyze |

Reused: `settings.theme_id`, `SettingsRepository`/`SettingsController`, the Phase 2 colour tokens (moved, extended), router/shell, `AppFailure`, `AppLogger`. `DEVELOPMENT_ROADMAP.md` still does not exist; `TRACKER.md` was used for phase numbering.

## 3. Design and prototype audit
Sources: `Design_System.md`, `DESIGN_PROMPT.md`, prototype v0.2 (`README.md`, `Handoff.dc.html`, `Inventory.dc.html`, theme/shadow logic in `Main.dc.html`). The prototype was used as a visual reference only; no HTML/JS was ported and no WebView is used.

| # | Conflict / gap | Impact | Resolution |
|---|---|---|---|
| D1 | Phase 3 brief lists radii 8/12/16/24; CLAUDE.md (owner-approved v0.2) lists 8/12/16/20/24/28, cards 20, hero 28 | Card shape | Followed CLAUDE.md (persistent, owner-approved). Recorded in `Design_System.md` §3 |
| D2 | `divider` token, card/raised elevation, dashed disabled state are v0.2 proposals | Tokens | Implemented as approved in CLAUDE.md; recorded in `Design_System.md` §2–3 |
| D3 | Handoff "Primary CTA radius 16" vs prototype markup/README "pill buttons" (sticky Start radius 28 = h/2) | Button shape | Pill buttons (README + CLAUDE.md + markup agree) |
| D4 | Theme display names: prototype "High contrast light" vs brief table "High Contrast Light" | Labels | Brief table (explicit task spec) |
| D5 | Quick start card, Progress tab / 4-tab nav, history, stat cards, charts are v0.2 owner decisions not in PRD/Database_local/Testing | Scope | **Not implemented** (CLAUDE.md rule). Shell keeps 3 tabs |
| D6 | Prototype press feedback "scale 0.97" | Motion | Material ripple/overlay instead (less animation, same feedback). Deviation |
| D7 | Architecture §2 puts the theme registry in `features/themes`; app shell and theme feature both need it and core must not import features | Structure | Registry in `core/design/theme/`, controller + UI in `features/themes/`. Recorded in Architecture §6 |
| D8 | Phase 3 brief asks for externalised strings; the project has no localisation setup | i18n | Not introduced (would add `flutter_localizations` + `intl` and codegen without an approved language). Strings are English constants; recorded as debt |

## 4. Implemented scope
Done: design audit, semantic tokens, M3 integration, registry, five themes, theme controller + persistence + restore, typography, responsive foundation, shared components, feature visual components, theme selection page, accessibility support, motion tokens + reduced motion, developer gallery, local tests incl. goldens, documentation.
Out of scope and not done: timer engine/countdown execution, music scanning/playback, playlists, DND, background, orientation lock, purchases, backend, CI/CD (none exist, none created).

## 5. Files created and modified
Created (production):
- `lib/core/design/design_system.dart`, `contrast.dart`, `tokens/{color_tokens,dimens,typography,motion}.dart`, `theme/{theme_registry,app_theme_factory}.dart`, `layout/adaptive_layout.dart`
- `lib/features/themes/application/theme_controller.dart`, `presentation/{theme_selection_screen,theme_preview_card}.dart`
- `lib/shared/widgets/{app_button,app_card,app_text_field,app_number_stepper,app_settings_tile,app_state_views,app_dialog,dashed_border}.dart`
- `lib/features/pomodoro/presentation/widgets/{phase_visual,countdown_format,countdown_display,session_progress,preset_card,active_session_layout}.dart`
- `lib/features/music/presentation/widgets/music_widgets.dart`
- `lib/app/dev/component_gallery_screen.dart`

Created (tests): `test/helpers/design_harness.dart`, `test/core/design/{theme_registry_test,contrast_test}.dart`, `test/features/themes/{theme_controller_test,theme_selection_screen_test}.dart`, `test/shared/widgets/components_test.dart`, `test/features/pomodoro/countdown_display_test.dart`, `test/app/component_gallery_test.dart`, `test/goldens/design_system_golden_test.dart` + 6 PNGs, `dart_test.yaml` (declares the `golden` tag).

Modified: `lib/app/app.dart` (theme from controller, system-bar style, platform-brightness loading frame), `lib/app/router/{app_router,app_routes,app_shell}.dart` (theme route, dev route behind `!kReleaseMode`, floating nav), `lib/features/settings/domain/app_settings.dart` (theme fallback moved to the registry), `application/settings_controller.dart` (serialised changes), `presentation/settings_screen.dart` (v0.2 rows, Theme entry, dev section), `lib/shared/widgets/placeholder_view.dart` (tokens), `test/app/app_shell_test.dart`, `test/features/settings/settings_persistence_test.dart`, `integration_test/app_startup_test.dart`, `.gitignore` (golden failure diffs).
Deleted: `lib/core/design/app_theme.dart` (content moved into `tokens/` and `theme/`).
Docs: `Design_System.md` (divider row, radii, elevation, disabled, implementation status), `Architecture.md` §6, `Testing.md` §5 (golden policy, Phase 3 coverage), `Database_local.md` (no schema change), `README.md` (golden command), `TRACKER.md`, this report, `docs/DESIGN_SYSTEM_IMPLEMENTATION.md`.
No dependency was added; `pubspec.yaml`/`pubspec.lock` unchanged. Temporary helpers live in git-ignored `build/phase3/`.

## 6. Theme architecture
`FocusFlowTokens` (single colour source) → `buildThemeData` (ColorScheme + component themes) → `AppThemeDefinition.themeData` (cached once per theme) → `ThemeRegistry` (stable IDs, Light fallback). `ThemeController` applies immediately, persists via `SettingsController` → `SettingsRepository` → `settings.theme_id`, coalesces rapid selections, ignores stale failures, reverts on failure of the newest selection, flags unknown stored IDs. `FocusFlowApp` watches only `activeThemeProvider`; router, `ProviderScope` and database are not recreated (tested: route, tab and scroll position survive a switch). Details: `docs/DESIGN_SYSTEM_IMPLEMENTATION.md` §4–5.

Bug fixed along the way: `SettingsController.change` read a snapshot and saved the whole row, so two concurrent edits of different fields could overwrite each other. Changes are now queued (tests: concurrent theme + keep-awake + cycles; failure does not block the queue).

## 7. Component inventory
See `docs/DESIGN_SYSTEM_IMPLEMENTATION.md` §6. Shared: `AppButton`, `AppIconButton`, `AppCard`, `AppTextField`, `AppNumberStepper`, `AppSectionHeader`, `AppSettingsGroup`, `AppSettingsTile(.toggle)`, `showAppSheet`/`AppDialogContent`, `AppEmptyState`, `AppErrorState`, `AppLoadingState`, `AppProgressIndicator`, `DashedBorderPainter`. Feature visuals: `CountdownDisplay`, `PhaseChip`, `SessionBar`, `CycleMarkers`, `PresetCard`, `ActiveSessionLayout`, `DeskClockPlate`, `SessionControls`, `ArtworkPlaceholder`, `TrackRow`, `MiniPlayerBar`, `PlaybackControls`, `CompactMusicStatus`, `ThemePreviewCard`. All are display-only with callbacks; none starts a timer, reads media or touches the database.

## 8. Database changes
None. Schema v1 unchanged; no migration; `settings.theme_id` stores the stable ID; built-in definitions are not stored in SQLite.

## 9. Accessibility validation (automated, widget level)
| Check | Result | Test |
|---|---|---|
| Tap targets ≥48dp (`androidTapTargetGuideline`) on the theme page, all five themes | PASS | `theme_selection_screen_test.dart` |
| Labelled tap targets (`labeledTapTargetGuideline`) | PASS | same + `components_test.dart` |
| Rendered text contrast (`textContrastGuideline`) on the theme page, all five themes | PASS | same |
| Theme cards: one node, checked state, mutually exclusive group | PASS | `theme_selection_screen_test.dart`, `components_test.dart` |
| Disabled button: not enabled, reason in hint and visible | PASS | `components_test.dart` |
| Loading button: taps ignored, "In progress" value | PASS | same |
| Switch rows: one toggled node labelled by the title; row toggles | PASS | same |
| Countdown: queryable label incl. paused, not text-scaled, reserved warning slot | PASS | `countdown_display_test.dart` |
| 200% text: theme page at 320×568 and 844×390, gallery at 320×568, Active layout at 640×360 — no overflow | PASS (after fixes, see §16) | several |
| Active layout at all 7 reference viewports, controls reachable, no nav | PASS | `countdown_display_test.dart` |
| Reduced motion: durations zero; dialog fully shown on first frame; route transitions disabled | PASS | `theme_registry_test.dart`, `components_test.dart` |
| TalkBack / Switch Access / keyboard on device | **NOT TESTED** (no device) | — |

## 10. Contrast validation
WCAG 2.x formula (`lib/core/design/contrast.dart`), asserted in `test/core/design/contrast_test.dart` for 24 pairs × 5 themes plus HC 7:1 and disabled ≥5.5:1. **All pass; no token correction was needed.** Actual ratios (generated from the tokens):

| Pair | Min | Light | Dark | HC Light | HC Dark | Pastel |
|---|---|---|---|---|---|---|
| textPrimary / background | 4.5 | 13.66 | 16.34 | 18.88 | 21.00 | 11.84 |
| textPrimary / surfaceAlt | 4.5 | 12.75 | 11.77 | 16.87 | 16.29 | 10.69 |
| textSecondary / surfaceAlt (disabled text) | 4.5 | 5.81 | 7.64 | 13.17 | 13.30 | 5.57 |
| onPrimary / primary | 4.5 | 7.48 | 9.56 | 10.02 | 17.72 | 7.27 |
| primary / surface | 4.5 | 7.48 | 10.13 | 10.02 | 16.06 | 7.00 |
| primary / surfaceAlt (nav selected) | 4.5 | 6.50 | 8.31 | 8.95 | 13.75 | 5.95 |
| focus / background | 3.0 | 6.96 | 11.53 | 10.02 | 17.72 | 6.59 |
| break / background | 3.0 | 6.61 | 11.88 | 10.72 | 13.16 | 6.42 |
| warning / background | 4.5 | 6.22 | 12.91 | 9.78 | 15.45 | 6.18 |
| warning / surfaceAlt (bar) | 3.0 | 5.80 | 9.30 | 8.74 | 11.99 | 5.58 |
| error / surface | 4.5 | 7.18 | 9.51 | 10.51 | 9.57 | 6.84 |
| outline / surface | 3.0 | 3.78 | 5.12 | 12.63 | 15.53 | 3.96 |
| outline / surfaceAlt | 3.0 | 3.29 | 4.20 | 11.29 | 13.30 | 3.36 |
| focusRing / background | 3.0 | 13.66 | 16.34 | 18.88 | 21.00 | 11.84 |

Closest to the limit: `outline` on `surfaceAlt` in Light (3.29) and Pastel (3.36): borders on tinted panels pass only just; keep control borders on `surface` (prototype guidance).

## 11. Automated test results
`docker compose run --rm -T dev flutter test --coverage` → `00:14 +263: All tests passed!` (exit 0). Phase 2 had 41 tests; Phase 3 adds 222 (the contrast suite alone generates ~130 cases).

| Suite | Covers |
|---|---|
| `core/design/theme_registry_test.dart` | IDs/order/uniqueness/names, default, fallback, brightness/HC flags, palette spot checks, HC outlines/no shadows, copyWith/lerp, cached ThemeData + extension, ColorScheme mapping, type scale, system-bar style, spacing/radius/motion, reduced motion, padding, active modes |
| `core/design/contrast_test.dart` | formula; 24 pairs × 5 themes; on-error/on-tertiary; HC 7:1; disabled ≥5.5:1 |
| `features/themes/theme_controller_test.dart` | load before/after settings, unknown ID flag (not rewritten), immediate apply then persist, invalid ID rejected, rapid selections coalesce, failure revert, stale failure ignored, no clobbering other settings, restart restore on a file DB |
| `features/themes/theme_selection_screen_test.dart` | five free themes, checked semantics, tap applies + persists, scroll/route preserved, failure snackbar, unknown-ID notice, 200% text (2 viewports), a11y guidelines × 5 themes |
| `shared/widgets/components_test.dart` | button enabled/disabled/loading/focus ring/destructive, icon button label, stepper bounds/input/error, text field, card semantics + HC, settings toggle, sheet portrait/landscape/reduced motion, state views |
| `features/pomodoro/countdown_display_test.dart` | MM:SS/H:MM:SS, rounding/negative, template, description, label, size stability/clamp/shrink, no text scaling, reserved slot, phase chip, session bar math, layout × 7 viewports, 200% landscape, split |
| `app/component_gallery_test.dart` | all sections × 5 themes, 320 wide at 200%, preview theme is local |
| `app/app_shell_test.dart` (updated) | + theme flow keeps the tab; dev route absent when disabled |
| `features/settings/settings_persistence_test.dart` (updated) | + serialised concurrent changes, failure does not block |
| `goldens/design_system_golden_test.dart` | 6 images: theme previews, countdown × 5 themes, buttons (light, HC dark), Active landscape dark warning, compact portrait light |

Goldens were generated once in the container (`flutter test --update-goldens test/goldens`, exit 0), inspected visually, then compared in the full run. They use the `flutter_test` font (box glyphs) and `debugDisableShadows`, so they check layout/colour, not real typography or shadow softness.
Coverage (lcov, excluding `*.g.dart`): **94.8 % (1914/2019)**. Lowest: `app_config.dart` 33 %, `providers.dart` 50 %, `app_database.dart` 73 % (on-device paths, unchanged from Phase 2), `app_settings.dart` 73 % (copyWith branches), `dashed_border.dart` 74 % (`shouldRepaint`).

## 12. Static analysis
`dart format --output=none --set-exit-if-changed lib test integration_test` → `Formatted 63 files (0 changed)`, exit 0. `flutter analyze` → **No issues found!**, exit 0. No lint suppressions were added. Issues found and fixed in code during the phase: undefined token getter, two unnecessary `!`, missing `const`, directive order, two missing braces.

## 13. APK build
`flutter build apk --debug` → `✓ Built build/app/outputs/flutter-apk/app-debug.apk` (Gradle 100.5 s), exit 0, 201,325,255 bytes, sha256 `81ca55e47056179a62a671d87dbddbf7eb0a4fb658bbec240a2899aad93b4a08`. `aapt2`: package `dev.focusflow.focusflow`, versionName 0.1.0, targetSdk 36, label FocusFlow. Permissions: `INTERNET` (debug tooling manifest) and AndroidX `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` — identical to Phase 2; **no new permission**.

## 14. Physical-device verification
**BLOCKED.** No phone was connected (`adb devices -l` empty). Not verified: theme switching and restart on device, portrait/landscape rendering with real Roboto, system status/navigation bar contrast, touch targets by hand, TalkBack order/announcements, real text scaling, scrolling/animation smoothness.

## 15. Performance
**NOT MEASURED** (no device; profiling in Docker/debug is not meaningful). No 60 fps claim is made. Design measures taken: ThemeData built once per theme and cached; instant theme swap (one rebuild, no per-frame ThemeData lerp); narrow selectors (`activeThemeProvider`, `storedThemeIdProvider`, `settingsControllerProvider.select`); countdown size depends only on constraints and format, so a future tick rebuilds only the countdown subtree; painters repaint only on input changes; no animation controllers, loops, blur or saveLayer; gallery uses a lazy `ListView.builder`; theme previews are plain boxes (no nested app/Navigator). Device protocol: profile build, DevTools frame chart while switching all five themes, scrolling the gallery and opening sheets (Testing.md §4).

## 16. Deviations and fixes found by testing
- D1–D8 in §3.
- Theme cards in a fixed-extent grid overflowed by 30 px when labels wrapped (large text / narrow tiles) → content-sized `Wrap`.
- Active landscape layout overflowed by 111 px at 640×360 with 200 % text → side-column layout (scrollable, controls pinned to the bottom) when text scale > 1.3 or height < 300.
- Button `value`/`hint`/`enabled` and switch-row `toggled` were on separate semantics nodes → merged into one node.
- Theme registry IDs moved from the settings domain to the registry; the settings domain stores the raw string only.

## 17. Technical debt
1. No localisation framework; strings are English constants (Design_System expects externalised strings for Indonesian).
2. `CountdownDisplay` sizing uses an em-width estimate + `FittedBox`; verify against real Roboto on device.
3. Goldens depend on the container renderer; regenerate only in Docker.
4. Profile builds include the dev gallery (useful for profiling); release excludes it.
5. Phase 2 debts remain: debug-key release signing, release manifest diff, missing `DEVELOPMENT_ROADMAP.md`, repo not under git, `--no-metrics` not configured.
6. v0.2 scope (Quick start, Progress/history, app shortcut) still needs PRD/Database_local/Testing updates before UI work.

## 18. Definition of Done
Theme system
- [x] Five built-in themes · [x] Stable IDs · [x] Centralised lookup · [x] Switching works across the shell (widget tests) · [x] Persists after restart (file-DB test; **device restart not verified**) · [x] Safe fallback · [x] No services recreated · [x] All free

Design tokens
- [x] Colours follow approved tokens · [x] Typography hierarchy · [x] Spacing/geometry consistent · [x] Motion centralised · [x] No hardcoded palette in feature widgets

Components
- [x] Required components · [x] Interaction states · [x] MM:SS and H:MM:SS · [x] Countdown owns no timer logic · [x] Previews start no engines · [x] Semantics (widget-level)

Responsive design
- [x] Small portrait (widget tests) · [x] Standard portrait · [x] Landscape · [x] Safe area handled in layout (**device insets not verified**) · [x] Large text keeps essential controls (widget tests)

Accessibility
- [x] Contrast validated · [x] Touch targets (guideline tests) · [x] Reduced motion · [ ] **Screen reader verified on device — NOT TESTED** (semantics tree verified in widget tests) · [x] States not colour-only

Quality
- [x] Unit tests · [x] Widget tests · [x] Golden tests · [x] Static analysis · [x] Debug APK · [x] Performance status documented (not measured) · [x] No new permissions · [x] No premature business logic

Documentation
- [x] Component catalogue · [x] Theme extension workflow · [x] Deviations recorded · [x] This report · [x] Blockers documented

**Phase 3 status: implementation complete, NOT fully done** — device, TalkBack and performance verification remain open.

## 19. Recommended next phase
1. Owner review of this report and of deviations D1–D8.
2. Close the device gap: pair a phone, run `flutter run` and `flutter test integration_test -d <id>`, check all five themes with TalkBack and 200 % text, profile theme switching and gallery scrolling.
3. Decide on the v0.2 scope items (Quick start, Progress/history) and update PRD/Database_local/Testing before they are built.
4. Then Phase 4 — Pomodoro Core Engine (pure Dart state machine + session controller feeding `CountdownDisplay`, `SessionBar`, `ActiveSessionLayout`).
