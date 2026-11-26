import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../features/music/presentation/widgets/music_widgets.dart';
import '../../features/pomodoro/presentation/widgets/active_session_layout.dart';
import '../../features/pomodoro/presentation/widgets/countdown_display.dart';
import '../../features/pomodoro/presentation/widgets/phase_visual.dart';
import '../../features/pomodoro/presentation/widgets/preset_card.dart';
import '../../features/pomodoro/presentation/widgets/session_progress.dart';
import '../../features/themes/presentation/theme_preview_card.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/app_dialog.dart';
import '../../shared/widgets/app_number_stepper.dart';
import '../../shared/widgets/app_settings_tile.dart';
import '../../shared/widgets/app_state_views.dart';
import '../../shared/widgets/app_text_field.dart';

/// Developer-only design-system gallery (`/dev/gallery`). The route is not
/// registered in release builds. Lives in the app layer because it composes
/// widgets from several features.
///
/// Everything here is deterministic sample data: no timers, no media access,
/// no permissions, no DND, no audio. Choosing a theme here previews it on
/// this page only (local [Theme]); the app theme is untouched.
class ComponentGalleryScreen extends StatefulWidget {
  const ComponentGalleryScreen({super.key, this.initialThemeId});

  /// Preview theme; `null` follows the app theme.
  final String? initialThemeId;

  @override
  State<ComponentGalleryScreen> createState() => _ComponentGalleryScreenState();
}

class _ComponentGalleryScreenState extends State<ComponentGalleryScreen> {
  late String? _themeId = widget.initialThemeId;

  @override
  Widget build(BuildContext context) {
    final def = ThemeRegistry.byId(_themeId);
    final body = Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: const Text('Component gallery'),
          leading: Navigator.of(context).canPop()
              ? IconButton(
                  tooltip: 'Back',
                  icon: const BackButtonIcon(),
                  onPressed: () => Navigator.of(context).maybePop(),
                )
              : null,
        ),
        body: SafeArea(
          top: false,
          child: AppContentWidth(
            child: ListView.builder(
              padding: AppLayout.screenPadding(context),
              itemCount: _sections.length + 1,
              itemBuilder: (context, i) => i == 0
                  ? _ThemePicker(
                      selectedId: _themeId,
                      onSelected: (id) => setState(() => _themeId = id),
                    )
                  : _sections[i - 1],
            ),
          ),
        ),
      ),
    );
    return def == null ? body : Theme(data: def.themeData, child: body);
  }
}

const _sections = <Widget>[
  _Section('Colour tokens', _ColourTokens()),
  _Section('Typography', _TypographySamples()),
  _Section('Spacing and radii', _SpacingSamples()),
  _Section('Buttons', _ButtonSamples()),
  _Section('Text fields and steppers', _InputSamples()),
  _Section('Cards and presets', _CardSamples()),
  _Section('Settings rows', _SettingsSamples()),
  _Section('Sheets and dialogs', _DialogSamples()),
  _Section('Countdown and phase', _CountdownSamples()),
  _Section('Active layout (scaled)', _ActiveLayoutSamples()),
  _Section('Music', _MusicSamples()),
  _Section('Empty, loading and error', _StateSamples()),
  _Section('Theme previews', _ThemePreviewSamples()),
];

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppSectionHeader(title: title),
      const SizedBox(height: AppSpacing.xs),
      child,
    ],
  );
}

class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.selectedId, required this.onSelected});

  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Preview theme (this page only)',
          style: text.labelLarge!.copyWith(color: t.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            ChoiceChip(
              label: const Text('App theme'),
              selected: selectedId == null,
              onSelected: (_) => onSelected(null),
            ),
            for (final d in ThemeRegistry.all)
              ChoiceChip(
                label: Text(d.displayName),
                selected: selectedId == d.id,
                onSelected: (_) => onSelected(d.id),
              ),
          ],
        ),
      ],
    );
  }
}

