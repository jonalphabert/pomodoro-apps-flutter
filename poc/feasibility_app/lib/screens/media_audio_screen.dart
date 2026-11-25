// Experiments 7 + 8 — MediaStore scan, local MP3 playback, cue priority and
// audio interruptions. Logs counts/timings only (no titles/URIs in logcat).
import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';

import '../engine/deadline_timer.dart';
import '../engine/mono_clock.dart';
import '../platform/native_bridge.dart';
import '../poc_log.dart';
import '../widgets/log_view.dart';

class MediaAudioScreen extends StatefulWidget {
  const MediaAudioScreen({super.key});
  @override
  State<MediaAudioScreen> createState() => _MediaAudioScreenState();
}

class _MediaAudioScreenState extends State<MediaAudioScreen> {
  // One music engine + one preloaded short cue player (Architecture §4).
  final AudioPlayer _music = AudioPlayer();
  final AudioPlayer _cue = AudioPlayer(handleInterruptions: false);
  final List<StreamSubscription<Object?>> _subs = [];
  String _perm = '?';
  List<MediaTrack> _tracks = const [];
  int? _current;
  bool _cueRunning = false;
  Timer? _cueTicker;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _subs.add(
      session.interruptionEventStream.listen((e) {
        plog('audio', 'interruption begin=${e.begin} type=${e.type.name}');
        // Conservative default (PRD §6): pause, never auto-resume.
        if (e.begin) _music.pause();
      }),
    );
    _subs.add(
      session.becomingNoisyEventStream.listen((_) {
        plog('audio', 'becomingNoisy (headset unplugged) -> pause music');
        _music.pause();
      }),
    );
    _subs.add(
      session.devicesChangedEventStream.listen((e) {
        plog(
          'audio',
          'devicesChanged +${e.devicesAdded.length} -${e.devicesRemoved.length}',
        );
      }),
    );
    _subs.add(
      _music.playerStateStream.listen((s) {
        plog(
          'audio',
          'music state playing=${s.playing} proc=${s.processingState.name}',
        );
      }),
    );
    _subs.add(
      _music.errorStream.listen((e) {
        plog('audio', 'music error code=${e.code}');
      }),
    );
    final sw = Stopwatch()..start();
    await _cue.setAsset('assets/audio/cue_880hz_120ms.wav');
    plog('audio', 'cue preloaded in ${sw.elapsedMilliseconds}ms');
    _perm = await NativeMedia.permissionStatus();
    plog('media', 'permission=$_perm');
    if (mounted) setState(() {});
  }

  Future<void> _request() async {
    _perm = await NativeMedia.requestPermission();
    plog('media', 'request -> $_perm');
    setState(() {});
  }

  Future<void> _scan() async {
    try {
      final r = await NativeMedia.scan();
      final list = (r['tracks'] as List)
          .cast<Map<Object?, Object?>>()
          .map(MediaTrack.new)
          .toList();
      final keys = list.map((t) => t.sourceKey).toSet();
      plog(
        'media',
        'scan count=${list.length} uniqueKeys=${keys.length} volumes=${r['volumes']} elapsedMs=${r['elapsedMs']}',
      );
      setState(() => _tracks = list);
    } catch (e) {
      plog('media', 'scan failed: $e');
    }
  }

  Future<void> _play(int i) async {
    try {
      final sw = Stopwatch()..start();
      await _music.setAudioSource(AudioSource.uri(Uri.parse(_tracks[i].uri)));
      plog(
        'audio',
        'track#$i loaded in ${sw.elapsedMilliseconds}ms dur=${_music.duration?.inSeconds}s',
      );
      setState(() => _current = i);
      unawaited(_music.play());
    } catch (e) {
      // Missing/corrupt/revoked -> must not crash (PRD §6).
      plog('audio', 'track#$i load failed: ${e.runtimeType}');
    }
  }

  /// Simulates the last 6 s of a focus phase followed by a 6 s break:
  /// music must be paused BEFORE the 5 s cue and stay paused through the break.
  void _runCueTest() {
    if (_cueRunning) return;
    _cueRunning = true;
    final t = DeadlineTimer(
      buildPlan(
        focus: const Duration(seconds: 6),
        breakDuration: const Duration(seconds: 6),
        cycles: 1,
      ),
    );
    t.start(MonoClock.instance.now());
    plog('cue', 'cue test start musicPlaying=${_music.playing}');
    var musicPausedForWarning = false;
    var busy = false;
    _cueTicker = Timer.periodic(const Duration(milliseconds: 50), (
      timer,
    ) async {
      if (busy) return;
      busy = true;
      final now = MonoClock.instance.now();
      final smp = t.sample(now);
      if (smp.inWarning && !musicPausedForWarning) {
        musicPausedForWarning = true;
        final sw = Stopwatch()..start();
        await _music.pause(); // confirmed pause before first cue
        plog(
          'cue',
          'music paused before cue in ${sw.elapsedMilliseconds}ms playing=${_music.playing}',
        );
      }
      if (smp.cue != null) {
        final ideal =
            t.deadline! - Duration(seconds: smp.cue!.secondsRemaining);
        if (_music.playing) {
          plog('cue', 'OVERLAP: music still playing at ${smp.cue}');
        }
        await _cue.seek(Duration.zero);
        unawaited(_cue.play());
        plog(
          'cue',
          '${smp.cue} latenessMs=${(MonoClock.instance.now() - ideal).inMilliseconds}',
        );
      }
      if (smp.phaseChanged) {
        plog(
          'cue',
          'phase -> ${smp.phaseIndex} (${smp.status.name}) musicPlaying=${_music.playing}',
        );
      }
      if (smp.status == TimerStatus.completed) {
        timer.cancel();
        _cueRunning = false;
        plog('cue', 'cue test done');
      }
      busy = false;
    });
  }

  @override
  void dispose() {
    _cueTicker?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _music.dispose();
    _cue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exp 7–8 · Media & audio')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Permission: $_perm'),
                OutlinedButton(
                  onPressed: _request,
                  child: const Text('Request'),
                ),
                OutlinedButton(
                  onPressed: NativeMedia.openAppSettings,
                  child: const Text('App settings'),
                ),
                FilledButton(onPressed: _scan, child: const Text('Scan')),
                FilledButton.tonal(
                  onPressed: _runCueTest,
                  child: const Text('Cue priority test'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      _music.playing ? _music.pause() : _music.play(),
                  child: const Text('Play/Pause'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _tracks.isEmpty
                ? const Center(child: Text('No tracks scanned yet'))
                : ListView.builder(
                    itemCount: _tracks.length,
                    itemBuilder: (_, i) => ListTile(
                      minTileHeight: 56,
                      selected: i == _current,
                      title: Text(
                        _tracks[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_tracks[i].artist} · ${(_tracks[i].durationMs / 1000).round()}s',
                      ),
                      onTap: () => _play(i),
                    ),
                  ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: SizedBox(
              height: 240,
              child: LogView(filter: ['media', 'audio', 'cue']),
            ),
          ),
        ],
      ),
    );
  }
}
