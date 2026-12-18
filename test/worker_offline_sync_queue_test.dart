import 'dart:async';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the offline queue keeps while a sync pass is running, and what one failure does to the rest.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WorkerOfflineSyncService sync;

  Future<WorkerQueuedAction> add(String type, String target, [Map<String, dynamic> payload = const {'status': 'x'}]) =>
      sync.enqueueAction(actionType: type, targetId: target, payload: payload);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    sync = WorkerOfflineSyncService.instance;
    sync.queueNotifier.value = [];
    WorkerConnectivityService.instance.isOnlineNotifier.value = false; // enqueue alone does not start a pass
  });

  tearDown(() {
    sync.testActionExecutor = null;
    sync.queueNotifier.value = [];
    WorkerConnectivityService.instance.isOnlineNotifier.value = true;
  });

  // Coming back online starts a pass by itself (the service listens), so the tests let that pass run
  Future<void> goOnline([Duration wait = const Duration(milliseconds: 150)]) async {
    WorkerConnectivityService.instance.isOnlineNotifier.value = true;
    await Future<void>.delayed(wait);
  }

  List<String> queued() => sync.queueNotifier.value.map((a) => '${a.targetId}:${a.syncStatus.name}').toList();

  test('an action added while a pass is running is still queued afterwards', () async {
    await add('UPDATE_JOB_STATUS', 'job-a');
    final gate = Completer<void>();
    final sent = <String>[];
    sync.testActionExecutor = (a) async { await gate.future; sent.add(a.targetId); return true; };
    await goOnline(const Duration(milliseconds: 40));
    await add('CREATE_EXPENSE', 'job-b'); // the worker keeps working during the sync
    expect(queued(), ['job-a:pendingSync', 'job-b:pendingSync']);
    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // job-b was not lost, and it is sent by a follow-up pass without waiting for the next connectivity change
    expect(sent, ['job-a', 'job-b']);
    expect(queued(), isEmpty);
  });

  test('a newer version of an action replaced during the pass is kept, not lost and not marked done', () async {
    await add('UPDATE_JOB_STATUS', 'job-a', {'status': 'IN_PROGRESS'});
    final gate = Completer<void>();
    final sent = <String>[];
    sync.testActionExecutor = (a) async { await gate.future; sent.add(a.payload['status'] as String); return true; };
    await goOnline(const Duration(milliseconds: 40));
    await add('UPDATE_JOB_STATUS', 'job-a', {'status': 'COMPLETED'});
    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // The newer version is not lost or marked done by the older one finishing: it goes out in the next pass
    expect(sent, ['IN_PROGRESS', 'COMPLETED']);
    expect(queued(), isEmpty);
  });

  test('one network failure in the middle keeps the failed action and everything after it', () async {
    await add('UPDATE_JOB_STATUS', 'job-1');
    await add('CREATE_EXPENSE', 'job-2');
    await add('ATTACH_PROOF', 'job-3');
    await add('UPDATE_CHECKLIST', 'job-4');
    final tried = <String>[];
    sync.testActionExecutor = (a) async {
      tried.add(a.targetId);
      if (a.targetId == 'job-2') throw const ApiException(code: 'NETWORK_ERROR', message: 'offline', statusCode: 0);
      return true;
    };
    await goOnline();
    expect(tried, ['job-1', 'job-2']);
    expect(queued(), ['job-2:pendingSync', 'job-3:pendingSync', 'job-4:pendingSync']);
    // The next pass finishes the rest
    sync.testActionExecutor = (a) async { tried.add(a.targetId); return true; };
    await sync.processQueue(ignoreBackoff: true);
    expect(tried.skip(2), ['job-2', 'job-3', 'job-4']);
    expect(sync.queueNotifier.value, isEmpty);
  });

  test('a refusal marks that one action failed and the others still go out', () async {
    await add('UPDATE_JOB_STATUS', 'job-1');
    await add('CREATE_EXPENSE', 'job-2');
    sync.testActionExecutor = (a) async {
      if (a.targetId == 'job-1') throw const ApiException(code: 'CONFLICT', message: 'already done', statusCode: 409);
      return true;
    };
    await goOnline();
    expect(queued(), ['job-1:failed']);
  });

  test('an unexpected error does not leave the queue stuck: the next pass still runs', () async {
    await add('UPDATE_JOB_STATUS', 'job-1');
    sync.testActionExecutor = (a) async => throw StateError('boom');
    await goOnline();
    // The lock must be free again: a new action goes out at once (adding it starts a pass while online)
    final ran = <String>[];
    sync.testActionExecutor = (a) async { ran.add(a.targetId); return true; };
    await add('CREATE_EXPENSE', 'job-2');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(ran, ['job-2']);
  });
}