class _ColourTokens extends StatelessWidget {
  const _ColourTokens();

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final roles = <(String, Color)>[
      ('background', t.background),
      ('surface', t.surface),
      ('surfaceAlt', t.surfaceAlt),
      ('textPrimary', t.textPrimary),
      ('textSecondary', t.textSecondary),
      ('primary', t.primary),
      ('onPrimary', t.onPrimary),
      ('outline', t.outline),
      ('focus', t.focus),
      ('breakPhase', t.breakPhase),
      ('warning', t.warning),
      ('error', t.error),
      ('divider', t.divider),
    ];
    String hex(Color c) =>
        '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final (name, c) in roles)
          SizedBox(
            width: 150,
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    border: Border.all(color: t.outline),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: text.labelLarge),
                      Text(
                        '${hex(c)} · ${Contrast.ratio(c, t.background).toStringAsFixed(1)}:1',
                        style: text.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TypographySamples extends StatelessWidget {
  const _TypographySamples();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '24:59  1:05:00',
          textScaler: TextScaler.noScaling,
          style: AppTypography.timer(64, t.textPrimary),
        ),
        Text('Page title 28/34', style: text.pageTitle),
        Text('Section heading 20/26', style: text.sectionHeading),
        Text('Body 16/24: music plays only while you focus.', style: text.body),
        Text('Control label 14/20', style: text.controlLabel),
        Text('Caption 12/18: never critical status', style: text.caption),
        Text('Numeric 120 min · 4 × 25', style: text.numericValue),
      ],
    );
  }
}

class _SpacingSamples extends StatelessWidget {
  const _SpacingSamples();

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            for (final s in AppSpacing.scale)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: s, height: s, color: t.primary),
                  Text('${s.toInt()}', style: text.caption),
                ],
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final r in AppRadius.scale)
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(r),
                  border: Border.all(color: t.outline),
                ),
                child: Text('${r.toInt()}', style: text.caption),
              ),
          ],
        ),
      ],
    );
  }
}

class _ButtonSamples extends StatefulWidget {
  const _ButtonSamples();

  @override
  State<_ButtonSamples> createState() => _ButtonSamplesState();
}

class _ButtonSamplesState extends State<_ButtonSamples> {
  int _taps = 0;

  @override
  Widget build(BuildContext context) {
    void tap() => setState(() => _taps++);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: 'Start focus',
          icon: Icons.play_arrow,
          size: AppButtonSize.large,
          expand: true,
          onPressed: tap,
        ),
        const SizedBox(height: AppSpacing.xs),
        const AppButton(
          label: "Can't start yet",
          size: AppButtonSize.large,
          expand: true,
          onPressed: null,
          disabledReason: 'Fix the highlighted value to start.',
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton(
          label: 'Starting',
          size: AppButtonSize.large,
          expand: true,
          loading: true,
          onPressed: tap,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppButton(
              label: 'Keep going',
              variant: AppButtonVariant.secondary,
              onPressed: tap,
            ),
            AppButton(
              label: 'Stop',
              variant: AppButtonVariant.destructive,
              icon: Icons.stop,
              onPressed: tap,
            ),
            AppButton(
              label: 'Learn more',
              variant: AppButtonVariant.tertiary,
              onPressed: tap,
            ),
            AppIconButton(
              icon: Icons.shuffle,
              label: 'Shuffle',
              selected: true,
              onPressed: tap,
            ),
            AppIconButton(
              icon: Icons.repeat,
              label: 'Repeat',
              selected: false,
              onPressed: tap,
            ),
            const AppIconButton(
              icon: Icons.skip_next,
              label: 'Next',
              onPressed: null,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text('Taps: $_taps', style: Theme.of(context).textTheme.caption),
      ],
    );
  }
}

class _InputSamples extends StatefulWidget {
  const _InputSamples();

  @override
  State<_InputSamples> createState() => _InputSamplesState();
}

class _InputSamplesState extends State<_InputSamples> {
  int? _focus = 25;
  int? _cycles = 20;

