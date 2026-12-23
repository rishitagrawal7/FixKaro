import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/worker_task_model.dart';

/// What changed for the worker between two task lists.
enum WorkerJobChangeKind { newOffer, removed, rescheduled }

class WorkerJobChange {
  const WorkerJobChange(this.kind, this.task);
  final WorkerJobChangeKind kind;

  /// The task as it was before (removed) or as it is now (new offer, rescheduled).
  final WorkerTask task;
}

const _activeStatuses = {
  WorkerTaskStatus.accepted,
  WorkerTaskStatus.onTheWay,
  WorkerTaskStatus.inProgress,
};

/// Compares two task lists: new offers, jobs taken away from the worker
/// (cancelled by the customer or admin, or given to someone else) and jobs whose time moved.
/// Pure, so it can be tested without timers.
List<WorkerJobChange> diffWorkerJobs(List<WorkerTask> before, List<WorkerTask> after) {
  final oldById = {for (final t in before) t.id: t};
  final newById = {for (final t in after) t.id: t};
  final changes = <WorkerJobChange>[];
  for (final t in after) {
    final old = oldById[t.id];
    if (old == null) {
      if (t.status == WorkerTaskStatus.pending || t.status == WorkerTaskStatus.accepted) {
        changes.add(WorkerJobChange(WorkerJobChangeKind.newOffer, t));
      }
      continue;
    }
    if (_activeStatuses.contains(old.status) && t.status == WorkerTaskStatus.rejected) {
      changes.add(WorkerJobChange(WorkerJobChangeKind.removed, old));
    } else if (_activeStatuses.contains(t.status) && !old.scheduledDate.isAtSameMomentAs(t.scheduledDate)) {
      changes.add(WorkerJobChange(WorkerJobChangeKind.rescheduled, t));
    }
  }
  for (final old in before) {
    if (!newById.containsKey(old.id) && _activeStatuses.contains(old.status)) {
      changes.add(WorkerJobChange(WorkerJobChangeKind.removed, old));
    }
  }
  return changes;
}

/// Refreshes the worker's jobs every [interval] while the app is in front, the worker is
/// signed in and online (PJ-01: new offers reach the worker even when FCM push is not set up),
/// and reports what changed (PJ-03: cancel, reassign and reschedule are noticed).
///
/// One refresh at a time; a slow network never stacks requests.
class WorkerJobPoller {
  WorkerJobPoller({
    required this.readTasks,
    required this.refresh,
    required this.shouldPoll,
    required this.onChanges,
    this.interval = const Duration(seconds: 25),
    this.playAlert,
  });

  final List<WorkerTask> Function() readTasks;
  final Future<void> Function() refresh;
  final bool Function() shouldPoll;
  final void Function(List<WorkerJobChange> changes) onChanges;
  final Duration interval;

  /// Sound and vibration for a new offer; defaults to the system alert.
  final Future<void> Function()? playAlert;

  Timer? _timer;
  bool _busy = false;
  bool _primed = false;

  bool get isRunning => _timer != null;

  void start() {
    _timer ??= Timer.periodic(interval, (_) => tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// One poll. Public so the screen can poll at once when the app comes back to the front.
  Future<void> tick() async {
    if (_busy || !shouldPoll()) return;
    _busy = true;
    try {
      final before = List<WorkerTask>.of(readTasks());
      await refresh();
      // The first look after sign-in, with nothing loaded yet, only learns the list: no alert for old jobs
      final firstLook = !_primed && before.isEmpty;
      _primed = true;
      if (firstLook) return;
      final changes = diffWorkerJobs(before, readTasks());
      if (changes.isEmpty) return;
      if (changes.any((c) => c.kind == WorkerJobChangeKind.newOffer)) {
        await (playAlert ?? _defaultAlert)();
      }
      onChanges(changes);
    } catch (_) {
      // A failed poll waits for the next tick; the screens show their own offline state
    } finally {
      _busy = false;
    }
  }

  static Future<void> _defaultAlert() async {
    try {
      await SystemSound.play(SystemSoundType.alert);
      await HapticFeedback.heavyImpact();
    } catch (_) {}
  }
}
