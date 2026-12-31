import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/services/storage_service.dart';
import 'profile_repository.dart';

/// Strongly typed base class for FixKaro Notification Events.
abstract class FixKaroNotificationEvent {
  const FixKaroNotificationEvent();

  String get type;
  String get title;
  String get body;
  String? get bookingId => null;

  /// Unique key to prevent duplicate notifications during UI widget rebuilds.
  String get deduplicationKey => '$type:$title:$body';
}

// -----------------------------------------------------------------------------
// Phase 1 Notification Events
// -----------------------------------------------------------------------------

class LocationPermissionRequiredEvent extends FixKaroNotificationEvent {
  const LocationPermissionRequiredEvent();

  @override
  String get type => 'location_permission_required';

  @override
  String get title => 'Location Permission Needed';

  @override
  String get body =>
      'Please allow location access to auto-detect your service area.';
}

class LocationPermissionDeniedEvent extends FixKaroNotificationEvent {
  const LocationPermissionDeniedEvent();

  @override
  String get type => 'location_permission_denied';

  @override
  String get title => 'Location Access Denied';

  @override
  String get body =>
      'Location permission was denied. Select your city manually or enter a PIN code.';
}

class LocationUnavailableEvent extends FixKaroNotificationEvent {
  const LocationUnavailableEvent({this.reason});

  final String? reason;

  @override
  String get type => 'location_unavailable';

  @override
  String get title => 'Location Service Unavailable';

  @override
  String get body =>
      reason ??
      'Unable to detect GPS location. Select a city manually or enter a PIN code.';
}

class PinLookupFailedEvent extends FixKaroNotificationEvent {
  const PinLookupFailedEvent(this.pincode, {this.reason});

  final String pincode;
  final String? reason;

  @override
  String get type => 'pin_lookup_failed';

  @override
  String get title => 'PIN Code Lookup Failed';

  @override
  String get body =>
      reason ??
      'Failed to resolve PIN code $pincode. Please check and try again.';
}

class AddressSavedEvent extends FixKaroNotificationEvent {
  const AddressSavedEvent(this.addressTitle);

  final String addressTitle;

  @override
  String get type => 'address_saved';

  @override
  String get title => 'Address Saved';

  @override
  String get body => 'Address "$addressTitle" was saved successfully.';
}

class AddressUpdateSuccessfulEvent extends FixKaroNotificationEvent {
  const AddressUpdateSuccessfulEvent(this.addressTitle);

  final String addressTitle;

  @override
  String get type => 'address_update_successful';

  @override
  String get title => 'Address Updated';

  @override
  String get body => 'Address "$addressTitle" was updated successfully.';
}

class AddressUpdateFailedEvent extends FixKaroNotificationEvent {
  const AddressUpdateFailedEvent(this.addressTitle, {required this.reason});

  final String addressTitle;
  final String reason;

  @override
  String get type => 'address_update_failed';

  @override
  String get title => 'Address Action Failed';

  @override
  String get body => 'Unable to save address "$addressTitle": $reason';
}

class BookingCreatedEvent extends FixKaroNotificationEvent {
  const BookingCreatedEvent(this.createdBookingId, this.serviceName);

  final String createdBookingId;
  final String serviceName;

  @override
  String get type => 'booking_created';

  @override
  String get title => 'Booking Confirmed';

  @override
  String get body =>
      'Booking #$createdBookingId for $serviceName has been placed successfully.';

  @override
  String? get bookingId => createdBookingId;
}

class BookingScheduleSelectedEvent extends FixKaroNotificationEvent {
  const BookingScheduleSelectedEvent(
    this.serviceName,
    this.dateStr,
    this.timeSlot,
  );

  final String serviceName;
  final String dateStr;
  final String timeSlot;

  @override
  String get type => 'booking_schedule_selected';

  @override
  String get title => 'Schedule Selected';

  @override
  String get body => 'Schedule set for $serviceName on $dateStr ($timeSlot).';
}

class BookingCancelledEvent extends FixKaroNotificationEvent {
  const BookingCancelledEvent(
    this.cancelledBookingId,
    this.serviceName, {
    this.reason,
  });

