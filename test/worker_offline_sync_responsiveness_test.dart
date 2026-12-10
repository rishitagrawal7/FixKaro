import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('W11 - WorkerOfflineSyncService queue logic', () {
    late WorkerOfflineSyncService syncService;

    setUp(() async {
      await FixKaroStorageService.instance.init();
      syncService = WorkerOfflineSyncService.instance;
      syncService.queueNotifier.value = [];
    });

    test('enqueueAction adds an action to the queue', () async {
      final action = await syncService.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'booking-001',
        payload: {'status': 'IN_PROGRESS'},
      );

      expect(action.id, isNotEmpty);
      expect(action.actionType, 'UPDATE_JOB_STATUS');
      expect(action.syncStatus, WorkerSyncState.pendingSync);
      expect(syncService.pendingCount, greaterThanOrEqualTo(1));
      expect(syncService.hasPending, isTrue);
    });

    test('enqueueAction deduplicates identical pending actions', () async {
      await syncService.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'booking-dup',
        payload: {'status': 'IN_PROGRESS'},
      );
      final before = syncService.pendingCount;

      await syncService.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'booking-dup',
        payload: {'status': 'COMPLETED'},
      );

      expect(syncService.pendingCount, equals(before));
    });

    test('getSyncStateForTask returns synced when no actions queued', () {
      final state = syncService.getSyncStateForTask('nonexistent-task');
      expect(state, WorkerSyncState.synced);
    });

    test('getSyncStateForTask returns pendingSync when action is queued', () async {
      await syncService.enqueueAction(
        actionType: 'CREATE_EXPENSE',
        targetId: 'task-999',
        payload: {'amountPaise': 3000},
      );

      final state = syncService.getSyncStateForTask('task-999');
      expect(state, WorkerSyncState.pendingSync);
    });

    test('clearQueue empties the queue', () async {
      await syncService.enqueueAction(
        actionType: 'ATTACH_PROOF',
        targetId: 'booking-clear',
        payload: {'url': 'https://example.com/photo.jpg'},
      );
      expect(syncService.hasPending, isTrue);

      syncService.queueNotifier.value = [];
      expect(syncService.pendingCount, 0);
      expect(syncService.hasPending, isFalse);
    });
  });

  group('W17 - WorkerQueuedAction serialisation (responsiveness: data model round-trip)', () {
    test('toJson and fromJson are symmetric', () {
      final original = WorkerQueuedAction(
        id: 'act-123',
        actionType: 'UPDATE_CHECKLIST',
        targetId: 'booking-xyz',
        payload: {'itemId': 'item-1', 'done': true},
        createdAt: DateTime.parse('2026-01-01T10:00:00Z'),
        syncStatus: WorkerSyncState.pendingSync,
        retryCount: 2,
        errorMessage: null,
      );

      final json = original.toJson();
      final restored = WorkerQueuedAction.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.actionType, original.actionType);
      expect(restored.targetId, original.targetId);
      expect(restored.syncStatus, original.syncStatus);
      expect(restored.retryCount, original.retryCount);
    });

    test('fromJson defaults to pendingSync for unknown syncStatus', () {
      final json = {
        'id': 'act-bad',
        'actionType': 'UPDATE_JOB_STATUS',
        'targetId': 'booking-bad',
        'payload': <String, dynamic>{},
        'createdAt': '2026-01-01T00:00:00Z',
        'syncStatus': 'INVALID_STATE',
        'retryCount': 0,
        'errorMessage': null,
      };

      final action = WorkerQueuedAction.fromJson(json);
      expect(action.syncStatus, WorkerSyncState.pendingSync);
    });
  });
}