  String? _rangeError(int? v, int min, int max, String unit) {
    if (v == null) return 'Enter a whole number.';
    if (v < min || v > max) return 'Use $min–$max $unit.';
    return null;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AppTextField(label: 'Playlist name', hint: 'e.g. Deep work'),
      const SizedBox(height: AppSpacing.sm),
      const AppTextField(
        label: 'Playlist name',
        errorText: 'A playlist with this name already exists.',
      ),
      const SizedBox(height: AppSpacing.sm),
      AppNumberStepper(
        label: 'Focus length',
        unit: 'minutes',
        value: _focus,
        min: 1,
        max: 180,
        errorText: _rangeError(_focus, 1, 180, 'minutes'),
        onChanged: (v) => setState(() => _focus = v),
      ),
      const SizedBox(height: AppSpacing.sm),
      AppNumberStepper(
        label: 'Cycles',
        unit: 'cycles',
        value: _cycles,
        min: 1,
        max: 20,
        errorText: _rangeError(_cycles, 1, 20, 'cycles'),
        onChanged: (v) => setState(() => _cycles = v),
      ),
    ],
  );
}

class _CardSamples extends StatefulWidget {
  const _CardSamples();

  @override
  State<_CardSamples> createState() => _CardSamplesState();
}

class _CardSamplesState extends State<_CardSamples> {
  String _preset = 'classic';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const presets = [
      (
        'classic',
        'Classic',
        '25/5',
        'Classic, 25 minutes focus, 5 minutes break',
      ),
      (
        'deep',
        'Deep Focus',
        '50/10',
        'Deep Focus, 50 minutes focus, 10 minutes break',
      ),
      ('custom', 'Custom', '40/8', 'Custom, 40 minutes focus, 8 minutes break'),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final cols = AppLayout.gridColumns(
          context,
          availableWidth: c.maxWidth,
          minTileWidth: 100,
        );
        final w = (c.maxWidth - AppSpacing.xs * (cols - 1)) / cols;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final (id, title, value, label) in presets)
                  SizedBox(
                    width: w,
                    child: PresetCard(
                      title: title,
                      value: value,
                      caption: 'min · focus/break',
                      semanticLabel: label,
                      selected: _preset == id,
                      onTap: () => setState(() => _preset = id),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(child: Text('Standard card (radius 20)', style: text.body)),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              variant: AppCardVariant.raised,
              child: Text('Raised card (radius 28)', style: text.body),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              variant: AppCardVariant.hero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hero card',
                    style: text.titleLarge!.copyWith(
                      color: FocusFlowTokens.of(context).onPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const CycleMarkers(
                    total: 4,
                    completed: 1,
                    currentProgress: 0.4,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SettingsSamples extends StatefulWidget {
  const _SettingsSamples();

  @override
  State<_SettingsSamples> createState() => _SettingsSamplesState();
}

class _SettingsSamplesState extends State<_SettingsSamples> {
  bool _cues = true;

  @override
  Widget build(BuildContext context) => AppSettingsGroup(
    children: [
      AppSettingsTile.toggle(
        icon: Icons.notifications_active_outlined,
        title: 'Countdown cues',
        subtitle: 'Five short beeps before each phase ends',
        value: _cues,
        onChanged: (v) => setState(() => _cues = v),
      ),
      AppSettingsTile(
        icon: Icons.palette_outlined,
        title: 'Theme',
        subtitle: 'Light',
        showChevron: true,
        onTap: () {},
      ),
      const AppSettingsTile.toggle(
        icon: Icons.do_not_disturb_on_outlined,
        title: 'Do Not Disturb',
        subtitle: 'Unavailable on this device',
        value: false,
        onChanged: null,
      ),
    ],
  );
}

class _DialogSamples extends StatelessWidget {
  const _DialogSamples();

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.xs,
    runSpacing: AppSpacing.xs,
    children: [
      AppButton(
        label: 'Open stop confirmation',
        variant: AppButtonVariant.secondary,
        onPressed: () => showAppSheet<bool>(
          context: context,
          title: 'End this session?',
          message:
              'The timer is still running. Ending stops the countdown and the '
              'music for this session.',
          actions: const [
            AppDialogAction(
              label: 'Keep going',
              result: false,
              variant: AppButtonVariant.primary,
            ),
            AppDialogAction(
              label: 'End session',
              result: true,
              variant: AppButtonVariant.destructive,
            ),
          ],
        ),
      ),
    ],
  );
}

class _CountdownSamples extends StatelessWidget {
  const _CountdownSamples();

  static const _segments = [
    SessionSegment(PhaseVisual.focus, Duration(minutes: 25)),
    SessionSegment(PhaseVisual.shortBreak, Duration(minutes: 5)),
    SessionSegment(PhaseVisual.focus, Duration(minutes: 25)),
    SessionSegment(PhaseVisual.finalBreak, Duration(minutes: 5)),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget sample(String caption, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(caption, style: text.caption),
          const SizedBox(height: AppSpacing.xxs),
          child,
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            PhaseChip(phase: PhaseVisual.focus),
            PhaseChip(phase: PhaseVisual.shortBreak),
            PhaseChip(phase: PhaseVisual.finalBreak),
            PhaseChip(phase: PhaseVisual.complete),
            PhaseChip(phase: PhaseVisual.focus, paused: true),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        sample(
          'Running · MM:SS',
          const SizedBox(
            height: 150,
            child: CountdownDisplay(
              remaining: Duration(minutes: 12, seconds: 4),
              phase: PhaseVisual.focus,
            ),
          ),
        ),
        sample(
          'Long session · H:MM:SS',
          const SizedBox(
            height: 150,
            child: CountdownDisplay(
              remaining: Duration(hours: 1, minutes: 5),
              phase: PhaseVisual.focus,
            ),
          ),
        ),
        sample(
          'Warning (5…1 s)',
          const SizedBox(
            height: 150,
            child: CountdownDisplay(
              remaining: Duration(seconds: 4),
              phase: PhaseVisual.focus,
              warningLabel: 'Break in 4s',
            ),
          ),
        ),
        sample(
          'Paused break',
          const SizedBox(
            height: 150,
            child: CountdownDisplay(
              remaining: Duration(minutes: 3, seconds: 30),
              phase: PhaseVisual.shortBreak,
              paused: true,
            ),
          ),
        ),
        sample(
          'Session bar · cycle markers (12 cycles → +4)',
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SessionBar(
                segments: _segments,
                currentIndex: 2,
                currentProgress: 0.6,
              ),
              SizedBox(height: AppSpacing.xs),
              SessionBar(
                segments: _segments,
                currentIndex: 3,
                currentProgress: 0.98,
                warning: true,
              ),
              SizedBox(height: AppSpacing.sm),
              CycleMarkers(total: 12, completed: 3, currentProgress: 0.5),
            ],
          ),
        ),
      ],
    );
  }
}

Widget _activeSample({required bool paused}) => ActiveSessionLayout(
  phase: PhaseChip(phase: PhaseVisual.focus, paused: paused),
  clock: CountdownDisplay(
    remaining: const Duration(minutes: 18, seconds: 42),
    phase: PhaseVisual.focus,
    paused: paused,
  ),
  progress: const SessionBar(
    segments: _CountdownSamples._segments,
    currentIndex: 0,
    currentProgress: 0.25,
  ),
  info: const Text('Cycle 1 of 2 · Next: Break 5 min'),
  controls: SessionControls(
    paused: paused,
    onPauseResume: () {},
    onStop: () {},
  ),
  musicStatus: const CompactMusicStatus(
    title: 'Quiet Hours',
    status: 'playing',
  ),
);

class _ActiveLayoutSamples extends StatelessWidget {
  const _ActiveLayoutSamples();

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    Widget frame(Size size, Widget child) => ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: size.width / size.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.background,
            border: Border.all(color: t.outline),
          ),
          child: FittedBox(
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  size: size,
                  padding: EdgeInsets.zero,
                  viewPadding: EdgeInsets.zero,
                  textScaler: TextScaler.noScaling,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        frame(const Size(844, 390), _activeSample(paused: false)),
        const SizedBox(height: AppSpacing.sm),
        frame(const Size(1100, 700), _activeSample(paused: true)),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: 220,
          child: frame(const Size(390, 760), _activeSample(paused: false)),
        ),
      ],
    );
  }
}