  final String cancelledBookingId;
  final String serviceName;
  final String? reason;

  @override
  String get type => 'booking_cancelled';

  @override
  String get title => 'Booking Cancelled';

  @override
  String get body =>
      'Booking #$cancelledBookingId for $serviceName was cancelled${reason != null && reason!.isNotEmpty ? ' ($reason).' : '.'}';

  @override
  String? get bookingId => cancelledBookingId;
}

class BookingStatusChangedEvent extends FixKaroNotificationEvent {
  const BookingStatusChangedEvent(
    this.targetBookingId,
    this.serviceName,
    this.oldStatus,
    this.newStatus,
  );

  final String targetBookingId;
  final String serviceName;
  final String oldStatus;
  final String newStatus;

  @override
  String get type => 'booking_status_changed';

  @override
  String get title => 'Booking Status Updated';

  @override
  String get body =>
      'Booking #$targetBookingId ($serviceName) status updated to $newStatus.';

  @override
  String? get bookingId => targetBookingId;
}

class ProfessionalOfflineEvent extends FixKaroNotificationEvent {
  const ProfessionalOfflineEvent(this.targetBookingId, this.workerName);

  final String targetBookingId;
  final String workerName;

  @override
  String get type => 'professional_offline';

  @override
  String get title => 'Professional Offline';

  @override
  String get body =>
      'Professional $workerName is currently offline for booking #$targetBookingId.';

  @override
  String? get bookingId => targetBookingId;
}

class TrackingStatusChangedEvent extends FixKaroNotificationEvent {
  const TrackingStatusChangedEvent(this.targetBookingId, this.statusText);

  final String targetBookingId;
  final String statusText;

  @override
  String get type => 'tracking_status_changed';

  @override
  String get title => 'Tracking Update';

  @override
  String get body =>
      'Live tracking for booking #$targetBookingId: $statusText.';

  @override
  String? get bookingId => targetBookingId;
}

// -----------------------------------------------------------------------------
// Phase 2 Notification Events — Booking Lifecycle
// -----------------------------------------------------------------------------

class WorkerAssignedEvent extends FixKaroNotificationEvent {
  const WorkerAssignedEvent(this.targetBookingId, this.workerName);

  final String targetBookingId;
  final String workerName;

  @override
  String get type => 'worker_assigned';

  @override
  String get title => 'Professional Assigned';

  @override
  String get body =>
      '$workerName has been assigned to your booking #$targetBookingId.';

  @override
  String? get bookingId => targetBookingId;
}

class WorkerAcceptedEvent extends FixKaroNotificationEvent {
  const WorkerAcceptedEvent(this.targetBookingId, this.workerName);

  final String targetBookingId;
  final String workerName;

  @override
  String get type => 'worker_accepted';

  @override
  String get title => 'Job Accepted';

  @override
  String get body =>
      '$workerName has accepted your booking #$targetBookingId and will arrive soon.';

  @override
  String? get bookingId => targetBookingId;
}

class WorkerEnRouteEvent extends FixKaroNotificationEvent {
  const WorkerEnRouteEvent(this.targetBookingId, this.workerName, {this.eta});

  final String targetBookingId;
  final String workerName;
  final String? eta;

  @override
  String get type => 'worker_en_route';

  @override
  String get title => 'Professional On The Way';

  @override
  String get body => eta != null
      ? '$workerName is heading to your location. ETA: $eta.'
      : '$workerName is on the way to your location for booking #$targetBookingId.';

  @override
  String? get bookingId => targetBookingId;
}

class WorkerArrivedEvent extends FixKaroNotificationEvent {
  const WorkerArrivedEvent(this.targetBookingId, this.workerName);

  final String targetBookingId;
  final String workerName;

  @override
  String get type => 'worker_arrived';

  @override
  String get title => 'Professional Has Arrived';

  @override
  String get body =>
      '$workerName has arrived at your location for booking #$targetBookingId. Please share your start OTP.';

  @override
  String? get bookingId => targetBookingId;
}

