import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/design/design_system.dart';
import 'phase_visual.dart';

/// One planned phase at its true length.
@immutable
class SessionSegment {
  const SessionSegment(this.phase, this.length);
  final PhaseVisual phase;
  final Duration length;
}

/// Segmented, to-scale session bar (v0.2): every phase at its real length,
/// focus/break token colours, current segment outlined and filled up to
/// [currentProgress], warning colour in the last five seconds. Repaints only
/// when its inputs change; no animation.
class SessionBar extends StatelessWidget {
  const SessionBar({
    super.key,
    required this.segments,
    required this.currentIndex,
    required this.currentProgress,
    this.warning = false,
    this.height = 10,
  });

  final List<SessionSegment> segments;
  final int currentIndex;

  /// 0..1 through the current segment.
  final double currentProgress;
  final bool warning;
  final double height;

  double get overallProgress {
    final total = segments.fold<int>(0, (a, s) => a + s.length.inMilliseconds);
    if (total == 0) return 0;
    var done = 0;
    for (var i = 0; i < segments.length && i < currentIndex; i++) {
      done += segments[i].length.inMilliseconds;
    }
    if (currentIndex < segments.length) {
      done +=
          (segments[currentIndex].length.inMilliseconds *
                  currentProgress.clamp(0.0, 1.0))
              .round();
    }
    return done / total;
  }

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    return Semantics(
      label: 'Session progress',
      value: '${(overallProgress * 100).round()}%',
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _SessionBarPainter(
            tokens: t,
            segments: segments,
            currentIndex: currentIndex,
            progress: currentProgress.clamp(0.0, 1.0),
            warning: warning,
          ),
        ),
      ),
    );
  }
}

class _SessionBarPainter extends CustomPainter {
  _SessionBarPainter({
    required this.tokens,
    required this.segments,
    required this.currentIndex,
    required this.progress,
    required this.warning,
  });

  final FocusFlowTokens tokens;
  final List<SessionSegment> segments;
  final int currentIndex;
  final double progress;
  final bool warning;

  @override
  void paint(Canvas canvas, Size size) {
    final total = segments.fold<int>(0, (a, s) => a + s.length.inMilliseconds);
    if (total == 0) return;
    const gap = 2.0;
    final usable = size.width - gap * (segments.length - 1);
    final r = Radius.circular(size.height / 2);
    final fill = Paint();
    var x = 0.0;
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      final w = math.max(2.0, usable * s.length.inMilliseconds / total);
      final rect = RRect.fromLTRBR(x, 0, x + w, size.height, r);
      final phaseColor = s.phase.color(tokens);
      if (i < currentIndex) {
        canvas.drawRRect(rect, fill..color = phaseColor);
      } else {
        canvas.drawRRect(rect, fill..color = tokens.surfaceAlt);
        if (i == currentIndex) {
          canvas
            ..save()
            ..clipRRect(rect)
            ..drawRect(
              Rect.fromLTWH(x, 0, w * progress, size.height),
              fill..color = warning ? tokens.warning : phaseColor,
            )
            ..restore();
          canvas.drawRRect(
            rect.deflate(0.75),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = tokens.textPrimary,
          );
        } else if (tokens.isHighContrast) {
          canvas.drawRRect(
            rect.deflate(0.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = tokens.outline,
          );
        }
      }
      x += w + gap;
    }
  }

  @override
  bool shouldRepaint(_SessionBarPainter old) =>
      old.tokens != tokens ||
      old.currentIndex != currentIndex ||
      old.progress != progress ||
      old.warning != warning ||
      !identical(old.segments, segments);
}

/// Up to eight cycle markers (18dp) that fill like a pie through each
/// focus + break, then "+N". Decorative: the caller's "Cycle 2 of 4" text
/// carries the meaning.
class CycleMarkers extends StatelessWidget {
  const CycleMarkers({
    super.key,
    required this.total,
    required this.completed,
    this.currentProgress = 0,
    this.color,
  });

  static const maxShown = 8;
  static const markerSize = 18.0;

  final int total;
  final int completed;

  /// 0..1 through the current cycle.
  final double currentProgress;

  /// Fill colour; defaults to primary (onPrimary on hero cards).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final shown = math.min(total, maxShown);
    final c = color ?? t.primary;
    return ExcludeSemantics(
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < shown; i++)
            CustomPaint(
              size: const Size.square(markerSize),
              painter: _MarkerPainter(
                fill: c,
                track: t.surfaceAlt,
                stroke: t.isHighContrast ? t.outline : c,
                fraction: i < completed
                    ? 1
                    : i == completed
                    ? currentProgress.clamp(0.0, 1.0)
                    : 0,
              ),
            ),
          if (total > maxShown)
            Text(
              '+${total - maxShown}',
              style: text.labelLarge!.copyWith(color: c),
            ),
        ],
      ),
    );
  }
}

class _MarkerPainter extends CustomPainter {
  _MarkerPainter({
    required this.fill,
    required this.track,
    required this.stroke,
    required this.fraction,
  });

  final Color fill;
  final Color track;
  final Color stroke;
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = size.shortestSide / 2;
    canvas.drawCircle(center, radius, Paint()..color = track);
    if (fraction >= 1) {
      canvas.drawCircle(center, radius, Paint()..color = fill);
    } else if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * fraction,
        true,
        Paint()..color = fill,
      );
    }
    canvas.drawCircle(
      center,
      radius - 0.75,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = stroke,
    );
  }

  @override
  bool shouldRepaint(_MarkerPainter old) =>
      old.fraction != fraction ||
      old.fill != fill ||
      old.track != track ||
      old.stroke != stroke;
}
