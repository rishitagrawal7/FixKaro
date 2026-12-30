import 'dart:async';
import 'dart:convert';

import 'package:fixkaro_app/core/network/api_config.dart';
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
  late FakeBackend backend;
  late WorkerRepository worker;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.setString(
      WorkerApiClient.keyAccessToken, 'worker-token',
    );
    backend = FakeBackend();
    worker = WorkerRepository.forTesting(WorkerApiClient(httpClient: backend.client()));
    WorkerOfflineSyncService.instance.queueNotifier.value = [];
  });

  test('an offline job step leaves the job, arrival and earnings unchanged', () async {
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true);
    await worker.fetchAssignedJobsFromBackend();
    backend.down.add('/status');

    expect(await worker.startTransit(job.id), isFalse);
    expect(worker.getTaskById(job.id)!.status, WorkerTaskStatus.accepted);

    backend.down.clear();
    expect(await worker.startTransit(job.id), isTrue);
    backend.down.add('/arrive');
    final timelineLength = worker.getTaskById(job.id)!.timeline.length;
    expect(await worker.arriveAtLocation(job.id), isFalse);
    expect(worker.getTaskById(job.id)!.timeline.length, timelineLength);
    expect(job.arrived, isFalse);

    backend.down.clear();
    expect(await worker.arriveAtLocation(job.id), isTrue);
    backend.down.add('/status');
    expect(await worker.startTask(job.id, startJobOtp: FakeBackend.startOtp), isFalse);
    expect(worker.getTaskById(job.id)!.status, WorkerTaskStatus.onTheWay);

    backend.down.clear();
    expect(await worker.startTask(job.id, startJobOtp: FakeBackend.startOtp), isTrue);
    backend.down.add('/status');
    final earnings = worker.profileNotifier.value.todayEarnings;
    expect(await worker.completeTask(
      taskId: job.id, notes: '', completionPin: FakeBackend.completionPin,
    ), isFalse);
    expect(worker.getTaskById(job.id)!.status, WorkerTaskStatus.inProgress);
    expect(worker.profileNotifier.value.todayEarnings, earnings);
    expect(job.status, 'WORK_IN_PROGRESS');
    expect(WorkerOfflineSyncService.instance.queueNotifier.value, isEmpty);
  });

  for (final action in ['start OTP', 'completion PIN']) {
    final starting = action == 'start OTP';
    final serverStatus = starting ? 'WORKER_EN_ROUTE' : 'WORK_IN_PROGRESS';
    final appStatus = starting ? WorkerTaskStatus.onTheWay : WorkerTaskStatus.inProgress;

    Future<bool> submit(String id, String code) => starting
        ? worker.startTask(id, startJobOtp: code)
        : worker.completeTask(taskId: id, notes: '', completionPin: code);

    test('$action rejected online leaves the job and earnings unchanged', () async {
      final job = backend.addBooking(status: serverStatus, assigned: true);
      await worker.fetchAssignedJobsFromBackend();
      final earnings = worker.profileNotifier.value.todayEarnings;
      expect(await submit(job.id, '9999'), isFalse);
      expect(worker.getTaskById(job.id)?.status, appStatus);
      expect(job.status, serverStatus);
      expect(worker.profileNotifier.value.todayEarnings, earnings);
      expect(WorkerOfflineSyncService.instance.queueNotifier.value, isEmpty);
    });

    testWidgets('$action timeout leaves the step blocked for retry', (tester) async {
      final job = backend.addBooking(status: serverStatus, assigned: true);
      await worker.fetchAssignedJobsFromBackend();
      final earnings = worker.profileNotifier.value.todayEarnings;
      final held = Completer<void>();
      backend.holds['/status'] = held;
      final result = submit(job.id, '9999');
      await tester.pump();
      expect(backend.calls, contains('PATCH /worker/jobs/${job.id}/status'));
      await tester.pump(ApiConfig.requestTimeout + const Duration(seconds: 1));
      expect(await result, isFalse);
      expect(worker.lastActionError, tr('err_result_unknown'));
      expect(worker.getTaskById(job.id)?.status, appStatus);
      expect(job.status, serverStatus);
      expect(worker.profileNotifier.value.todayEarnings, earnings);
      expect(WorkerOfflineSyncService.instance.queueNotifier.value, isEmpty);
      held.complete();
      await tester.pump();
    });
  }

  test('job changes and cash wait for an explicit acknowledgement', () async {
    final job = backend.addBooking(status: 'WORKER_EN_ROUTE', assigned: true);
    final client = MockClient((request) async {
      if (request.method != 'GET') {
        return http.Response('{"success":false}', 200);
      }
      return backend.handle(request);
    });
    final repo = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
    await repo.fetchAssignedJobsFromBackend();

    expect(await repo.arriveAtLocation(job.id), isFalse);
    expect(await repo.startTask(job.id, startJobOtp: FakeBackend.startOtp), isFalse);
    expect(repo.getTaskById(job.id)?.status, WorkerTaskStatus.onTheWay);
    job.status = 'WORK_IN_PROGRESS';
    await repo.fetchAssignedJobsFromBackend();
    expect(await repo.completeTask(
      taskId: job.id, notes: '', completionPin: FakeBackend.completionPin,
    ), isFalse);
    expect(repo.getTaskById(job.id)?.status, WorkerTaskStatus.inProgress);
    expect(await repo.confirmCashCollection(job.id, job.totalPaise), isFalse);
    expect(repo.lastActionError, tr('err_result_unknown'));
    expect(job.cashConfirmed, isFalse);
  });

  test('availability stays put until one request gets server acknowledgement', () async {
    backend.workerOnline = false;
    final response = Completer<void>();
    backend.holds['/availability'] = response;
    final pending = worker.toggleAvailability(true);
    expect(worker.profileNotifier.value.isOnline, isFalse);
    expect(await worker.toggleAvailability(false), isFalse);
    response.complete();
    expect(await pending, isTrue);
    expect(worker.profileNotifier.value.isOnline, isTrue);

    backend.down.add('/availability');
    expect(await worker.toggleAvailability(false), isFalse);
    expect(worker.profileNotifier.value.isOnline, isTrue);
    expect(backend.workerOnline, isTrue);
    expect(WorkerOfflineSyncService.instance.queueNotifier.value, isEmpty);
  });

  test('legacy availability and verification codes become failed notices without replay', () async {
    final sync = WorkerOfflineSyncService.instance;
    final network = WorkerConnectivityService.instance.isOnlineNotifier;
    final wasOnline = network.value;
    network.value = true;
    sync.queueNotifier.value = [
      WorkerQueuedAction(
        id: 'old-availability',
        actionType: 'UPDATE_AVAILABILITY',
        targetId: 'availability',
        payload: {'isOnline': false},
        createdAt: DateTime.now(),
      ),
      WorkerQueuedAction(
        id: 'old-start-code',
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'job-with-start-code',
        payload: {'status': 'WORK_IN_PROGRESS', 'startJobOtp': '9999'},
        createdAt: DateTime.now(),
      ),
      WorkerQueuedAction(
        id: 'old-completion-code',
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'job-with-completion-code',
        payload: {'status': 'COMPLETED', 'completionPin': '9999'},
        createdAt: DateTime.now(),
      ),
    ];
    final sent = <String>[];
    sync.testActionExecutor = (action) async {
      sent.add(action.actionType);
      return true;
    };
    addTearDown(() {
      sync.testActionExecutor = null;
      network.value = wasOnline;
    });

    await sync.processQueue(ignoreBackoff: true);
    expect(sent, isEmpty);
    expect(sync.queueNotifier.value, hasLength(3));
    for (final notice in sync.queueNotifier.value) {
      expect(notice.syncStatus, WorkerSyncState.failed);
      expect(notice.payload, isEmpty);
      expect(jsonEncode(notice.toJson()), isNot(contains('9999')));
    }
  });

  test('an unknown status or malformed cash due never becomes zero or the total', () async {
    final job = backend.addBooking(status: 'COMPLETED', assigned: true);
    final client = MockClient((request) async {
      final reply = await backend.handle(request);
      final envelope = jsonDecode(reply.body) as Map<String, dynamic>;
      final data = envelope['data'] as Map<String, dynamic>;
      if (job.paymentStatus == 'UNKNOWN') {
        data['paymentStatus'] = null;
      } else if (job.paymentStatus == 'MISSING_AMOUNT') {
        data.remove('cashDuePaise');
      }
      return http.Response(jsonEncode(envelope), reply.statusCode, headers: reply.headers);
    });
    final repository = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));

    expect(await repository.fetchCashDuePaise(job.id), job.totalPaise);
    job.paymentStatus = 'UNKNOWN';
    await expectLater(repository.fetchCashDuePaise(job.id), throwsFormatException);
    job.paymentStatus = 'MISSING_AMOUNT';
    await expectLater(repository.fetchCashDuePaise(job.id), throwsFormatException);
    job.paymentStatus = null;
    job.cashConfirmed = true;
    expect(await repository.fetchCashDuePaise(job.id), 0);
  });
}