class JobStartedEvent extends FixKaroNotificationEvent {
  const JobStartedEvent(this.targetBookingId, this.serviceName);

  final String targetBookingId;
  final String serviceName;

  @override
  String get type => 'job_started';

  @override
  String get title => 'Service Started';

  @override
  String get body =>
      'Your $serviceName service has started for booking #$targetBookingId.';

  @override
  String? get bookingId => targetBookingId;
}

class JobCompletedEvent extends FixKaroNotificationEvent {
  const JobCompletedEvent(this.targetBookingId, this.serviceName, this.amount);

  final String targetBookingId;
  final String serviceName;
  final String amount;

  @override
  String get type => 'job_completed';

  @override
  String get title => 'Service Completed';

  @override
  String get body =>
      'Your $serviceName service (booking #$targetBookingId) has been completed. Total: ₹$amount.';

  @override
  String? get bookingId => targetBookingId;
}

// -----------------------------------------------------------------------------
// Phase 2 Notification Events — Payment & Refund
// -----------------------------------------------------------------------------

class PaymentSuccessEvent extends FixKaroNotificationEvent {
  const PaymentSuccessEvent(this.targetBookingId, this.amount, this.method);

  final String targetBookingId;
  final String amount;
  final String method;

  @override
  String get type => 'payment_success';

  @override
  String get title => 'Payment Successful';

  @override
  String get body =>
      'Payment of ₹$amount via $method for booking #$targetBookingId was successful.';

  @override
  String? get bookingId => targetBookingId;
}

class PaymentFailedEvent extends FixKaroNotificationEvent {
  const PaymentFailedEvent(this.targetBookingId, {this.reason});

  final String targetBookingId;
  final String? reason;

  @override
  String get type => 'payment_failed';

  @override
  String get title => 'Payment Failed';

  @override
  String get body => reason != null && reason!.isNotEmpty
      ? 'Payment for booking #$targetBookingId failed: $reason.'
      : 'Payment for booking #$targetBookingId was not successful. Please retry.';

  @override
  String? get bookingId => targetBookingId;
}

class RefundInitiatedEvent extends FixKaroNotificationEvent {
  const RefundInitiatedEvent(this.targetBookingId, this.amount);

  final String targetBookingId;
  final String amount;

  @override
  String get type => 'refund_initiated';

  @override
  String get title => 'Refund Initiated';

  @override
  String get body =>
      'A refund of ₹$amount for booking #$targetBookingId has been initiated and will reflect in 3–5 business days.';

  @override
  String? get bookingId => targetBookingId;
}

class RefundCompletedEvent extends FixKaroNotificationEvent {
  const RefundCompletedEvent(this.targetBookingId, this.amount);

  final String targetBookingId;
  final String amount;

  @override
  String get type => 'refund_completed';

  @override
  String get title => 'Refund Processed';

  @override
  String get body =>
      'Your refund of ₹$amount for booking #$targetBookingId has been credited to your account.';

  @override
  String? get bookingId => targetBookingId;
}

// -----------------------------------------------------------------------------
// Phase 2 Notification Events — Worker Side
// -----------------------------------------------------------------------------

class NewJobAssignedEvent extends FixKaroNotificationEvent {
  const NewJobAssignedEvent(this.targetBookingId, this.serviceName, {this.scheduledTime});

  final String targetBookingId;
  final String serviceName;
  final String? scheduledTime;

  @override
  String get type => 'new_job_assigned';

  @override
  String get title => 'New Job Assigned';

  @override
  String get body => scheduledTime != null
      ? 'New $serviceName job assigned (booking #$targetBookingId) scheduled for $scheduledTime.'
      : 'A new $serviceName job (booking #$targetBookingId) has been assigned to you.';

  @override
  String? get bookingId => targetBookingId;
}

class BookingCancelledWorkerEvent extends FixKaroNotificationEvent {
  const BookingCancelledWorkerEvent(this.targetBookingId, this.serviceName);

  final String targetBookingId;
  final String serviceName;

  @override
  String get type => 'booking_cancelled_worker';

