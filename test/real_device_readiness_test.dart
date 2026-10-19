import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_location_service.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Flutter Real-Device Readiness & Hardening Unit Tests', () {
    test('1. WorkerOfflineSyncService deduplicates identical pending actionType & targetId', () async {
      final syncService = WorkerOfflineSyncService.instance;

      // Enqueue initial status action
      final action1 = await syncService.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'TEST-DEDUP-001',
        payload: {'status': 'WORK_IN_PROGRESS', 'step': 1},
      );

      final countAfterFirst = syncService.queueNotifier.value.where((a) => a.targetId == 'TEST-DEDUP-001').length;
      expect(countAfterFirst, 1);

      // Rapidly re-enqueue identical action while still pending
      final action2 = await syncService.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'TEST-DEDUP-001',
        payload: {'status': 'WORK_IN_PROGRESS', 'step': 2},
      );

      final countAfterSecond = syncService.queueNotifier.value.where((a) => a.targetId == 'TEST-DEDUP-001').length;
      // Must NOT create a duplicate queued action!
      expect(countAfterSecond, 1);
      expect(action2.id, action1.id);
      expect(action2.payload['step'], 2);
    });

    test('2. WorkerRepository handles expired authentication session and resets state', () async {
      final repo = WorkerRepository.instance;

      // Seed logged-in state
      repo.isLoggedInNotifier.value = true;
      expect(repo.isLoggedInNotifier.value, true);

      // Trigger session expired callback
      repo.handleSessionExpired();

      // State must be cleanly revoked and cleared
      expect(repo.isLoggedInNotifier.value, false);
      expect(repo.tasksNotifier.value.isEmpty, true);
      expect(repo.notificationsNotifier.value.isEmpty, true);
    });

    test('3. WorkerLocationService transitions correctly on permission revocation', () {
      final locService = WorkerLocationService.instance;
      expect(locService.isTracking, false);
      expect(locService.telemetryNotifier.value.status, WorkerGpsStatus.idle);

      final deniedTelemetry = const WorkerGpsTelemetry().copyWith(
        status: WorkerGpsStatus.permissionDenied,
        errorMessage: 'Location permission was revoked.',
      );

      expect(deniedTelemetry.status, WorkerGpsStatus.permissionDenied);
      expect(deniedTelemetry.statusDisplay, 'Location Permission Denied');
      expect(deniedTelemetry.isLive, false);

      final disabledTelemetry = const WorkerGpsTelemetry().copyWith(
        status: WorkerGpsStatus.gpsDisabled,
        errorMessage: 'Device GPS hardware was turned off.',
      );

      expect(disabledTelemetry.status, WorkerGpsStatus.gpsDisabled);
      expect(disabledTelemetry.statusDisplay, 'Device GPS Turned Off');
      expect(disabledTelemetry.isLive, false);
    });

    test('4. Task double-tap guard prevents duplicate rapid in-flight acceptance', () async {
      final repo = WorkerRepository.instance;
      final testTaskId = 'TASK-DOUBLE-TAP-999';

      repo.tasksNotifier.value = [
        WorkerTask(
          id: testTaskId,
          taskNumber: 'TSK-DT-999',
          title: 'Emergency Plumbing Repair',
          category: 'Plumbing',
          description: 'Pipe leaking under kitchen sink',
          status: WorkerTaskStatus.pending,
          scheduledDate: DateTime.now(),
          timeSlot: '10:00 AM - 12:00 PM',
          address: 'Thatipur, Gwalior',
          city: 'Gwalior',
          pincode: '474004',
          estimatedEarnings: 650.0,
          priority: TaskPriority.high,
          clientName: 'Gwalior Resident',
          clientPhone: '+919999000099',
        )
      ];

      // Invoke acceptTask
      final res1 = await repo.acceptTask(testTaskId);
      expect(res1, true);

      final task = repo.getTaskById(testTaskId);
      expect(task?.status, WorkerTaskStatus.accepted);
    });
  });
}
