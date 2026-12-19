import 'dart:async';

import 'package:flutter/scheduler.dart';

/// Coalesces synchronous notifications received while widgets are building.
/// The callback also contains UI effects (dialogs/navigation), so defer it whole.
///
/// [coalesceWindow]: outside a build, bursts of notifications (a flood of chat
/// messages, speaking/level events …) are merged into one callback per window
/// instead of rebuilding the whole room for every single message. A plain
/// [Timer] is used (not a frame callback) so the work still runs while the
/// app is in the background with frames paused.
class BuildSafeCallback {
  BuildSafeCallback({this.coalesceWindow = Duration.zero});

  final Duration coalesceWindow;

  bool _pending = false;
  bool _disposed = false;
  Timer? _timer;

  void run(void Function() callback) {
    if (_disposed || _pending) return;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks ||
        scheduler.schedulerPhase == SchedulerPhase.midFrameMicrotasks) {
      _pending = true;
      scheduler.addPostFrameCallback((_) {
        _pending = false;
        if (!_disposed) callback();
      });
      scheduler.ensureVisualUpdate();
      return;
    }
    if (coalesceWindow > Duration.zero) {
      _pending = true;
      _timer = Timer(coalesceWindow, () {
        _timer = null;
        _pending = false;
        if (!_disposed) callback();
      });
      return;
    }
    callback();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}
