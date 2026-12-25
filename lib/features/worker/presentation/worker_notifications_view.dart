import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../data/worker_repository.dart';
import '../domain/worker_notification_model.dart';
import 'worker_task_details_screen.dart';
import '../../../core/services/localization_service.dart';

class WorkerNotificationsView extends StatefulWidget {
  const WorkerNotificationsView({super.key});

  @override
  State<WorkerNotificationsView> createState() => _WorkerNotificationsViewState();
}

class _WorkerNotificationsViewState extends State<WorkerNotificationsView> {
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    var failed = false;
    try {
      await WorkerRepository.instance.fetchNotificationsFromBackend(throwOnError: true);
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final repository = WorkerRepository.instance;

    return ValueListenableBuilder<List<WorkerNotification>>(
      valueListenable: repository.notificationsNotifier,
      builder: (context, notifications, _) {
        return Column(
          children: [
            // Top Action Header
            Container(
              color: FixKaroDesignSystem.cardSurface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr('worker.notifications.partner_alerts_notifications', {'notifications': notifications.length}),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  if (notifications.any((n) => !n.isRead))
                    TextButton.icon(
                      icon: const Icon(Icons.done_all_rounded, size: 16),
                      label: Text(tr('worker.notifications.mark_all_as_read')),
                      onPressed: () {
                        repository.markAllNotificationsAsRead();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(tr('worker.notifications.all_alerts_marked_as')),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),

            // Notifications List
            Expanded(
              child: notifications.isEmpty && _loading
                  ? const Center(child: CircularProgressIndicator())
                  : notifications.isEmpty && _failed
                  ? LoadFailedView(onRetry: _load)
                  : notifications.isEmpty
                  ? Center(
                      child: FixKaroEmptyState(
                        title: tr('worker.notifications.no_notifications'),
                        description: tr('worker.notifications.you_are_all_caught'),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                      itemCount: notifications.length,
                      itemBuilder: (context, index) {
                        final notif = notifications[index];
                        return _buildNotificationCard(context, notif, repository);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    WorkerNotification notif,
    WorkerRepository repository,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: notif.isRead
            ? FixKaroDesignSystem.cardSurface
            : FixKaroTheme.softFawn.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
          side: BorderSide(
            color: notif.isRead
                ? FixKaroDesignSystem.cardBorder
                : FixKaroTheme.softFawn.withValues(alpha: 0.4),
          ),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.all(12),
          onTap: () {
            repository.markNotificationAsRead(notif.id);
            if (notif.relatedTaskId != null) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => WorkerTaskDetailsScreen(taskId: notif.relatedTaskId!),
                ),
              );
            }
          },
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: notif.type.color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(notif.type.icon, color: notif.type.color, size: 20),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  notif.title,
                  style: TextStyle(
                    fontWeight: notif.isRead ? FontWeight.w600 : FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              if (!notif.isRead)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(left: 6),
                  decoration: const BoxDecoration(
                    color: FixKaroTheme.softFawn,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(
                notif.message,
                style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
              ),
              const SizedBox(height: 6),
              Text(
                tr('worker.common.time_date', {'time': '${notif.timestamp.hour.toString().padLeft(2, '0')}:${notif.timestamp.minute.toString().padLeft(2, '0')}', 'date': _formatDate(notif.timestamp)}),
                style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
              ),
            ],
          ),
        ),
      ),
    );
  }


  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    if (dt.day == now.day && dt.month == now.month && dt.year == now.year) {
      return tr('time.today');
    }
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}
