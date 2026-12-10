// test/worker_gps_tracking_test.dart
// Tests for Worker GPS Telemetry, Location Updates, Arrive At Location,
// Stale coordinate filtering, and Tracking State Machine.

import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/tracking_repository.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/services/worker_location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Worker GPS & Tracking Telemetry Layer', () {
    late WorkerRepository repo;
    late WorkerLocationService locationService;
    late WorkerTrackingRepository trackingRepo;

    const testJobId = 'TEST-GPS-BOOKING-001';

    setUp(() async {
      await FixKaroStorageService.instance.init();
      repo = WorkerRepository.instance;
      locationService = WorkerLocationService.instance;
      trackingRepo = WorkerTrackingRepository.instance;

      await repo.logout();
      repo.tasksNotifier.value = [];
      repo.profileNotifier.value = const WorkerProfile();
      locationService.stopTracking();
      trackingRepo.stopTrackingSession();
    });

    tearDown(() {
      locationService.stopTracking();
      trackingRepo.stopTrackingSession();
    });

    test('WorkerLocationService starts in idle standby state', () {
      expect(locationService.isTracking, isFalse);
      expect(locationService.activeTrackingJobId, isNull);
      expect(locationService.telemetryNotifier.value.status, equals(WorkerGpsStatus.idle));
      expect(locationService.telemetryNotifier.value.isLive, isFalse);
    });

    test('WorkerGpsTelemetry displays clean human-readable statuses', () {
      const live = WorkerGpsTelemetry(
        status: WorkerGpsStatus.active,
        latitude: 28.6139,
        longitude: 77.2090,
        accuracy: 8.5,
      );
      expect(live.statusDisplay, contains('±9 m'));
      expect(live.isLive, isTrue);

      const disabled = WorkerGpsTelemetry(status: WorkerGpsStatus.gpsDisabled);
      expect(disabled.statusDisplay, equals('Phone GPS is off'));
      expect(disabled.isLive, isFalse);

      const denied = WorkerGpsTelemetry(status: WorkerGpsStatus.permissionDenied);
      expect(denied.statusDisplay, equals('Location permission denied'));

      const blocked = WorkerGpsTelemetry(status: WorkerGpsStatus.permissionDeniedForever);
      expect(blocked.statusDisplay, equals('Location blocked (open Settings)'));

      const offline = WorkerGpsTelemetry(status: WorkerGpsStatus.networkOffline);
      expect(offline.statusDisplay, equals('Offline (will send later)'));
    });

    test('WorkerLocationService stops tracking cleanly and resets state', () {
      locationService.startTrackingForJob(testJobId);
      expect(locationService.isTracking, isTrue);
      expect(locationService.activeTrackingJobId, equals(testJobId));

      locationService.stopTracking();
      expect(locationService.isTracking, isFalse);
      expect(locationService.activeTrackingJobId, isNull);
      expect(locationService.telemetryNotifier.value.status, equals(WorkerGpsStatus.idle));
    });

    test('WorkerLocationService syncWithTasks automatically starts/stops based on onTheWay status', () {
      final task1 = WorkerTask(
        id: testJobId,
        taskNumber: 'FK-GPS-01',
        title: 'AC Service',
        description: 'Gas Check',
        category: 'AC',
        address: 'Sector 62',
        city: 'Noida',
        pincode: '201301',
        clientName: 'Sunita Sharma',
        clientPhone: '9876543210',
        status: WorkerTaskStatus.accepted,
        estimatedEarnings: 600,
        timeSlot: '10:00 AM - 12:00 PM',
        scheduledDate: DateTime.now(),
        photoUrls: const [],
        timeline: const [],
      );

      // Not on the way -> should not track
      locationService.syncWithTasks([task1]);
      expect(locationService.isTracking, isFalse);

      // Transition to onTheWay -> starts tracking
      final onTheWayTask = task1.copyWith(status: WorkerTaskStatus.onTheWay);
      locationService.syncWithTasks([onTheWayTask]);
      expect(locationService.isTracking, isTrue);
      expect(locationService.activeTrackingJobId, equals(testJobId));

      // Transition to inProgress -> stops tracking
      final inProgressTask = task1.copyWith(status: WorkerTaskStatus.inProgress);
      locationService.syncWithTasks([inProgressTask]);
      expect(locationService.isTracking, isFalse);
    });

    test('WorkerRepository.updateLocation accepts full telemetry and executes safely', () async {
      final result = await repo.updateLocation(
        latitude: 28.5355,
        longitude: 77.3910,
        accuracy: 12.0,
        heading: 180.0,
        speed: 4.5,
        timestamp: DateTime.now(),
        bookingId: testJobId,
      );
      // In unauthenticated test mock, fails gracefully without crashing
      expect(result, isA<bool>());
    });

    test('WorkerRepository.arriveAtLocation updates task timeline and stops GPS tracking', () async {
      final task = WorkerTask(
        id: testJobId,
        taskNumber: 'FK-ARRIVE-01',
        title: 'Refrigerator Repair',
        description: 'Cooling check',
        category: 'Appliance',
        address: 'Connaught Place',
        city: 'Delhi',
        pincode: '110001',
        clientName: 'Deepak Verma',
        clientPhone: '9988776655',
        status: WorkerTaskStatus.onTheWay,
        estimatedEarnings: 450,
        timeSlot: '02:00 PM - 04:00 PM',
        scheduledDate: DateTime.now(),
        photoUrls: const [],
        timeline: const [],
      );
      repo.tasksNotifier.value = [task];
      await locationService.startTrackingForJob(testJobId);
      expect(locationService.isTracking, isTrue);

      final arrived = await repo.arriveAtLocation(testJobId);
      expect(arrived, isTrue);

      // Arrive action stopped GPS tracking immediately
      expect(locationService.isTracking, isFalse);

      final updatedTask = repo.getTaskById(testJobId);
      expect(updatedTask, isNotNull);
      expect(updatedTask!.timeline.any((t) => t.title.contains('Arrived')), isTrue);
    });

    test('TrackingLocation computeFreshness classifies live, recent, and stale samples', () {
      final now = DateTime.now();

      final liveLoc = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: now.subtract(const Duration(seconds: 10)),
        isOnline: true,
      );
      expect(liveLoc.computeFreshness(relativeTo: now), equals(TrackingStatusState.live));

      final recentLoc = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: now.subtract(const Duration(minutes: 2)),
        isOnline: true,
      );
      expect(recentLoc.computeFreshness(relativeTo: now), equals(TrackingStatusState.recent));

      final staleLoc = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: now.subtract(const Duration(minutes: 5)),
        isOnline: true,
      );
      expect(staleLoc.computeFreshness(relativeTo: now), equals(TrackingStatusState.stale));

      final offlineLoc = TrackingLocation(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: now,
        isOnline: false,
      );
      expect(offlineLoc.computeFreshness(relativeTo: now), equals(TrackingStatusState.offline));
    });

    test('WorkerTrackingRepository broadcasts updates and stops sessions cleanly', () {
      trackingRepo.startTrackingSession(testJobId, 'WORKER-001');
      expect(trackingRepo.statusNotifier.value, equals(TrackingStatusState.connecting));

      final liveLoc = TrackingLocation(
        latitude: 19.0760,
        longitude: 72.8777,
        accuracy: 9.0,
        timestamp: DateTime.now(),
        isOnline: true,
        status: TrackingStatusState.live,
      );
      trackingRepo.updateRealLocation(liveLoc);
      expect(trackingRepo.locationNotifier.value?.latitude, equals(19.0760));
      expect(trackingRepo.statusNotifier.value, equals(TrackingStatusState.live));

      trackingRepo.setWorkerOffline();
      expect(trackingRepo.statusNotifier.value, equals(TrackingStatusState.offline));

      trackingRepo.stopTrackingSession();
      expect(trackingRepo.locationNotifier.value, isNull);
      expect(trackingRepo.statusNotifier.value, equals(TrackingStatusState.unavailable));
    });
  });
}