class _MusicSamples extends StatefulWidget {
  const _MusicSamples();

  @override
  State<_MusicSamples> createState() => _MusicSamplesState();
}

class _MusicSamplesState extends State<_MusicSamples> {
  bool _playing = true;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TrackRow(
        title: 'Morning Light',
        artist: 'Lumen Fields',
        duration: const Duration(minutes: 3, seconds: 42),
        status: TrackRowStatus.nowPlaying,
        onTap: () {},
        onMore: () {},
      ),
      TrackRow(
        title: 'Quiet Hours',
        artist: 'The Low Tides',
        duration: const Duration(minutes: 4, seconds: 15),
        onTap: () {},
        onMore: () {},
      ),
      TrackRow(
        title: 'field_recording_03.mp3',
        duration: const Duration(minutes: 2, seconds: 48),
        status: TrackRowStatus.unavailable,
        unavailableReason: 'File was moved or deleted',
        onMore: () {},
      ),
      const SizedBox(height: AppSpacing.sm),
      MiniPlayerBar(
        title: 'Morning Light',
        artist: 'Lumen Fields',
        isPlaying: _playing,
        onOpen: () {},
        onTogglePlay: () => setState(() => _playing = !_playing),
      ),
      const SizedBox(height: AppSpacing.sm),
      PlaybackControls(
        isPlaying: _playing,
        onPrevious: () {},
        onPlayPause: () => setState(() => _playing = !_playing),
        onNext: () {},
      ),
      const SizedBox(height: AppSpacing.sm),
      const Align(
        alignment: Alignment.centerLeft,
        child: CompactMusicStatus(
          title: 'Quiet Hours',
          status: 'paused for cue',
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      const Align(
        alignment: Alignment.centerLeft,
        child: ArtworkPlaceholder(title: 'After the Rain', size: 120),
      ),
    ],
  );
}