  @override
  String get title => 'Job Cancelled';

  @override
  String get body =>
      'Booking #$targetBookingId ($serviceName) has been cancelled by the customer.';

  @override
  String? get bookingId => targetBookingId;
}

class SettlementUpdatedEvent extends FixKaroNotificationEvent {
  const SettlementUpdatedEvent(this.targetBookingId, this.netAmount);

  final String targetBookingId;
  final String netAmount;

  @override
  String get type => 'settlement_updated';

  @override
  String get title => 'Settlement Updated';

  @override
  String get body =>
      'Your earnings settlement for booking #$targetBookingId has been updated. Net: ₹$netAmount.';

  @override
  String? get bookingId => targetBookingId;
}

// -----------------------------------------------------------------------------
// Notification Model & Repository
// -----------------------------------------------------------------------------

class FixKaroNotification {
  const FixKaroNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.timestamp,
    this.isRead = false,
    this.bookingId,
  });

  final String id;
  final String title;
  final String body;
  final String type; // e.g. 'address_saved', 'welcome', 'booking_confirmed'
  final DateTime timestamp;
  final bool isRead;
  final String? bookingId;

  FixKaroNotification copyWith({
    String? id,
    String? title,
    String? body,
    String? type,
    DateTime? timestamp,
    bool? isRead,
    String? bookingId,
  }) {
    return FixKaroNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      type: type ?? this.type,
      timestamp: timestamp ?? this.timestamp,
      isRead: isRead ?? this.isRead,
      bookingId: bookingId ?? this.bookingId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'type': type,
        'timestamp': timestamp.toIso8601String(),
        'isRead': isRead,
        'bookingId': bookingId,
      };

  factory FixKaroNotification.fromJson(Map<String, dynamic> json) {
    return FixKaroNotification(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      type: json['type'] as String? ?? 'general',
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'] as String)
          : DateTime.now(),
      isRead: json['isRead'] as bool? ?? false,
      bookingId: json['bookingId'] as String?,
    );
  }
}

class NotificationRepository {
  NotificationRepository._internal() {
    _initDefaultNotifications();
    // Signed in: fetch what happened to the customer's bookings
    ProfileRepository.instance.isLoggedInNotifier.addListener(() {
      if (ProfileRepository.instance.isLoggedInNotifier.value) syncFromServer();
    });
  }

  static const _readKey = 'customer_read_notifications';

  Set<String> get _readIds =>
      ((FixKaroStorageService.instance.getJson(_readKey)?['ids'] as List?) ?? const []).map((e) => '$e').toSet();

  void _saveRead(Iterable<String> ids) =>
      FixKaroStorageService.instance.setJson(_readKey, {'ids': ids.toList()});

  /// customer-notifications.controller.ts: TOLD_STATUSES plus REFUND.
  static const _serverKinds = {
    'CONFIRMED', 'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'COMPLETED', 'CANCELLED', 'PAYMENT_FAILED', 'REFUND',
  };

  /// Adds the server's record of the customer's bookings (status changes and refunds), worded in the
  /// customer's language. Read or unread is remembered on this device. Quietly keeps what is shown
  /// when the server cannot be reached.
  Future<void> syncFromServer() async {
    if (!ProfileRepository.instance.isLoggedInNotifier.value) return;
    syncStateNotifier.value = (loading: true, failed: false);
    try {
      final res = await ApiClient().get(ApiConfig.customerNotifications);
      final list = res is List ? res : (res is Map ? res['data'] : null);
      if (list is! List) throw const FormatException('notifications: not a list');
      final read = _readIds;
      final fromServer = <FixKaroNotification>[
        for (final item in list)
          // A kind this version has no words for, or a refund without its amount, is left out
          if (item is Map &&
              _serverKinds.contains(item['kind']) &&
              (item['kind'] != 'REFUND' || item['amountPaise'] is num))
            FixKaroNotification(
              id: 'srv-${item['id']}',
              title: tr('notif_${item['kind']}_title'),
              body: tr('notif_${item['kind']}_body', {
                'ref': item['bookingReference'] ?? '',
                'amount': (((item['amountPaise'] as num?) ?? 0) / 100).toStringAsFixed(2),
              }),
              type: 'server_${item['kind']}',
              timestamp: DateTime.tryParse('${item['createdAt']}')?.toLocal() ?? DateTime.now(),
              isRead: read.contains('srv-${item['id']}'),
              bookingId: item['bookingId']?.toString(),
            ),
      ];
      final ids = fromServer.map((n) => n.id).toSet();
      final local = notificationsNotifier.value.where((n) => !ids.contains(n.id));
      notificationsNotifier.value = [...fromServer, ...local]
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      syncStateNotifier.value = (loading: false, failed: false);
    } catch (e) {
      debugPrint('NotificationRepository: sync failed: $e');
      syncStateNotifier.value = (loading: false, failed: true);
    }
  }

