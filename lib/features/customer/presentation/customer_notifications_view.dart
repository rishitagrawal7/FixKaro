import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../profile/data/notification_repository.dart';
import '../../booking/presentation/active_booking_tracking_screen.dart';

class CustomerNotificationsView extends StatelessWidget {
  const CustomerNotificationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = NotificationRepository.instance;
    return ValueListenableBuilder<List<FixKaroNotification>>(
      valueListenable: repo.notificationsNotifier,
      builder: (context, notifications, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Notifications'),
            actions: [
              if (notifications.any((n) => !n.isRead))
                TextButton.icon(
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: const Text('Mark all read'),
                  onPressed: () {
                    repo.markAllAsRead();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('All notifications marked as read.'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                ),
            ],
          ),
          body: SafeArea(
            child: notifications.isEmpty
                ? const FixKaroEmptyState(
                    title: 'No notifications yet',
                    description:
                        'Booking updates and service alerts will appear here.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: notifications.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (context, i) {
                      final n = notifications[i];
                      return _NotificationTile(
                        notification: n,
                        onTap: () {
                          repo.markAsRead(n.id);
                          if (n.bookingId != null && n.bookingId!.isNotEmpty) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ActiveBookingTrackingScreen(
                                  bookingId: n.bookingId!,
                                ),
                              ),
                            );
                          }
                        },
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.onTap,
  });

  final FixKaroNotification notification;
  final VoidCallback onTap;

  IconData get _icon {
    switch (notification.type) {
      case 'booking_created':
        return Icons.check_circle_outline_rounded;
      case 'booking_cancelled':
      case 'booking_cancelled_worker':
        return Icons.cancel_outlined;
      case 'worker_assigned':
      case 'new_job_assigned':
        return Icons.person_pin_rounded;
      case 'worker_accepted':
        return Icons.handshake_outlined;
      case 'worker_en_route':
        return Icons.directions_bike_rounded;
      case 'job_started':
        return Icons.build_circle_outlined;
      case 'job_completed':
        return Icons.verified_rounded;
      case 'payment_success':
        return Icons.payments_outlined;
      case 'payment_failed':
        return Icons.error_outline_rounded;
      case 'refund_initiated':
      case 'refund_completed':
        return Icons.currency_rupee_rounded;
      case 'settlement_updated':
        return Icons.account_balance_wallet_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  Color _iconColor(BuildContext context) {
    switch (notification.type) {
      case 'job_completed':
      case 'payment_success':
      case 'refund_completed':
        return FixKaroDesignSystem.successGreen;
      case 'booking_cancelled':
      case 'booking_cancelled_worker':
      case 'payment_failed':
        return FixKaroDesignSystem.errorRose;
      case 'refund_initiated':
      case 'settlement_updated':
        return Colors.amber.shade700;
      default:
        return FixKaroTheme.softFawn;
    }
  }

  String _formattedTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;
    return Material(
      color: unread
          ? FixKaroTheme.softFawn.withValues(alpha: 0.07)
          : FixKaroDesignSystem.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        side: BorderSide(
          color: unread
              ? FixKaroTheme.softFawn.withValues(alpha: 0.35)
              : FixKaroDesignSystem.cardBorder,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _iconColor(context).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(_icon, color: _iconColor(context), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            style: TextStyle(
                              fontWeight:
                                  unread ? FontWeight.bold : FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (unread)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(left: 6, top: 3),
                            decoration: const BoxDecoration(
                              color: FixKaroTheme.softFawn,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      notification.body,
                      style: const TextStyle(
                        fontSize: 13,
                        color: FixKaroTheme.mutedText,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _formattedTime(notification.timestamp),
                      style: const TextStyle(
                        fontSize: 11,
                        color: FixKaroTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              if (notification.bookingId != null)
                const Padding(
                  padding: EdgeInsets.only(left: 4, top: 10),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: FixKaroTheme.mutedText,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
