import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';

void main() {
  group('P2: Offline replay & conflict resolution', () {
    test('queues updates offline, deduplicates, replays exactly-once on reconnect, and marks conflict', () async {
      SharedPreferences.setMockInitialValues({});
      final sync = WorkerOfflineSyncService.instance;
      final connectivity = WorkerConnectivityService.instance;
      sync.queueNotifier.value = [];

      connectivity.isOnlineNotifier.value = false;

      await sync.enqueueAction(
        actionType: 'UPDATE_CHECKLIST',
        targetId: 'job_p2_1',
        payload: {'itemId': 'tools', 'completed': false},
      );
      await sync.enqueueAction(
        actionType: 'UPDATE_CHECKLIST',
        targetId: 'job_p2_1',
        payload: {'itemId': 'tools', 'completed': true},
      );
      await sync.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'job_p2_conflict',
        payload: {'status': 'COMPLETED'},
      );

      expect(sync.queueNotifier.value.length, 2);

      final executedTargets = <String>[];
      final checklistValues = <bool>[];
      sync.testActionExecutor = (action) async {
        executedTargets.add(action.targetId);
        if (action.actionType == 'UPDATE_CHECKLIST') {
          checklistValues.add(action.payload['completed'] as bool);
        }
        if (action.targetId == 'job_p2_conflict') {
          throw const ApiException(
            code: 'INVALID_TRANSITION',
            statusCode: 409,
            message: 'Illegal transition from CANCELLED to COMPLETED',
          );
        }
        return true;
      };

      connectivity.isOnlineNotifier.value = true;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sync.processQueue(ignoreBackoff: true);

      expect(executedTargets, ['job_p2_1', 'job_p2_conflict']);
      expect(checklistValues, [true]);
      expect(sync.queueNotifier.value.length, 1);
      final failed = sync.queueNotifier.value.first;
      expect(failed.targetId, 'job_p2_conflict');
      expect(failed.syncStatus, WorkerSyncState.failed);
      expect(failed.errorMessage, contains('Your change did not match, so the saved details were kept'));

      sync.testActionExecutor = null;
      sync.queueNotifier.value = [];
    });

    test('a refused or crashed action never shows the partner the server or exception text', () async {
      SharedPreferences.setMockInitialValues({});
      final sync = WorkerOfflineSyncService.instance;
      final connectivity = WorkerConnectivityService.instance;
      for (final Object thrown in [
        const ApiException(code: 'X', statusCode: 400, message: 'PrismaClientKnownRequestError P2002'),
        StateError('secret internal detail'),
      ]) {
        sync.queueNotifier.value = [];
        connectivity.isOnlineNotifier.value = false;
        sync.testActionExecutor = (action) async => throw thrown;
        await sync.enqueueAction(actionType: 'UPDATE_CHECKLIST', targetId: 'job_raw', payload: {'itemId': 'tools'});
        connectivity.isOnlineNotifier.value = true;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await sync.processQueue(ignoreBackoff: true);

        final shown = sync.queueNotifier.value.single.errorMessage;
        expect(shown, tr('err_generic'));
      }
      sync.testActionExecutor = null;
      sync.queueNotifier.value = [];
    });
  });
}
