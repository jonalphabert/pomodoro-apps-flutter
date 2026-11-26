# FocusFlow Design System — Implementation Guide

Status: implemented in Phase 3 (2026-11-26). Canonical specs remain `Design_System.md` (tokens, components, accessibility) and the prototype in `docs/design/prototype-v0.2/` (visual reference). This guide explains how the Flutter code implements them and how to use it.

## 1. Architecture

```text
lib/core/design/                    pure visual system; imports no feature
  design_system.dart                one import for everything below
  tokens/color_tokens.dart          FocusFlowTokens (ThemeExtension) + AppShadows
  tokens/dimens.dart                AppSpacing, AppRadius, AppSizes
  tokens/typography.dart            AppTypography + AppTextStyles (semantic names)
  tokens/motion.dart                AppMotion (durations, curves, reduced motion)
  theme/theme_registry.dart         ThemeIds, AppThemeDefinition, ThemeRegistry (5 themes)
  theme/app_theme_factory.dart      buildThemeData(tokens) → Material 3 ThemeData
  layout/adaptive_layout.dart       AppBreakpoints, AppLayout, AppContentWidth
  contrast.dart                     WCAG contrast ratio
lib/features/themes/
  application/theme_controller.dart ThemeController, activeThemeProvider
  presentation/                     ThemeSelectionScreen, ThemePreviewCard
lib/shared/widgets/                 cross-feature components (AppButton, AppCard, …)
lib/features/pomodoro/presentation/widgets/  countdown, phase chip, session bar, preset card, Active layout
lib/features/music/presentation/widgets/     track row, mini-player, playback controls, artwork placeholder
lib/app/dev/component_gallery_screen.dart    developer-only gallery (composes several features)
```

Dependency rules: tokens and the registry depend on nothing but Flutter; `features/themes` owns selection and persistence; shared widgets never read Riverpod or the database; feature widgets stay inside their feature and are composed by the app layer (no cross-feature presentation imports).

## 2. Tokens

Read colours by role, never by hex:

```dart
final t = FocusFlowTokens.of(context);
Container(color: t.surfaceAlt, child: Icon(Icons.check, color: t.primary));
```

| Group | API | Notes |
|---|---|---|
| Colour roles | `t.background`, `surface`, `surfaceAlt`, `textPrimary`, `textSecondary`, `primary`, `onPrimary`, `outline`, `focus`, `breakPhase`, `warning`, `error`, `divider` | Values from Design_System §2. Phase colours only for large labels, icons and bars on `background` |
| Derived | `borderWidth` (1 / HC 2), `focusRingWidth` (2 / HC 3), `focusRing`, `cardBorder`, `disabledFill`, `disabledForeground`, `disabledOutline` | Disabled is never opacity |
| Elevation | `t.cardShadow`, `t.raisedShadow` | Empty in high contrast; dark has no card shadow |
| Spacing | `AppSpacing.xxs…huge` = 4, 8, 12, 16, 20, 24, 32, 40, 48 | |
| Radius | `AppRadius.xs, sm, md, card, lg, hero` = 8, 12, 16, 20, 24, 28 | Buttons are pills (StadiumBorder) |
| Sizes | `AppSizes.minTouchTarget` 48, `minRowHeight` 56, `ctaHeight` 56, `iconSm/iconMd` 20/24, `timerMin/Max` 64/160, `dialogMaxWidth` 460 | |

## 3. Material 3 integration

`buildThemeData(tokens)` maps tokens onto `ColorScheme` (primary, surface, onSurface = textPrimary, onSurfaceVariant = textSecondary, outline, outlineVariant = divider, secondary = break, tertiary = warning, error, inverse colours for snackbars) and themes the stock widgets: filled/outlined/text/icon buttons (pill, 48dp minimum, outer focus ring), inputs (radius 12, 2–3dp focus border, thicker error border), switches, cards, list tiles (56dp), navigation bar, bottom sheets, dialogs, snackbars, dividers, progress, sliders, tooltips, page transitions. So a plain `FilledButton` or `Switch` already looks right; a custom wrapper exists only where it adds behaviour (states, semantics, layout).

The token object is attached as `ThemeData.extensions`, so `Theme.of(context)` and `FocusFlowTokens.of(context)` always agree (one source of truth). `copyWith`/`lerp` are complete; the app swaps themes instantly (`themeAnimationDuration: Duration.zero`) because lerping `ThemeData` rebuilds the whole tree every frame.

## 4. Theme registry

`ThemeRegistry.all` = `light` (default), `dark`, `high_contrast_light`, `high_contrast_dark`, `pastel`. All free. `ThemeRegistry.resolve(id)` returns Light for unknown/missing IDs; `isKnown(id)` and `byId(id)` exist for validation. `definition.themeData` is built once per definition and cached.

