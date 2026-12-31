import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_payout_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeBackend backend;
  late WorkerRepository worker;
  WorkerRepository reopen() => WorkerRepository.forTesting(WorkerApiClient(httpClient: backend.client()));
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
    backend = FakeBackend();
    worker = reopen();
  });

  testWidgets('worker day taps: offer to travel, exact cash and payout after handover', (tester) async {
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> tap(Finder button) async {
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    final job = backend.addBooking(start: DateTime.now(), subtotalPaise: 100000);
    await worker.refreshTasksFromBackend();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkerDashboardView(repository: worker, onNavigateToTab: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(find.text(tr('worker.dashboard.accept_job')));
    expect(job.workerId, workerProfileId);
    Future<void> details() async {
      await tester.pumpWidget(
        MaterialApp(
          home: WorkerTaskDetailsScreen(key: UniqueKey(), taskId: job.id, repository: worker),
        ),
      );
      await tester.pumpAndSettle();
    }

    await tap(find.text(tr('worker.dashboard.start_transit_navigate')));
    expect(find.byType(WorkerTaskDetailsScreen), findsOneWidget);
    await tap(find.text(tr('worker.task_details.start_transit_on_the')));
    expect(worker.getTaskById(job.id)?.status, WorkerTaskStatus.onTheWay);
    await tester.pumpWidget(const SizedBox());
    // Exercise the same repository with fake GPS and verification responses.
    expect(await worker.arriveAtLocation(job.id, latitude: 26.2, longitude: 78.2), isTrue);
    expect(await worker.startTask(job.id, startJobOtp: FakeBackend.startOtp), isTrue);
    expect(await worker.completeTask(taskId: job.id, notes: 'Done', completionPin: FakeBackend.completionPin), isTrue);
    await details();
    await tap(find.byKey(const Key('confirm_cash_button')));
    final field = find.byKey(const Key('worker_cash_amount'));
    final confirm = find.text(tr('worker.task_details.cash_received'));
    await tester.enterText(field, '1.23');
    await tester.pump();
    expect(
      tester
          .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, tr('worker.task_details.cash_received')))
          .onPressed,
      isNull,
    );
    expect(job.cashConfirmed, isFalse);
    await tester.enterText(field, (job.totalPaise / 100).toStringAsFixed(2));
    await tester.pumpAndSettle();
    await tap(confirm);
    expect(job.cashConfirmed, isTrue);
    expect((await worker.fetchPaymentAccount())?['availableBalancePaise'], 0);
    job.cashHandedIn = true;
    await tester.pumpWidget(MaterialApp(home: WorkerEarningsPayoutScreen(repository: worker)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '500.25');
    await tap(find.text(tr('worker.earnings_payout.confirm_payout_request')));
    expect(backend.workerPayouts.single['status'], 'REQUESTED');
    expect(backend.workerPayouts.single['amountPaise'], 50025);
    expect(backend.unknown, isEmpty);
  });
}
