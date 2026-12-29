import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('worker day: offer, PIN, cash handover, requested and paid payout', () async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.setString(
      WorkerApiClient.keyAccessToken, 'worker-token',
    );
    final backend = FakeBackend()..workerOnline = false;
    final worker = WorkerRepository.forTesting(
      WorkerApiClient(httpClient: backend.client()),
    );
    final job = backend.addBooking(subtotalPaise: 100000);
    await worker.refreshTasksFromBackend();
    expect(worker.getTaskById(job.id), isNull);

    expect(await worker.toggleAvailability(true), isTrue);
    await worker.refreshTasksFromBackend();
    expect(worker.getTaskById(job.id)?.status, WorkerTaskStatus.pending);
    expect(worker.getTaskById(job.id)?.timeSlot, isNotEmpty);
    expect(await worker.acceptTask(job.id), isTrue);
    expect(job.workerId, workerProfileId);
    expect(await worker.startTransit(job.id), isTrue);
    expect(await worker.arriveAtLocation(job.id, latitude: 26.2, longitude: 78.2), isTrue);
    expect(await worker.startTask(job.id, startJobOtp: FakeBackend.startOtp), isTrue);
    expect(await worker.completeTask(
      taskId: job.id, notes: 'Done', completionPin: FakeBackend.completionPin,
    ), isTrue);
    expect(job.status, 'COMPLETED');

    final due = await worker.fetchCashDuePaise(job.id);
    expect(due, job.totalPaise);
    expect(await worker.confirmCashCollection(job.id, due), isTrue);
    expect(await worker.fetchCashDuePaise(job.id), 0);
    expect((await worker.fetchPaymentAccount())?['availableBalancePaise'], 0);
    expect(await worker.requestPayout(amountInRupees: 500), isFalse);
    expect(backend.workerPayouts, isEmpty);

    // The office records cash handover and later marks the payout paid.
    job.cashHandedIn = true;
    expect((await worker.fetchPaymentAccount())?['availableBalancePaise'], job.earnedPaise);
    expect(await worker.requestPayout(amountInRupees: 500), isTrue);
    expect((await worker.fetchPayouts()).single['status'], 'REQUESTED');
    expect((await worker.fetchPaymentAccount())?['pendingPayoutPaise'], 50000);

    backend.workerPayouts.single['status'] = 'PAID';
    expect((await worker.fetchPayouts()).single['status'], 'PAID');
    final paid = await worker.fetchPaymentAccount();
    expect(paid?['pendingPayoutPaise'], 0);
    expect(paid?['totalWithdrawnPaise'], 50000);
    expect(paid?['availableBalancePaise'], job.earnedPaise - 50000);
    expect(backend.unknown, isEmpty);
  });
}
