// Experiment 9 — deadline-based timer across lifecycle changes.
// Procedure (device): start a short plan, press Home / lock screen for a
// while, return; compare displayed phase/remaining against a stopwatch, and
// read the "resync gapMs" lines (deep-sleep time Stopwatch did not count).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../engine/deadline_timer.dart';
import '../engine/mono_clock.dart';
import '../poc_log.dart';
import '../poc_tokens.dart';
import '../widgets/log_view.dart';

class TimerLifecycleScreen extends StatefulWidget {
  const TimerLifecycleScreen({super.key});
  @override
  State<TimerLifecycleScreen> createState() => _TimerLifecycleScreenState();
}

class _TimerLifecycleScreenState extends State<TimerLifecycleScreen> {
  late final AppLifecycleListener _lifecycle;
  DeadlineTimer? _timer;
  Timer? _ticker;
  final _sample = ValueNotifier<TimerSample?>(null);
  final _wallStart = <DateTime>[];

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) async {
        plog(
          'lifecycle',
          'state=$s mono=${MonoClock.instance.now().inMilliseconds}',
        );
        if (s == AppLifecycleState.resumed) {
          await MonoClock.instance.resync('resume');
          _tick(); // reconcile immediately on foreground (Architecture §3)
        }
      },
    );
  }

  void _start(List<PhaseSpec> plan, String label) {
    _ticker?.cancel();
    final t = DeadlineTimer(plan);
    final now = MonoClock.instance.now();
    t.start(now);
    _timer = t;
    _wallStart
      ..clear()
      ..add(DateTime.now());
    plog(
      'timer',
      'start $label phases=${plan.length} mono=${now.inMilliseconds}',
    );
    // 100 ms sampling; the notifier only fires when the displayed value
    // changes, so the countdown text rebuilds about once per second.
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    _tick();
  }

  void _tick() {
    final t = _timer;
    if (t == null) return;
    final now = MonoClock.instance.now();
    final deadlineBefore = t.deadline;
    final smp = t.sample(now);
    if (smp.cue != null && deadlineBefore != null) {
      final ideal = t.deadline! - Duration(seconds: smp.cue!.secondsRemaining);
      plog('cue', '${smp.cue} latenessMs=${(now - ideal).inMilliseconds}');
    }
    if (smp.phaseChanged) {
      plog('timer', 'phase -> ${smp.phaseIndex} status=${smp.status.name}');
    }
    if (smp.status == TimerStatus.completed) {
      final wall = DateTime.now().difference(_wallStart.first);
      plog('timer', 'completed wallElapsed=${wall.inMilliseconds}ms');
      _ticker?.cancel();
    }
    final prev = _sample.value;
    if (prev == null ||
        prev.remainingSeconds != smp.remainingSeconds ||
        prev.phaseIndex != smp.phaseIndex ||
        prev.status != smp.status) {
      _sample.value = smp;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _lifecycle.dispose();
    _sample.dispose();
    super.dispose();
  }

  String _fmt(int secs) {
    final m = secs ~/ 60, s = secs % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final tk = PocTokens.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Exp 9 · Timer & lifecycle')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => _start(
                  buildPlan(
                    focus: const Duration(seconds: 20),
                    breakDuration: const Duration(seconds: 10),
                    cycles: 2,
                  ),
                  '20s/10s x2',
                ),
                child: const Text('Start 20s/10s ×2'),
              ),
              OutlinedButton(
                onPressed: () => _start(
                  buildPlan(
                    focus: const Duration(minutes: 25),
                    breakDuration: const Duration(minutes: 5),
                    cycles: 1,
                  ),
                  '25/5 x1',
                ),
                child: const Text('Start 25/5 ×1'),
              ),
              OutlinedButton(
                onPressed: () {
                  final t = _timer;
                  if (t == null) return;
                  final now = MonoClock.instance.now();
                  if (t.status == TimerStatus.running) {
                    t.pause(now);
                    plog('timer', 'pause');
                  } else if (t.status == TimerStatus.paused) {
                    t.resume(now);
                    plog('timer', 'resume');
                  }
                  _tick();
                },
                child: const Text('Pause / Resume'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ValueListenableBuilder<TimerSample?>(
                valueListenable: _sample,
                builder: (context, smp, _) {
                  if (smp == null) return const Text('Not started');
                  final isFocus =
                      _timer!.plan[smp.phaseIndex].kind == PhaseKind.focus;
                  return Column(
                    children: [
                      Text(
                        smp.status == TimerStatus.completed
                            ? 'Complete'
                            : '${isFocus ? 'Focus' : 'Break'} · phase ${smp.phaseIndex + 1}/${_timer!.plan.length}'
                                  '${smp.status == TimerStatus.paused ? ' · Paused' : ''}',
                        style: TextStyle(
                          color: smp.inWarning
                              ? tk.warning
                              : (isFocus ? tk.focus : tk.breakPhase),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _fmt(smp.remainingSeconds),
                        style: TextStyle(
                          fontSize: 72,
                          height: 1,
                          fontWeight: FontWeight.w600,
                          color: tk.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          const SizedBox(
            height: 320,
            child: LogView(filter: ['timer', 'cue', 'clock', 'lifecycle']),
          ),
        ],
      ),
    );
  }
}
