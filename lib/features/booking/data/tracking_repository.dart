import 'package:flutter/foundation.dart';

import '../../../core/services/localization_service.dart';
import '../../profile/data/notification_repository.dart';

enum TrackingStatusState {
  connecting,
  live,
  recent,
  stale,
  offline,
  unavailable,
}

extension TrackingStatusStateX on TrackingStatusState {
  String get displayName {
    switch (this) {
      case TrackingStatusState.connecting:
        return 'Waiting for location';
      case TrackingStatusState.live:
        return 'Live GPS Tracking';
      case TrackingStatusState.recent:
        return 'Recent Location (1-3 min ago)';
      case TrackingStatusState.stale:
        return 'Location Stale (>3 min ago)';
      case TrackingStatusState.offline:
        return 'Professional Offline';
      case TrackingStatusState.unavailable:
        return 'Location Unavailable';
    }
  }

  /// Translated name for showing on screen (`displayName` stays English).
  String get label => tr('tracking_state_$name');

  bool get isTrackingActive =>
      this == TrackingStatusState.live || this == TrackingStatusState.recent;
}

// Backwards compatibility alias
typedef WorkerTrackingStatus = TrackingStatusState;

class TrackingLocation {
  const TrackingLocation({
    required this.latitude,
    required this.longitude,
    this.accuracy = 10.0,
    this.heading = 0.0,
    this.speed = 0.0,
    required this.timestamp,
    this.isOnline = true,
    this.status = TrackingStatusState.live,
  });

  final double latitude;
  final double longitude;
  final double accuracy; // in meters
  final double heading; // 0..360 degrees
  final double speed; // m/s or km/h
  final DateTime timestamp;
  final bool isOnline;
  final TrackingStatusState status;

  /// Validates lat/lng bounds and accuracy
  bool get isValid {
    if (latitude < -90.0 || latitude > 90.0) return false;
    if (longitude < -180.0 || longitude > 180.0) return false;
    if (accuracy < 0) return false;
    return true;
  }

  /// Calculates freshness state based on current timestamp and online flag
  TrackingStatusState computeFreshness({DateTime? relativeTo}) {
    if (!isOnline) return TrackingStatusState.offline;
    if (!isValid) return TrackingStatusState.unavailable;

    final now = relativeTo ?? DateTime.now();
    final diff = now.difference(timestamp);

    if (diff.inSeconds < 30) {
      return TrackingStatusState.live;
    } else if (diff.inMinutes < 3) {
      return TrackingStatusState.recent;
    } else {
      return TrackingStatusState.stale;
    }
  }

  TrackingLocation copyWith({
    double? latitude,
    double? longitude,
    double? accuracy,
    double? heading,
    double? speed,
    DateTime? timestamp,
    bool? isOnline,
    TrackingStatusState? status,
  }) {
    return TrackingLocation(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracy: accuracy ?? this.accuracy,
      heading: heading ?? this.heading,
      speed: speed ?? this.speed,
      timestamp: timestamp ?? this.timestamp,
      isOnline: isOnline ?? this.isOnline,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        'accuracy': accuracy,
        'heading': heading,
        'speed': speed,
        'timestamp': timestamp.toIso8601String(),
        'isOnline': isOnline,
        'status': status.name,
      };

  factory TrackingLocation.fromJson(Map<String, dynamic> json) {
    return TrackingLocation(
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      accuracy: (json['accuracy'] as num?)?.toDouble() ?? 10.0,
      heading: (json['heading'] as num?)?.toDouble() ?? 0.0,
      speed: (json['speed'] as num?)?.toDouble() ?? 0.0,
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'] as String)
          : DateTime.now(),
      isOnline: json['isOnline'] as bool? ?? true,
      status: TrackingStatusState.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => TrackingStatusState.live,
      ),
    );
  }
}

// Backwards compatibility alias
typedef WorkerLocationUpdate = TrackingLocation;

class WorkerTrackingRepository {
  WorkerTrackingRepository._internal();

  static final WorkerTrackingRepository instance =
      WorkerTrackingRepository._internal();

  final ValueNotifier<TrackingLocation?> locationNotifier =
      ValueNotifier<TrackingLocation?>(null);

  final ValueNotifier<TrackingStatusState> statusNotifier =
      ValueNotifier<TrackingStatusState>(TrackingStatusState.connecting);

  String? _activeBookingId;

  void startTrackingSession(String bookingId, String workerId) {
    _activeBookingId = bookingId;
    statusNotifier.value = TrackingStatusState.connecting;

    if (locationNotifier.value == null) {
      // Connect boundary state without injecting fake movement
      statusNotifier.value = TrackingStatusState.connecting;
    } else {
      final currentLoc = locationNotifier.value!;
      statusNotifier.value = currentLoc.computeFreshness();
    }
  }

  void updateRealLocation(TrackingLocation location) {
    final computedStatus = location.computeFreshness();
    final updatedLocation = location.copyWith(status: computedStatus);

    locationNotifier.value = updatedLocation;
    statusNotifier.value = computedStatus;

    if (_activeBookingId != null) {
      NotificationRepository.instance.emitEvent(
        TrackingStatusChangedEvent(_activeBookingId!, computedStatus.displayName),
      );
    }
  }

  void setWorkerOffline({String? bookingId, String workerName = 'Professional'}) {
    statusNotifier.value = TrackingStatusState.offline;

    if (locationNotifier.value != null) {
      locationNotifier.value = locationNotifier.value!.copyWith(
        isOnline: false,
        status: TrackingStatusState.offline,
        timestamp: DateTime.now(),
      );
    }

    final targetBooking = bookingId ?? _activeBookingId;
    if (targetBooking != null) {
      NotificationRepository.instance.emitEvent(
        ProfessionalOfflineEvent(targetBooking, workerName),
      );
    }
  }

  void stopTrackingSession() {
    _activeBookingId = null;
    locationNotifier.value = null;
    statusNotifier.value = TrackingStatusState.unavailable;
  }
}