## 5. Theme persistence

```text
ThemeSelectionScreen → ThemeController.select(id) → state.themeId (applied now)
                                     └→ SettingsController.change → SettingsRepository → settings.theme_id
FocusFlowApp → activeThemeProvider → definition.themeData → MaterialApp.router(theme:)
```

- Startup: the shell is not shown until settings load, so the saved theme is applied before any app content. The loading frame follows the platform brightness (light/dark) to avoid a bright flash for dark users.
- Rapid selections: one save in flight; later selections queue and only the newest is written. The screen never flips back to a stale intermediate theme.
- Failure: if the newest save fails, the theme reverts to the last stored value and `ThemeSelection.saveFailure` is set; the page shows a snackbar with the safe `AppFailure.userMessage`.
- Unknown stored ID: rendered as Light, `storedIdUnavailable` shows an explanation on the theme page; the stored value is not rewritten until the user picks a theme.
- No new table or storage mechanism. `SettingsController.change` serialises writes, so a theme save and another settings edit cannot overwrite each other.

## 6. Component inventory

| Component | File | States / notes |
|---|---|---|
| `AppButton` (primary, secondary, destructive, tertiary; regular 48 / large 56) | `shared/widgets/app_button.dart` | default, pressed (ripple), focused (outer ring), disabled (dashed outline + visible/spoken reason), loading (spinner, taps ignored, "In progress") |
| `AppIconButton` | same | mandatory label → tooltip + accessible name; `filled`, toggle `selected` |
| `AppCard` (standard 20, raised 28, hero 28 primary) | `app_card.dart` | tappable ripple, keyboard focus ring, `selected` 2dp primary border, `checked` radio semantics, HC outline/no shadow |
| `AppTextField` | `app_text_field.dart` | floating label, helper, error (colour + thicker border + text) |
| `AppNumberStepper` | `app_number_stepper.dart` | 48dp −/+ buttons, dashed + disabled at bounds, digits-only field, parent-supplied error |
| `AppSectionHeader`, `AppSettingsGroup`, `AppSettingsTile` (+ `.toggle`) | `app_settings_tile.dart` | icon-tile rows ≥56dp, one merged semantics node, whole row toggles |
| `showAppSheet` / `AppDialogContent` / `AppDialogAction` | `app_dialog.dart` | bottom sheet in portrait, centred ≤460dp dialog in landscape, reduced motion = no transition |
| `AppEmptyState`, `AppErrorState`, `AppLoadingState`, `AppProgressIndicator` | `app_state_views.dart` | actionable empty, live-region error, labelled loading/progress |
| `DashedBorderPainter` | `dashed_border.dart` | disabled outline |
| `CountdownDisplay` + `formatCountdown` / `describeRemaining` | `pomodoro/presentation/widgets/` | display only; MM:SS and H:MM:SS; reserved warning slot |
| `PhaseVisual`, `PhaseChip` | same | Focus / Break / Final break / Complete + Paused badge; icon + word |
| `SessionBar`, `CycleMarkers` | same | to-scale segments, warning colour, pie markers up to 8 then "+N" |
| `PresetCard`, `SelectedBadge` | same | radio semantics, check badge |
| `ActiveSessionLayout`, `DeskClockPlate`, `SessionControls` | same | landscape / side column (split ≥1000dp or large text) / portrait fallback |
| `ArtworkPlaceholder`, `TrackRow`, `MiniPlayerBar`, `PlaybackControls`, `CompactMusicStatus` | `music/presentation/widgets/music_widgets.dart` | presentation only |
| `ThemePreviewCard` | `themes/presentation/` | own theme via local `Theme`, portrait + landscape sample, contrast note |

Not built (no spec yet): Quick start card, stat cards, bar chart, activity map, 4-tab nav. Use Material widgets directly where no wrapper is listed (`Switch`, `Slider`, `Divider`, `SnackBar`).

## 7. Usage examples

```dart
AppButton(
  label: 'Start focus',
  size: AppButtonSize.large,
  expand: true,
  onPressed: config.isValid ? onStart : null,
  disabledReason: config.isValid ? null : 'Fix the highlighted value to start.',
);

final end = await showAppSheet<bool>(
  context: context,
  title: 'End this session?',
  message: 'The timer is still running.',
  actions: const [
    AppDialogAction(label: 'Keep going', result: false, variant: AppButtonVariant.primary),
    AppDialogAction(label: 'End session', result: true, variant: AppButtonVariant.destructive),
  ],
);

// Phase 4: only this subtree should rebuild per displayed second.
Consumer(builder: (context, ref, _) {
  final remaining = ref.watch(sessionProvider.select((s) => s.remainingSeconds));
  return CountdownDisplay(remaining: Duration(seconds: remaining), phase: PhaseVisual.focus);
});
```

