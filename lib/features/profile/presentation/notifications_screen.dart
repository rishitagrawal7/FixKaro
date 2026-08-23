import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../booking/presentation/active_booking_tracking_screen.dart';
import '../data/notification_repository.dart';
import '../data/profile_repository.dart';
import '../domain/user_profile_model.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profileRepository = ProfileRepository.instance;
    final notificationRepository = NotificationRepository.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          ValueListenableBuilder<List<FixKaroNotification>>(
            valueListenable: notificationRepository.notificationsNotifier,
            builder: (context, notifications, _) {
              if (notifications.isEmpty) return const SizedBox.shrink();
              final hasUnread = notifications.any((n) => !n.isRead);
              return PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'mark_all') {
                    notificationRepository.markAllAsRead();
                  } else if (value == 'clear_all') {
                    notificationRepository.clearAll();
                  }
                },
                itemBuilder: (context) => [
                  if (hasUnread)
                    const PopupMenuItem(
                      value: 'mark_all',
                      child: Text('Mark all as read'),
                    ),
                  const PopupMenuItem(
                    value: 'clear_all',
                    child: Text('Clear all notifications'),
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ValueListenableBuilder<UserProfile>(
                    valueListenable: profileRepository.profileNotifier,
                    builder: (context, profile, _) {
                      return FixKaroSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Notification Preferences',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Manage how FixKaro sends updates and offers.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(
                              height: FixKaroDesignSystem.spacingSm,
                            ),
                            SwitchListTile(
                              activeThumbColor: FixKaroTheme.softFawn,
                              title: const Text('Push Notifications'),
                              subtitle: const Text(
                                'Real-time booking status & location alerts',
                              ),
                              value: profile.notificationsEnabled,
                              onChanged: (val) {
                                profileRepository.updatePreferences(
                                  notificationsEnabled: val,
                                );
                              },
                            ),
                            SwitchListTile(
                              activeThumbColor: FixKaroTheme.softFawn,
                              title: const Text('Email & SMS Alerts'),
                              subtitle: const Text(
                                'Invoices, receipts, & promotional offers',
                              ),
                              value: profile.emailUpdatesEnabled,
                              onChanged: (val) {
                                profileRepository.updatePreferences(
                                  emailUpdatesEnabled: val,
                                );
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingXl),
                  Text(
                    'Recent Notifications',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<List<FixKaroNotification>>(
                    valueListenable: notificationRepository.notificationsNotifier,
                    builder: (context, notifications, _) {
                      if (notifications.isEmpty) {
                        return const FixKaroEmptyState(
                          title: 'No Notifications Yet',
                          description:
                              'You\'re all caught up! You will receive real-time location and service updates here.',
                        );
                      }

                      return Column(
                        children: notifications.map((notif) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: FixKaroSectionCard(
                              padding: const EdgeInsets.all(12),
                              child: InkWell(
                                onTap: () {
                                  if (!notif.isRead) {
                                    notificationRepository.markAsRead(notif.id);
                                  }
                                  if (notif.bookingId != null &&
                                      notif.bookingId!.isNotEmpty) {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ActiveBookingTrackingScreen(
                                          bookingId: notif.bookingId!,
                                        ),
                                      ),
                                    );
                                  }
                                },
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: notif.isRead
                                            ? FixKaroDesignSystem.softSand
                                            : FixKaroDesignSystem.heroSurface,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        _getNotificationIcon(notif.type),
                                        size: 20,
                                        color: FixKaroTheme.softFawn,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  notif.title,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelLarge
                                                      ?.copyWith(
                                                        fontWeight: notif.isRead
                                                            ? FontWeight.w500
                                                            : FontWeight.bold,
                                                      ),
                                                ),
                                              ),
                                              if (!notif.isRead)
                                                Container(
                                                  width: 8,
                                                  height: 8,
                                                  decoration: const BoxDecoration(
                                                    color: FixKaroTheme.softFawn,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            notif.body,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            _formatTimeAgo(notif.timestamp),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: FixKaroTheme.mutedText,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static IconData _getNotificationIcon(String type) {
    switch (type) {
      case 'location_permission_required':
      case 'location_permission_denied':
      case 'location_unavailable':
      case 'pin_lookup_failed':
        return Icons.location_off_rounded;
      case 'address_saved':
      case 'address_update_successful':
        return Icons.location_on_rounded;
      case 'address_update_failed':
        return Icons.warning_amber_rounded;
      case 'booking_created':
        return Icons.check_circle_outline_rounded;
      case 'booking_cancelled':
        return Icons.cancel_outlined;
      case 'booking_status_changed':
      case 'tracking_status_changed':
        return Icons.local_shipping_outlined;
      case 'booking_schedule_selected':
        return Icons.calendar_today_rounded;
      case 'professional_offline':
        return Icons.person_off_outlined;
      case 'welcome':
        return Icons.handshake_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  static String _formatTimeAgo(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
