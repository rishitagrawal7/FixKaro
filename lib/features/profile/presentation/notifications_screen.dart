import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../booking/presentation/active_booking_tracking_screen.dart';
import '../data/notification_repository.dart';
import '../data/profile_repository.dart';
import '../domain/user_profile_model.dart';
import '../../../core/services/localization_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    NotificationRepository.instance.syncFromServer();
  }

  @override
  Widget build(BuildContext context) {
    final profileRepository = ProfileRepository.instance;
    final notificationRepository = NotificationRepository.instance;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('notifications.notifications')),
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
                    PopupMenuItem(
                      value: 'mark_all',
                      child: Text(tr('notifications.mark_all_as_read')),
                    ),
                  PopupMenuItem(
                    value: 'clear_all',
                    child: Text(tr('notifications.clear_all_notifications')),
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
                              tr('notifications.notification_preferences'),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr('notifications.manage_how_fixkaro_sends_updates'),
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(
                              height: FixKaroDesignSystem.spacingSm,
                            ),
                            SwitchListTile(
                              activeThumbColor: FixKaroTheme.softFawn,
                              title: Text(tr('notifications.push_notifications')),
                              subtitle: Text(
                                tr('notifications.real_time_booking_status_location'),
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
                              title: Text(tr('notifications.email_sms_alerts')),
                              subtitle: Text(
                                tr('notifications.invoices_receipts_promotional_offers'),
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
                    tr('notifications.recent_notifications'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<List<FixKaroNotification>>(
                    valueListenable: notificationRepository.notificationsNotifier,
                    builder: (context, notifications, _) {
                      if (notifications.isEmpty) {
                        return ValueListenableBuilder<({bool loading, bool failed})>(
                          valueListenable: notificationRepository.syncStateNotifier,
                          builder: (context, sync, _) => sync.loading
                              ? const FixKaroListSkeleton()
                              : sync.failed
                                  ? FixKaroErrorState(
                                      key: const Key('notifications_load_failed'),
                                      title: tr('common.load_failed'),
                                      message: tr('common.check_internet'),
                                      onRetry: notificationRepository.syncFromServer,
                                    )
                                  : FixKaroEmptyState(
                                      title: tr('notifications.no_notifications_yet'),
                                      description: tr('notifications.all_caught_up'),
                                      action: IconButton(
                                        tooltip: tr('app.check_again'),
                                        onPressed: notificationRepository.syncFromServer,
                                        icon: const Icon(Icons.refresh_rounded),
                                      ),
                                    ),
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
    if (diff.inMinutes < 1) return tr('notifications.just_now');
    if (diff.inMinutes < 60) return tr('notifications.m_ago', {'n': diff.inMinutes});
    if (diff.inHours < 24) return tr('notifications.h_ago', {'n': diff.inHours});
    return tr('notifications.d_ago', {'n': diff.inDays});
  }
}
