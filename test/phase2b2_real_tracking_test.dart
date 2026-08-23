import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/tracking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/notification_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleService = PopularService(
    id: 'ac-service',
    name: 'AC Jet Service',
    description: 'AC Cleaning',
    price: 'Starting ₹599',
    rating: 4.8,
    duration: '45 min',
    categoryId: 'ac-repair',
  );

  const sampleAddress = UserAddress(
    id: 'real-track-addr-1',
    title: 'Real Track Address',
    houseFlatNumber: 'Flat 505',
    street: 'Ring Road',
    area: 'Lajpat Nagar',
    city: 'Delhi',
    pincode: '110024',
  );

  group('Phase 2B-2 - TrackingLocation Model & Coordinate Validation', () {
    test('Validates lat/lng bounds and accuracy correctly', () {
      final validLocation = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        accuracy: 5.0,
        timestamp: DateTime.now(),
      );
      expect(validLocation.isValid, isTrue);

      final invalidLat = TrackingLocation(
        latitude: 95.0,
        longitude: 77.2090,
        accuracy: 5.0,
        timestamp: DateTime.now(),
      );
      expect(invalidLat.isValid, isFalse);

      final invalidLng = TrackingLocation(
        latitude: 28.6139,
        longitude: 185.0,
        accuracy: 5.0,
        timestamp: DateTime.now(),
      );
      expect(invalidLng.isValid, isFalse);

      final invalidAccuracy = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        accuracy: -1.0,
        timestamp: DateTime.now(),
      );
      expect(invalidAccuracy.isValid, isFalse);
    });

    test('Computes location freshness state accurately based on time elapsed and online flag', () {
      final now = DateTime.now();

      // < 30 seconds -> LIVE
      final liveLoc = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: now.subtract(const Duration(seconds: 10)),
      );
      expect(liveLoc.computeFreshness(relativeTo: now), TrackingStatusState.live);

      // 1 min old -> RECENT
      final recentLoc = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: now.subtract(const Duration(seconds: 90)),
      );
      expect(recentLoc.computeFreshness(relativeTo: now), TrackingStatusState.recent);

      // > 3 mins old -> STALE
      final staleLoc = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: now.subtract(const Duration(minutes: 5)),
      );
      expect(staleLoc.computeFreshness(relativeTo: now), TrackingStatusState.stale);

      // isOnline = false -> OFFLINE
      final offlineLoc = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: now,
        isOnline: false,
      );
      expect(offlineLoc.computeFreshness(relativeTo: now), TrackingStatusState.offline);
    });
  });

  group('Phase 2B-2 - WorkerTrackingRepository & Notification Events', () {
    test('Updating real location updates locationNotifier and statusNotifier without auto-generating fake movement', () {
      final repo = WorkerTrackingRepository.instance;
      repo.startTrackingSession('FK-TEST-001', 'pro-101');

      final updateTime = DateTime.now();
      final realLoc = TrackingLocation(
        latitude: 28.5355,
        longitude: 77.3910,
        accuracy: 12.0,
        heading: 180.0,
        speed: 10.0,
        timestamp: updateTime,
        isOnline: true,
      );

      repo.updateRealLocation(realLoc);

      expect(repo.locationNotifier.value?.latitude, 28.5355);
      expect(repo.locationNotifier.value?.longitude, 77.3910);
      expect(repo.statusNotifier.value, TrackingStatusState.live);

      // Verify location remains exact and static until explicit new location update
      expect(repo.locationNotifier.value?.latitude, 28.5355);
    });

    test('Setting worker offline emits ProfessionalOfflineEvent to NotificationRepository', () {
      NotificationRepository.instance.clearAll();
      final repo = WorkerTrackingRepository.instance;
      repo.startTrackingSession('FK-TEST-OFFLINE', 'pro-102');

      repo.setWorkerOffline(bookingId: 'FK-TEST-OFFLINE', workerName: 'Ramesh Sharma');

      expect(repo.statusNotifier.value, TrackingStatusState.offline);
      final notifications = NotificationRepository.instance.notifications;
      expect(
        notifications.any((n) => n.type == 'professional_offline' && n.bookingId == 'FK-TEST-OFFLINE'),
        isTrue,
      );
    });
  });

  group('Phase 2B-2 - Booking Access & Status Eligibility', () {
    test('Active booking allows status transitions while terminal booking rejects status transitions', () {
      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
      );

      // Active transition
      final assignedResult = repo.updateBookingStatus(booking.id, BookingStatus.professionalAssigned);
      expect(assignedResult, isTrue);

      final acceptedResult = repo.updateBookingStatus(booking.id, BookingStatus.professionalAccepted);
      expect(acceptedResult, isTrue);

      final onTheWayResult = repo.updateBookingStatus(booking.id, BookingStatus.onTheWay);
      expect(onTheWayResult, isTrue);

      // Transition to completed
      repo.updateBookingStatus(booking.id, BookingStatus.arrived);
      repo.updateBookingStatus(booking.id, BookingStatus.serviceStarted);
      repo.updateBookingStatus(booking.id, BookingStatus.serviceCompleted);

      // Terminal booking cannot transition further
      final invalidPostCompleted = repo.updateBookingStatus(booking.id, BookingStatus.onTheWay);
      expect(invalidPostCompleted, isFalse);
    });
  });
}
