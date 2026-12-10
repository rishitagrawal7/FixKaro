import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../profile/data/notification_repository.dart';
import '../../../../core/services/localization_service.dart';

class CustomerWebNotificationsModal extends StatelessWidget {
  final ValueChanged<String>? onOpenBooking;

  const CustomerWebNotificationsModal({super.key, this.onOpenBooking});

  static Future<void> show(BuildContext context, {ValueChanged<String>? onOpenBooking}) {
    NotificationRepository.instance.syncFromServer();
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 600),
          child: CustomerWebNotificationsModal(onOpenBooking: onOpenBooking),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notificationRepo = NotificationRepository.instance;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.notifications_active_rounded, color: FixKaroDesignSystem.brandNavy, size: 24),
                  const SizedBox(width: 10),
                  Text(
                    tr('notifications'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                ],
              ),
              ValueListenableBuilder<List<FixKaroNotification>>(
                valueListenable: notificationRepo.notificationsNotifier,
                builder: (context, list, _) {
                  if (list.isEmpty) {
                    return IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                      onPressed: () => Navigator.of(context).pop(),
                    );
                  }
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF64748B)),
                        onSelected: (val) {
                          if (val == 'mark_all') {
                            notificationRepo.markAllAsRead();
                          } else if (val == 'clear_all') {
                            notificationRepo.clearAll();
                          }
                        },
                        itemBuilder: (ctx) => [
                          PopupMenuItem(
                            value: 'mark_all',
                            child: Text(tr('web.notifications.mark_all_as_read')),
                          ),
                          PopupMenuItem(
                            value: 'clear_all',
                            child: Text(tr('web.notifications.clear_all')),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: FixKaroDesignSystem.cardBorder, height: 1),
          const SizedBox(height: 12),
          Expanded(
            child: ValueListenableBuilder<List<FixKaroNotification>>(
              valueListenable: notificationRepo.notificationsNotifier,
              builder: (context, notifications, _) {
                if (notifications.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.notifications_off_outlined,
                          size: 48,
                          color: const Color(0xFF64748B).withValues(alpha: 0.4),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr('web.notifications.no_notifications_yet'),
                          style: TextStyle(
                            color: FixKaroDesignSystem.brandNavy,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr('web.notifications.you_will_receive_live_updates'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: notifications.length,
                  separatorBuilder: (ctx, i) => const Divider(color: FixKaroDesignSystem.cardBorder, height: 1),
                  itemBuilder: (ctx, i) {
                    final item = notifications[i];
                    final hasBooking = item.bookingId != null && item.bookingId!.isNotEmpty;
                    return InkWell(
                      onTap: () {
                        notificationRepo.markAsRead(item.id);
                        if (hasBooking) {
                          Navigator.of(context).pop();
                          onOpenBooking?.call(item.bookingId!);
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: item.isRead
                              ? Colors.white
                              : FixKaroDesignSystem.brandNavy.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                shape: BoxShape.circle,
                                border: Border.all(color: FixKaroDesignSystem.cardBorder),
                              ),
                              child: Icon(
                                _getNotificationIcon(item.type),
                                color: FixKaroDesignSystem.brandNavy,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.title,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: item.isRead ? FontWeight.w600 : FontWeight.bold,
                                            color: FixKaroDesignSystem.brandNavy,
                                          ),
                                        ),
                                      ),
                                      if (!item.isRead)
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: FixKaroDesignSystem.brandOrange,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.body,
                                    style: const TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 12,
                                      height: 1.3,
                                    ),
                                  ),
                                  if (hasBooking) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Text(
                                          tr('web.notifications.view_booking', {'bookingId': item.bookingId}),
                                          style: const TextStyle(
                                            color: FixKaroDesignSystem.brandOrange,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Text(
                                    _formatTimestamp(item.timestamp),
                                    style: const TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  IconData _getNotificationIcon(String type) {
    switch (type.toLowerCase()) {
      case 'booking_created':
      case 'booking_schedule_selected':
        return Icons.receipt_long_rounded;
      case 'worker_accepted':
      case 'worker_assigned':
        return Icons.person_pin_circle_rounded;
      case 'worker_en_route':
        return Icons.directions_car_rounded;
      case 'job_started':
        return Icons.build_rounded;
      case 'job_completed':
        return Icons.check_circle_rounded;
      case 'booking_cancelled':
      case 'booking_cancelled_worker':
        return Icons.cancel_rounded;
      case 'booking_status_changed':
        return Icons.update_rounded;
      case 'payment_success':
        return Icons.payments_rounded;
      case 'payment_failed':
        return Icons.payment_rounded;
      case 'refund_initiated':
      case 'refund_completed':
        return Icons.currency_rupee_rounded;
      case 'professional_offline':
      case 'tracking_status_changed':
        return Icons.location_on_rounded;
      case 'address_saved':
      case 'address_update_successful':
        return Icons.home_rounded;
      case 'new_job_assigned':
        return Icons.assignment_ind_rounded;
      case 'settlement_updated':
        return Icons.account_balance_wallet_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inMinutes < 1) return tr('web.notifications.just_now');
    if (diff.inMinutes < 60) return tr('web.notifications.m_ago', {'inMinutes': diff.inMinutes});
    if (diff.inHours < 24) return tr('web.notifications.h_ago', {'inHours': diff.inHours});
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}
