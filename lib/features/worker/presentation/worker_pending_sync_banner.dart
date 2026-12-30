import '../data/worker_repository.dart';
import 'package:flutter/material.dart';
import '../services/worker_offline_sync_service.dart';
import '../../../core/services/localization_service.dart';

class WorkerPendingSyncBanner extends StatelessWidget {
  const WorkerPendingSyncBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<WorkerQueuedAction>>(
      valueListenable: WorkerOfflineSyncService.instance.queueNotifier,
      builder: (context, queue, _) {
        final pending = queue.where((a) => a.syncStatus == WorkerSyncState.pendingSync).toList();
        final failed = queue.where((a) => a.syncStatus == WorkerSyncState.failed).toList();
        final sync = WorkerOfflineSyncService.instance;
        final notice = failed.where((a) => a.notice).firstOrNull;
        if (notice != null || sync.needsRefresh) {
          final ref = notice == null ? null : WorkerRepository.instance.getTaskById(notice.targetId)?.taskNumber;
          return Material(
            color: const Color(0xFFFFF3E0),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          if (notice != null) notice.message(ref == '' ? null : ref),
                          if (sync.needsRefresh) tr('worker.sync.unconfirmed'),
                        ].join('\n'),
                        style: const TextStyle(color: Color(0xFF702B00)),
                      ),
                    ),
                    if (notice != null)
                      TextButton(onPressed: () => sync.acknowledge(notice.id), child: Text(tr('worker.sync.ack')))
                    else
                      IconButton(
                        tooltip: tr('worker.pending_sync_banner.retry_now'),
                        icon: const Icon(Icons.refresh),
                        onPressed: WorkerRepository.instance.refreshTasksFromBackend,
                      ),
                  ],
                ),
              ),
            ),
          );
        }
        if (pending.isEmpty && failed.isEmpty) {
          return const SizedBox.shrink();
        }

        final hasConflict = failed.isNotEmpty;
        final bgColor = hasConflict ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB);
        final borderColor = hasConflict ? const Color(0xFFFCA5A5) : const Color(0xFFFCD34D);
        final textColor = hasConflict ? const Color(0xFF991B1B) : const Color(0xFF92400E);

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Icon(hasConflict ? Icons.sync_problem_rounded : Icons.cloud_upload_outlined, color: textColor, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pending.isNotEmpty)
                      Text(
                        tr('worker.pending_sync_banner.pending_sync_pending', {'pending': pending.length}),
                        style: TextStyle(color: textColor, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    if (hasConflict)
                      Text(
                        failed.first.errorMessage ?? tr('worker.pending_sync_banner.sync_conflict_detected'),
                        style: TextStyle(color: textColor, fontWeight: FontWeight.w600, fontSize: 12),
                      ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  for (final f in failed) {
                    WorkerOfflineSyncService.instance.retryFailedAction(f.id);
                  }
                  WorkerOfflineSyncService.instance.processQueue(ignoreBackoff: true);
                },
                child: Text(
                  tr('worker.pending_sync_banner.retry_now'),
                  style: TextStyle(color: textColor, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
