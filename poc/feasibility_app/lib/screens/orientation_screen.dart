// Experiment 11 — portrait ↔ landscape orientation behaviour.
// Requests landscapeLeft+landscapeRight on enter and restores portraitUp on
// exit (try/finally semantics via dispose). Records what the OS actually
// granted, because Android 16+ may ignore orientation requests on large
// screens (sw >= 600dp). Layout follows prototype-v0.2 "desk clock":
// land (w>h, w<1000) / split (w>=1000) / portrait fallback (stacked).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../engine/deadline_timer.dart';
import '../engine/mono_clock.dart';
import '../poc_log.dart';
import '../poc_tokens.dart';

class OrientationScreen extends StatefulWidget {
  const OrientationScreen({super.key});
  @override
  State<OrientationScreen> createState() => _OrientationScreenState();
}

class _OrientationScreenState extends State<OrientationScreen>
    with WidgetsBindingObserver {
  final _timer = DeadlineTimer(
    buildPlan(
      focus: const Duration(minutes: 25),
      breakDuration: const Duration(minutes: 5),
      cycles: 4,
    ),
  );
  final _remaining = ValueNotifier<int>(25 * 60);
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    plog('orient', 'requested landscapeLeft+Right');
    _timer.start(MonoClock.instance.now());
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _remaining.value = _timer
          .sample(MonoClock.instance.now())
          .remainingSeconds;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _report('enter'));
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report('metrics'));
  }

  void _report(String why) {
    if (!mounted) return;
    final mq = MediaQuery.of(context);
    final sw = mq.size.shortestSide;
    plog(
      'orient',
      '$why orientation=${mq.orientation.name} size=${mq.size.width.round()}x${mq.size.height.round()} '
          'shortestSide=${sw.round()} viewPadding=${mq.viewPadding} '
          'granted=${mq.orientation == Orientation.landscape}',
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _remaining.dispose();
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    plog('orient', 'restored portraitUp');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tk = PocTokens.of(context);
    return Scaffold(
      backgroundColor: tk.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final land = c.maxWidth > c.maxHeight;
            final split = c.maxWidth >= 1000;
            final pad = land ? 24.0 : 20.0;
            final clock = _ClockPlate(
              remaining: _remaining,
              maxH: land ? c.maxHeight * 0.62 : 220,
            );
            final controls = _Controls(
              onStop: () => Navigator.of(context).pop(),
            );
            final info = _Info(
              mode: split ? 'split' : (land ? 'land' : 'portrait fallback'),
            );
            final Widget body;
            if (split) {
              body = Row(
                children: [
                  Expanded(flex: 6, child: clock),
                  const SizedBox(width: 24),
                  SizedBox(
                    width: 340,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [info, const SizedBox(height: 16), controls],
                    ),
                  ),
                ],
              );
            } else if (land) {
              body = Column(
                children: [
                  const _TopRow(),
                  const SizedBox(height: 12),
                  Expanded(child: clock),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: info),
                      controls,
                    ],
                  ),
                ],
              );
            } else {
              body = SingleChildScrollView(
                child: Column(
                  children: [
                    const _TopRow(),
                    const SizedBox(height: 16),
                    clock,
                    const SizedBox(height: 16),
                    info,
                    const SizedBox(height: 16),
                    controls,
                  ],
                ),
              );
            }
            return Padding(padding: EdgeInsets.all(pad), child: body);
          },
        ),
      ),
    );
  }
}

class _TopRow extends StatelessWidget {
  const _TopRow();
  @override
  Widget build(BuildContext context) {
    final tk = PocTokens.of(context);
    return Row(
      children: [
        Icon(Icons.center_focus_strong, size: 20, color: tk.focus),
        const SizedBox(width: 6),
        Text(
          'Focus',
          style: TextStyle(
            color: tk.focus,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        const SizedBox(width: 16),
        for (var i = 0; i < 4; i++)
          Container(
            width: 18,
            height: 18,
            margin: const EdgeInsets.only(right: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: tk.primary, width: 2),
              color: i == 0 ? tk.primary.withValues(alpha: 0.35) : null,
            ),
          ),
        Text(
          'Cycle 1 of 4',
          style: TextStyle(
            color: tk.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ],
    );
  }
}

class _ClockPlate extends StatelessWidget {
  const _ClockPlate({required this.remaining, required this.maxH});
  final ValueNotifier<int> remaining;
  final double maxH;

  @override
  Widget build(BuildContext context) {
    final tk = PocTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      decoration: BoxDecoration(
        color: tk.surface,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 12),
            blurRadius: 32,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          // Sized to fit the safe area, clamped 64–160, ignores textScaler.
          final size = (c.maxHeight.isFinite ? c.maxHeight * 0.55 : maxH * 0.5)
              .clamp(64.0, 160.0);
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 32,
                child: Center(
                  child: Text(
                    'Music paused for cue · reserved slot',
                    style: TextStyle(color: tk.textSecondary, fontSize: 14),
                  ),
                ),
              ),
              RepaintBoundary(
                child: ValueListenableBuilder<int>(
                  valueListenable: remaining,
                  builder: (_, secs, _) => Text(
                    '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}',
                    textScaler: TextScaler.noScaling,
                    semanticsLabel:
                        '${secs ~/ 60} minutes ${secs % 60} seconds left in Focus',
                    style: TextStyle(
                      fontSize: size,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.02 * size,
                      color: tk.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Row(
                  children: [
                    for (var i = 0; i < 8; i++) ...[
                      Expanded(
                        flex: i.isEven ? 5 : 1,
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: i == 0 ? tk.focus : tk.surfaceAlt,
                            borderRadius: BorderRadius.circular(5),
                            border: i == 0
                                ? Border.all(color: tk.textPrimary, width: 1.5)
                                : null,
                          ),
                        ),
                      ),
                      if (i < 7) const SizedBox(width: 3),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.mode});
  final String mode;
  @override
  Widget build(BuildContext context) {
    final tk = PocTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Next: 5 min break',
          style: TextStyle(color: tk.textSecondary, fontSize: 14),
        ),
        Text(
          'Layout: $mode (POC diagnostic)',
          style: TextStyle(color: tk.textSecondary, fontSize: 12),
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.onStop});
  final VoidCallback onStop;
  @override
  Widget build(BuildContext context) {
    final tk = PocTokens.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(150, 56)),
          onPressed: () {},
          icon: const Icon(Icons.pause),
          label: const Text(
            'Pause',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(116, 56),
            foregroundColor: tk.error,
            side: BorderSide(color: tk.error, width: 2),
          ),
          onPressed: onStop,
          icon: const Icon(Icons.stop),
          label: const Text(
            'Stop',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
      ],
    );
  }
}
