import 'package:flutter/material.dart';
import '../services/worker_offline_sync_service.dart';

class WorkerPendingSyncBanner extends StatelessWidget {
  const WorkerPendingSyncBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<WorkerQueuedAction>>(
      valueListenable: WorkerOfflineSyncService.instance.queueNotifier,
      builder: (context, queue, _) {
        final pending = queue.where((a) => a.syncStatus == WorkerSyncState.pendingSync).toList();
        final failed = queue.where((a) => a.syncStatus == WorkerSyncState.failed).toList();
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
              Icon(
                hasConflict ? Icons.sync_problem_rounded : Icons.cloud_upload_outlined,
                color: textColor,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pending.isNotEmpty)
                      Text(
                        'Pending Sync (${pending.length})',
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    if (hasConflict)
                      Text(
                        failed.first.errorMessage ?? 'Sync conflict detected.',
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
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
                  'Retry Now',
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