  /// Lets the screen tell "nothing yet" from "still reading" and "could not read".
  final ValueNotifier<({bool loading, bool failed})> syncStateNotifier = ValueNotifier((loading: false, failed: false));

  static final NotificationRepository instance =
      NotificationRepository._internal();

  final ValueNotifier<List<FixKaroNotification>> notificationsNotifier =
      ValueNotifier<List<FixKaroNotification>>([]);

  /// Deduplication cache to prevent repetitive widget rebuilds from emitting identical notifications.
  final Map<String, DateTime> _lastEmittedEvents = {};

  void _initDefaultNotifications() {
    notificationsNotifier.value = [];
  }

  List<FixKaroNotification> get notifications => notificationsNotifier.value;

  /// Number of notifications the user has not yet read.
  int get unreadCount => notificationsNotifier.value.where((n) => !n.isRead).length;


  /// Emit a strongly-typed event, adding it to notification history while ignoring rapid duplicates.
  void emitEvent(FixKaroNotificationEvent event) {
    final now = DateTime.now();
    final key = event.deduplicationKey;

    // Check duplicate emission within 3 seconds
    if (_lastEmittedEvents.containsKey(key)) {
      final lastTime = _lastEmittedEvents[key]!;
      if (now.difference(lastTime) < const Duration(seconds: 3)) {
        return;
      }
    }
    _lastEmittedEvents[key] = now;

    addNotification(
      title: event.title,
      body: event.body,
      type: event.type,
      bookingId: event.bookingId,
    );

    _deliverExternalPush(event);
  }

  /// External push delivery integration boundary placeholder.
  ///
  /// Connects to Firebase Cloud Messaging (FCM) / APNs when remote push backend is configured.
  void _deliverExternalPush(FixKaroNotificationEvent event) {
    debugPrint(
      '[External Push Delivery Integration Boundary] Dispatched push event type: ${event.type}',
    );
  }

  void addNotification({
    required String title,
    required String body,
    required String type,
    String? bookingId,
  }) {
    final newNotif = FixKaroNotification(
      id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      body: body,
      type: type,
      timestamp: DateTime.now(),
      isRead: false,
      bookingId: bookingId,
    );
    final current = List<FixKaroNotification>.from(notificationsNotifier.value);
    current.insert(0, newNotif);
    notificationsNotifier.value = current;
  }

  void markAsRead(String notificationId) {
    final current = List<FixKaroNotification>.from(notificationsNotifier.value);
    final index = current.indexWhere((n) => n.id == notificationId);
    if (index != -1) {
      current[index] = current[index].copyWith(isRead: true);
      notificationsNotifier.value = current;
      if (notificationId.startsWith('srv-')) _saveRead({..._readIds, notificationId});
    }
  }

  void markAllAsRead() {
    final current = List<FixKaroNotification>.from(notificationsNotifier.value);
    for (var i = 0; i < current.length; i++) {
      current[i] = current[i].copyWith(isRead: true);
    }
    notificationsNotifier.value = current;
    _saveRead({..._readIds, ...current.map((n) => n.id).where((id) => id.startsWith('srv-'))});
  }

  void clearAll() {
    _lastEmittedEvents.clear();
    notificationsNotifier.value = [];
  }
}
