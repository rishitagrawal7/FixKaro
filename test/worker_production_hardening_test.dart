import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Worker Production Hardening & Resilience Tests', () {
    late WorkerRepository repository;
    late WorkerOfflineSyncService syncService;

    setUp(() {
      repository = WorkerRepository.instance;
      syncService = WorkerOfflineSyncService.instance;
      syncService.queueNotifier.value = [];
    });

    tearDown(() {
      repository.tasksNotifier.value = [];
      syncService.queueNotifier.value = [];
    });

    test('1. WorkerOfflineSyncService enqueues and tracks sync states correctly', () async {
      expect(syncService.pendingCount, equals(0));
      expect(syncService.hasPending, isFalse);

      final action = await syncService.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'job-test-sync-1',
        payload: {'status': 'WORKER_EN_ROUTE'},
      );

      expect(action.syncStatus, equals(WorkerSyncState.pendingSync));
      expect(syncService.pendingCount, equals(1));
      expect(syncService.hasPending, isTrue);

      final state = syncService.getSyncStateForTask('job-test-sync-1');
      expect(state, equals(WorkerSyncState.pendingSync));
    });

    test('2. WorkerOfflineSyncService handles failed sync states and records errors', () async {
      final action = await syncService.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'job-test-fail-1',
        payload: {'status': 'COMPLETED'},
      );

      // Simulate failure on fatal server rejection
      action.syncStatus = WorkerSyncState.failed;
      action.errorMessage = 'Cannot complete job: direct transition from ASSIGNED is forbidden.';
      syncService.queueNotifier.value = [action];

      expect(syncService.getSyncStateForTask('job-test-fail-1'), equals(WorkerSyncState.failed));
      expect(
        syncService.getFailureMessageForTask('job-test-fail-1'),
        contains('direct transition from ASSIGNED is forbidden'),
      );

      // Retry resets status back to pendingSync
      syncService.retryFailedAction(action.id);
      expect(syncService.getSyncStateForTask('job-test-fail-1'), equals(WorkerSyncState.pendingSync));
    });

    testWidgets('3. WorkerTaskDetailsScreen renders Sync status badge and failure banner', (tester) async {
      final testTask = WorkerTask(
        id: 'task-hardening-ui-1',
        taskNumber: 'BK-HARD-101',
        title: 'AC Gas Refill & High Pressure Wash',
        description: 'Complete inspection and refill.',
        category: 'AC Service',
        status: WorkerTaskStatus.accepted,
        priority: TaskPriority.high,
        clientName: 'Sunita Sharma',
        clientPhone: '+91 98765 43210',
        address: 'Flat 101, Sky Towers',
        city: 'Delhi',
        pincode: '110001',
        scheduledDate: DateTime.now(),
        timeSlot: '11:00 AM - 12:00 PM',
        estimatedEarnings: 650.0,
      );

      repository.tasksNotifier.value = [testTask];

      // Add a pending sync action directly for this task
      final pendingAction = WorkerQueuedAction(
        id: 'action-pending-ui',
        actionType: 'UPDATE_JOB_STATUS',
        targetId: testTask.id,
        payload: {'status': 'WORKER_EN_ROUTE'},
        createdAt: DateTime.now(),
        syncStatus: WorkerSyncState.pendingSync,
      );
      syncService.queueNotifier.value = [pendingAction];

      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: WorkerTaskDetailsScreen(taskId: testTask.id),
        ),
      );
      await tester.pumpAndSettle();

      // Verify task title and earnings
      expect(find.text('AC Gas Refill & High Pressure Wash'), findsOneWidget);
      expect(find.text('Earnings: ₹650'), findsOneWidget);

      // Verify Pending Sync badge is rendered
      expect(find.text('Pending Sync'), findsOneWidget);

      // Now simulate a failed action and check error banner
      final failedAction = WorkerQueuedAction(
        id: 'action-fail-ui',
        actionType: 'UPDATE_JOB_STATUS',
        targetId: testTask.id,
        payload: {'status': 'COMPLETED'},
        createdAt: DateTime.now(),
        syncStatus: WorkerSyncState.failed,
        errorMessage: 'Invalid OTP code provided.',
      );
      syncService.queueNotifier.value = [failedAction];
      await tester.pumpAndSettle();

      expect(find.text('Sync Failed'), findsOneWidget);
      expect(find.text('Sync issue: Invalid OTP code provided.'), findsOneWidget);
    });
  });
}