## 8. Responsive layout conventions

- Decide from real constraints (`LayoutBuilder`, `MediaQuery.sizeOf`), never from device names or a global scale factor.
- Screen padding `AppLayout.screenPadding(context)`: 16 when width < 360, 24 in landscape, 20 in portrait. Wrap long pages in `AppContentWidth` (max 720dp).
- Card grids: `AppLayout.gridColumns(...)` collapses to one column below 360dp or at ≥150% text. Prefer content-sized `Wrap` rows for small sets; fixed-extent grids clip wrapped labels.
- Active screen: `AppLayout.activeModeFor(size)` → landscape (w > h), split (w ≥ 1000), portrait fallback. Landscape switches to the scrollable side column when text scale > 1.3 or height < 300.
- Safe areas: screens use `SafeArea`; the floating nav insets 12dp and respects the system navigation inset.

## 9. Typography

| Role | Getter | Spec |
|---|---|---|
| Countdown | `AppTypography.timer(size, color)` | tabular, w600, height 1.0, sized 64–160 by `CountdownDisplay`, `TextScaler.noScaling` |
| Page title | `textTheme.pageTitle` (headlineMedium) | 28/34 semibold |
| Section heading | `sectionHeading` (titleLarge) | 20/26 semibold |
| Body | `body` (bodyLarge; bodyMedium is the same) | 16/24 |
| Control label | `controlLabel` (labelLarge) | 14/20 medium |
| Caption | `caption` (bodySmall) | 12/18, never critical status |
| Numeric | `numericValue` / `AppTypography.numeric(style)` | tabular figures |

System font only (Roboto / SF). Every style except the countdown follows the OS text scale; do not clamp or disable it globally.

## 10. Accessibility guidelines

- Every interactive element ≥48×48dp with an accessible name (`AppIconButton` enforces a label).
- Selection is never colour-only: selected cards add a check badge and a border; phases show icon + word.
- Radio-like cards: `AppCard(checked: …, semanticLabel: …)` → one node in a mutually exclusive group.
- Keyboard focus: buttons draw an outer `textPrimary` ring (3dp in HC); tappable cards draw a focus border.
- Countdown: queryable label ("12 minutes 4 seconds left in Focus"); never announce per second. Phase 4 announces phase change, first warning and completion via `SemanticsService.announce`.
- Long titles may ellipsize visually but keep the full text in semantics.
- Contrast: run `test/core/design/contrast_test.dart` after any token change; add the pair there when a new foreground/background combination appears.

## 11. Motion guidelines

`AppMotion.press` 120ms, `transition` 220ms, `sheet` 260ms; ease-out in, ease-in out. Use `AppMotion.of(context, d)` for any explicit duration so reduced motion returns zero. Route transitions use the platform default and become instant under reduced motion. No per-tick animation, no loops, no flashing; the theme switch is instant.

## 12. How to add a new theme

1. Add an ID constant to `ThemeIds` (never rename existing IDs; they are persisted).
2. Add an `AppThemeDefinition` with a complete `FocusFlowTokens` (all colour roles, `isHighContrast`, shadows, scrim) and append it to `ThemeRegistry.all`.
3. Run the contrast suite; fix any failing pair by adjusting the new palette.
4. Update `test/core/design/theme_registry_test.dart` expectations (ID list) and, if useful, add a golden.
5. Record the palette in `Design_System.md` §2.

No screen, controller, database or migration change is needed. Paid themes would add an entitlement check in `ThemeController` once a purchase spec exists (not implemented: no billing, no locked cards, no downloaded theme code).

## 13. Developer component gallery

Debug and profile builds: Settings → Developer → Component gallery (route `/dev/gallery`). The route is registered only when `!kReleaseMode` (compile-time constant), and the Settings section is behind the same check, so release builds contain neither. The page uses fictional sample data only (no timers, media access, permissions, DND or audio); its theme chips preview a theme on that page only.

## 14. Known limitations

- Not verified on a physical device: TalkBack, system-bar contrast, touch feel, frame timing, real Roboto metrics (widget tests use the `flutter_test` font).
- Countdown sizing uses an em-width estimate plus `FittedBox(scaleDown)`; exact sizes on device may differ slightly from the estimate (never clipped).
- Press "scale 0.97" from the prototype is replaced by the Material ripple/overlay (less animation, same feedback).
- Strings are English constants in widgets; no localisation framework yet (planned for Indonesian).
- Golden images must be generated in the Docker container; host-OS renders differ.
