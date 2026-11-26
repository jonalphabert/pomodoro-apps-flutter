import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/orientation_port.dart';
import '../providers.dart';

/// Serialises orientation requests from routes. The most recent live
/// request wins; releasing it restores the previous one (or no preference).
/// Calls to the platform never overlap, and a superseded request is skipped,
/// so a disposed route can never leave its orientation behind.
class OrientationController {
  OrientationController(this._port, this._logger);

  final OrientationPort _port;
  final AppLogger _logger;
  final Map<Object, OrientationPreference> _requests = {};
  Future<void> _tail = Future<void>.value();
  OrientationPreference? _applied;

  OrientationPreference get desired =>
      _requests.isEmpty ? OrientationPreference.any : _requests.values.last;

  void request(Object owner, OrientationPreference preference) {
    if (_requests[owner] == preference && identical(_lastOwner, owner)) return;
    _requests
      ..remove(owner)
      ..[owner] = preference;
    _sync();
  }

  void release(Object owner) {
    if (_requests.remove(owner) != null) _sync();
  }

  Object? get _lastOwner => _requests.isEmpty ? null : _requests.keys.last;

  /// Completes when every queued platform call finished (tests).
  Future<void> get settled => _tail;

  void _sync() {
    _tail = _tail.then((_) async {
      final want = desired;
      if (want == _applied) return;
      try {
        await _port.apply(want);
        _applied = want;
      } catch (e) {
        // Orientation is a preference; layouts stay adaptive.
        _logger.warning('orientation', 'preference not applied', e);
      }
    });
  }
}

final orientationPortProvider = Provider<OrientationPort>(
  (ref) => const SystemOrientationPort(),
);

final orientationControllerProvider = Provider<OrientationController>(
  (ref) => OrientationController(
    ref.watch(orientationPortProvider),
    ref.watch(appLoggerProvider),
  ),
);

/// Requests [phone] while mounted, on phones only (shortest side < 600dp).
/// Large screens get no preference: they must adapt (and Android 16+
/// ignores the request there anyway). Never called from `build`.
class PreferredOrientation extends ConsumerStatefulWidget {
  const PreferredOrientation({
    super.key,
    required this.phone,
    required this.child,
  });

  final OrientationPreference phone;
  final Widget child;

  @override
  ConsumerState<PreferredOrientation> createState() =>
      _PreferredOrientationState();
}

class _PreferredOrientationState extends ConsumerState<PreferredOrientation> {
  late final OrientationController _controller = ref.read(
    orientationControllerProvider,
  );
  OrientationPreference? _requested;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(PreferredOrientation old) {
    super.didUpdateWidget(old);
    if (old.phone != widget.phone) _update();
  }

  void _update() {
    final large =
        MediaQuery.sizeOf(context).shortestSide >= AppBreakpoints.expandedWidth;
    final want = large ? OrientationPreference.any : widget.phone;
    if (want == _requested) return;
    _requested = want;
    _controller.request(this, want);
  }

  @override
  void dispose() {
    _controller.release(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