class _StateSamples extends StatelessWidget {
  const _StateSamples();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppCard(
        padding: EdgeInsets.zero,
        child: AppEmptyState(
          icon: Icons.library_music_outlined,
          title: 'No songs yet',
          message: 'Scan this device for MP3 files or import them.',
          actionLabel: 'Scan for music',
          onAction: () {},
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      const AppCard(child: AppLoadingState(label: 'Scanning music…')),
      const SizedBox(height: AppSpacing.sm),
      AppCard(
        padding: EdgeInsets.zero,
        child: AppErrorState(
          title: 'Music access denied',
          message: 'The timer still works. Allow access or import files.',
          onRetry: () {},
          secondary: AppButton(
            label: 'Import files',
            variant: AppButtonVariant.secondary,
            onPressed: () {},
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      const AppProgressIndicator(semanticsLabel: 'Scan progress', value: 0.42),
    ],
  );
}

class _ThemePreviewSamples extends StatefulWidget {
  const _ThemePreviewSamples();

  @override
  State<_ThemePreviewSamples> createState() => _ThemePreviewSamplesState();
}

class _ThemePreviewSamplesState extends State<_ThemePreviewSamples> {
  String _selected = ThemeIds.light;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = AppLayout.gridColumns(
        context,
        availableWidth: c.maxWidth,
        minTileWidth: 150,
      );
      final w = (c.maxWidth - AppSpacing.xs * (cols - 1)) / cols;
      return Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          for (final d in ThemeRegistry.all)
            SizedBox(
              width: w,
              child: ThemePreviewCard(
                definition: d,
                selected: _selected == d.id,
                onTap: () => setState(() => _selected = d.id),
              ),
            ),
        ],
      );
    },
  );
}
