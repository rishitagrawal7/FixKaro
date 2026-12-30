import 'dart:async';

import 'package:flutter/widgets.dart';

/// Repeats [onPoll] only while it is worth the data and battery.
///
/// - Nothing runs while the app is in the background; one poll runs at once when it comes back.
/// - A tick is skipped while [isVisible] is false (pass `() => TickerMode.valuesOf(context).enabled`, which is
///   false under a full-screen page but stays true under a dialog).
/// - The next tick is timed from the end of the last one, so slow 3G never stacks requests.
///
/// Call [start] once and [stop] from dispose, or when the job is finished.
class VisiblePoller with WidgetsBindingObserver {
  VisiblePoller({required this.interval, required this.onPoll, this.isVisible});

  /// Read before every wait, so a screen can back off.
  final Duration Function() interval;
  final Future<void> Function() onPoll;
  final bool Function()? isVisible;

  Timer? _timer;
  bool _busy = false;
  bool _stopped = false;
  bool _foreground = true;
  bool _missed = false;

  bool get isStopped => _stopped;

  void start() {
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  /// Call when the screen may be visible again: a tick skipped while covered runs at once.
  void wake() {
    if (!_missed || _stopped || !_foreground) return;
    _missed = false;
    _timer?.cancel();
    _timer = Timer(Duration.zero, _tick); // not inside the caller's build phase
  }

  /// Restart the wait, for example after [interval] got shorter.
  void reschedule() => _schedule();

  void stop() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (_stopped || !_foreground) return;
    _timer = Timer(interval(), _tick);
  }

  Future<void> _tick() async {
    if (_stopped || _busy) return; // the running poll schedules the next one
    if (!(isVisible?.call() ?? true)) {
      _missed = true;
      return _schedule();
    }
    _missed = false;
    _busy = true;
    try {
      await onPoll();
    } catch (_) {
      // The screen shows its own error; the next tick tries again
    } finally {
      _busy = false;
      _schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_foreground) return;
        _foreground = true;
        unawaited(_tick());
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _foreground = false;
        _timer?.cancel();
        _timer = null;
      case AppLifecycleState.inactive:
        break; // the notification shade or a system dialog: still on screen
    }
  }
}
