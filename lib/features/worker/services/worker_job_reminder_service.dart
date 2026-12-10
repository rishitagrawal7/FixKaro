import 'dart:async';
import 'package:flutter/foundation.dart';
import '../domain/worker_task_model.dart';

enum WorkerReminderType {
  reminder60m,
  reminder15m,
  lateArrival,
}

class WorkerJobReminder {
  final String taskId;
  final String taskTitle;
  final WorkerReminderType type;
  final int minutesUntilStart;
  final String titleEn;
  final String titleHi;

  const WorkerJobReminder({
    required this.taskId,
    required this.taskTitle,
    required this.type,
    required this.minutesUntilStart,
    required this.titleEn,
    required this.titleHi,
  });
}

class WorkerJobReminderService {
  WorkerJobReminderService._();
  static final WorkerJobReminderService instance = WorkerJobReminderService._();

  final ValueNotifier<List<WorkerJobReminder>> activeRemindersNotifier =
      ValueNotifier<List<WorkerJobReminder>>([]);

  final Set<String> _dispatchedKeys = <String>{};
  Timer? _timer;

  void startPeriodicCheck(List<WorkerTask> Function() taskProvider) {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      evaluateTasks(taskProvider());
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void resetDispatched() {
    _dispatchedKeys.clear();
    activeRemindersNotifier.value = const [];
  }

  List<WorkerJobReminder> evaluateTasks(
    List<WorkerTask> tasks, {
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final newlyTriggered = <WorkerJobReminder>[];

    for (final task in tasks) {
      if (task.status != WorkerTaskStatus.accepted &&
          task.status != WorkerTaskStatus.onTheWay) {
        continue;
      }

      final diffMins = task.scheduledDate.difference(current).inMinutes;
      WorkerReminderType? type;
      String titleEn = '';
      String titleHi = '';

      if (diffMins <= 60 && diffMins > 15) {
        type = WorkerReminderType.reminder60m;
        titleEn = '${task.title} starts in $diffMins min';
        titleHi = '${task.title} $diffMins मिनट में शुरू होगा';
      } else if (diffMins <= 15 && diffMins >= 0) {
        type = WorkerReminderType.reminder15m;
        titleEn = '${task.title} starts in $diffMins min — get ready!';
        titleHi = '${task.title} $diffMins मिनट में शुरू — तैयार रहें!';
      } else if (diffMins < 0 &&
          diffMins >= -180 &&
          task.status == WorkerTaskStatus.accepted) {
        type = WorkerReminderType.lateArrival;
        final lateBy = diffMins.abs();
        titleEn = 'Late arrival warning: ${task.title} ($lateBy min overdue)';
        titleHi = 'देरी चेतावनी: ${task.title} ($lateBy मिनट देर)';
      }

      if (type == null) continue;
      final key = '${task.id}:${type.name}';
      if (_dispatchedKeys.contains(key)) continue;

      _dispatchedKeys.add(key);
      newlyTriggered.add(
        WorkerJobReminder(
          taskId: task.id,
          taskTitle: task.title,
          type: type,
          minutesUntilStart: diffMins,
          titleEn: titleEn,
          titleHi: titleHi,
        ),
      );
    }

    if (newlyTriggered.isNotEmpty) {
      activeRemindersNotifier.value = [
        ...newlyTriggered,
        ...activeRemindersNotifier.value,
      ];
    }
    return newlyTriggered;
  }
}
