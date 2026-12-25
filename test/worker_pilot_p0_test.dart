import 'dart:async';
import 'dart:convert';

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

  test('a legacy queued availability choice is discarded without replay', () async {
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
    expect(sync.queueNotifier.value, isEmpty);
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
