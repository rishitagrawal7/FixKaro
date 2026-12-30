import 'dart:convert';

import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_pending_sync_banner.dart';
import 'package:flutter/material.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const queueKey = 'worker_offline_sync_queue_v1';
  const noticeKey = 'worker_recovery_v1_$workerUserId';
  final storage = FixKaroStorageService.instance;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await storage.init();
    storage.setSecureStorageForTesting(null);
    await WorkerOfflineSyncService.instance.ready;
  });
  for (final online in [false, true]) {
    test('legacy queue online=$online: scrub, isolate, acknowledge and reconcile', () async {
      final backend = FakeBackend();
      final job = backend.addBooking(status: 'ASSIGNED', assigned: true);
      final now = DateTime.now();
      await storage.setString(WorkerApiClient.keyAccessToken, 'worker-token');
      await storage.setString(WorkerApiClient.keyUserId, workerUserId);
      await storage.setJson(
        'worker_profile_data',
        WorkerProfile(
          id: workerUserId,
          todayEarnings: 900,
          weekEarnings: 901,
          monthEarnings: 902,
          earningsDate: now,
          lastCacheUpdatedAt: now,
        ).toJson(),
      );
      final sync = WorkerOfflineSyncService.instance;
      await sync.ready;
      WorkerConnectivityService.instance.isOnlineNotifier.value = online;
      final sent = <String>[];
      sync.testActionExecutor = (a) async {
        sent.add(a.id);
        return true;
      };
      addTearDown(() {
        sync.testActionExecutor = null;
      });
      final items = [
        WorkerQueuedAction(
          id: 'a',
          actionType: 'UPDATE_JOB_STATUS',
          targetId: job.id,
          payload: {'startJobOtp': '812430', 'status': 'WORK_IN_PROGRESS'},
          createdAt: now,
        ),
        WorkerQueuedAction(
          id: 'b',
          actionType: 'UPDATE_JOB_STATUS',
          targetId: job.id,
          payload: {'completionPin': '729502', 'status': 'COMPLETED'},
          createdAt: now,
        ),
        WorkerQueuedAction(
          id: 'c',
          actionType: 'UPDATE_AVAILABILITY',
          targetId: 'availability',
          payload: {'isOnline': true},
          createdAt: now,
        ),
      ];
      if (online) {
        await sync.seedOldQueue(items);
      } else {
        await storage.setJsonList(queueKey, items.map((a) => a.toJson()).toList());
      }
      await sync.restart();
      expect(storage.getString(queueKey), isNull);
      expect(storage.getString(noticeKey), isNotNull);
      for (final key in ['812430', '729502', 'startJobOtp', 'completionPin']) {
        expect(storage.getString(noticeKey), isNot(contains(key)));
      }
      await sync.restart();
      expect(sync.queueNotifier.value, hasLength(3));
      expect(sync.queueNotifier.value.first.message(), tr('worker.sync.start_again', {'ref': job.id}));
      expect(sync.queueNotifier.value[1].message(), tr('worker.sync.complete_again', {'ref': job.id}));
      for (final a in sync.queueNotifier.value) {
        sync.retryFailedAction(a.id);
        sync.clearFailedAction(a.id);
        expect(a.syncStatus, WorkerSyncState.failed);
      }
      await sync.processQueue(ignoreBackoff: true);
      expect(sent, isEmpty);
      var partial = true;
      final client = WorkerApiClient(
        httpClient: MockClient((request) async {
          if (request.method != 'GET') sent.add(request.method);
          if (!request.url.path.endsWith('/earnings/transactions')) return backend.handle(request);
          final page = int.parse(request.url.queryParameters['page']!);
          final amount = page == 1 ? 4321 : -100;
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'pagination': {'page': page, 'totalPages': 2, 'limit': 1, 'totalRecords': 2},
                'transactions': [
                  if (page == 1 || !partial)
                    {
                      'id': 'entry-$page',
                      'type': page == 1 ? 'CREDIT' : 'DEBIT',
                      'amountPaise': amount.abs(),
                      'workerEarningPaise': amount,
                      'accountType': 'WORKER_EARNING',
                      'createdAt': now.toUtc().toIso8601String(),
                    },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final repo = WorkerRepository.forTesting(client);
      expect(repo.profileNotifier.value.earnedToday, isNull);
      expect(repo.profileNotifier.value.earnedThisWeek, isNull);
      expect(repo.profileNotifier.value.earnedThisMonth, isNull);
      await sync.acknowledge(sync.queueNotifier.value.first.id);
      await repo.purgeOfflineData();
      await storage.remove(WorkerApiClient.keyUserId);
      await sync.bindWorker('different-worker');
      expect(sync.queueNotifier.value, isEmpty);
      expect(sync.needsRefresh, isFalse);
      await storage.setString(WorkerApiClient.keyUserId, workerUserId);
      await sync.bindWorker(workerUserId);
      await sync.restart();
      expect(sync.queueNotifier.value, hasLength(2));
      if (!online) {
        await sync.acknowledge('b');
        await sync.acknowledge('c');
        await sync.restart();
        expect(sync.queueNotifier.value, isEmpty);
        expect(sync.needsRefresh, isTrue);
      }
      WorkerConnectivityService.instance.isOnlineNotifier.value = true;
      await repo.refreshTasksFromBackend();
      expect(sync.needsRefresh, isTrue);
      expect(repo.profileNotifier.value.earnedToday, isNull);
      partial = false;
      await repo.refreshTasksFromBackend();
      expect(repo.getTaskById(job.id)?.status, WorkerTaskStatus.accepted);
      expect(repo.profileNotifier.value.earnedToday, 42.21);
      expect(repo.profileNotifier.value.earnedThisWeek, 42.21);
      expect(repo.profileNotifier.value.earnedThisMonth, 42.21);
      await sync.restart();
      expect(sync.needsRefresh, isFalse);
      if (online) {
        await sync.acknowledge('b');
        await sync.acknowledge(sync.queueNotifier.value.first.id);
      }
      await sync.restart();
      expect(sync.queueNotifier.value, isEmpty);
      expect(sent, isEmpty);
    });
  }

  test('a switch during encrypted startup leaves the notice with the original worker', () async {
    final sync = WorkerOfflineSyncService.instance;
    await sync.seedOldQueue([
      WorkerQueuedAction(
        id: 'old',
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'only-worker-a',
        payload: {'completionPin': '729502'},
        createdAt: DateTime.now(),
      ),
    ]);
    final loading = sync.restart();
    await sync.bindWorker('worker-b');
    await loading;
    expect(sync.queueNotifier.value, isEmpty);
    expect(sync.needsRefresh, isFalse);
    await sync.bindWorker(workerUserId);
    expect(sync.queueNotifier.value.single.targetId, 'only-worker-a');
    await sync.acknowledge('old');
    await sync.confirmed(workerUserId);
  });

  test('an account switch stops the remaining replay pass', () async {
    final sync = WorkerOfflineSyncService.instance;
    final sent = <String>[];
    sync.testActionExecutor = (a) async {
      sent.add(a.id);
      await sync.bindWorker('worker-b');
      return true;
    };
    addTearDown(() => sync.testActionExecutor = null);
    sync.queueNotifier.value = [
      for (final id in ['first', 'second'])
        WorkerQueuedAction(
          id: id,
          actionType: 'UPDATE_CHECKLIST',
          targetId: id,
          payload: const {},
          createdAt: DateTime.now(),
        ),
    ];
    await sync.processQueue();
    expect(sent, ['first']);
    expect(sync.queueNotifier.value, isEmpty);
    await sync.bindWorker(workerUserId);
  });

  test('unreadable queue cannot restore optimistic earnings', () async {
    final sync = WorkerOfflineSyncService.instance;
    await storage.setString(queueKey, '[invalid');
    await sync.restart();
    expect(storage.getString(queueKey), isNull);
    await sync.restart();
    expect(sync.needsRefresh, isTrue);
    expect(
      WorkerRepository.forTesting(
        WorkerApiClient(httpClient: FakeBackend().client()),
      ).profileNotifier.value.earnedToday,
      isNull,
    );
    await sync.confirmed(workerUserId);
  });

  testWidgets('failed notice remains on the dashboard until OK', (tester) async {
    final sync = WorkerOfflineSyncService.instance;
    await tester.runAsync(
      () =>
          sync.enqueueAction(actionType: 'UPDATE_AVAILABILITY', targetId: 'availability', payload: {'isOnline': true}),
    );
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WorkerPendingSyncBanner())));
    expect(find.text(tr('worker.sync.available_again')), findsOneWidget);
    await tester.tap(find.text(tr('worker.sync.ack')));
    await tester.pump();
    expect(find.text(tr('worker.sync.available_again')), findsNothing);
  });
}
