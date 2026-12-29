import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_payout_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeBackend backend;
  late WorkerRepository worker;
  WorkerRepository reopen() => WorkerRepository.forTesting(
    WorkerApiClient(httpClient: backend.client()),
  );
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.setString(
      WorkerApiClient.keyAccessToken,
      'worker-token',
    );
    backend = FakeBackend();
    worker = reopen();
  });

  test('signed out and expired actions never advance an offer', () async {
    final job = backend.addBooking();
    await worker.refreshTasksFromBackend();
    final task = worker.getTaskById(job.id)!;
    worker.tasksNotifier.value = [
      task.copyWith(acceptanceExpiresAt: DateTime(2000)),
    ];
    backend.calls.clear();
    expect(await worker.acceptTask(job.id), isFalse);
    expect(
      worker.lastAcceptError,
      tr('worker.dashboard.acceptance_window_expired'),
    );
    worker.tasksNotifier.value = [task];
    worker.isLoggedInNotifier.value = false;
    expect(await worker.acceptTask(job.id), isFalse);
    expect(await worker.rejectTask(job.id, 'decline'), isFalse);
    expect(await worker.cancelTask(job.id, 'cancel'), isFalse);
    expect(worker.getTaskById(job.id)?.status, WorkerTaskStatus.pending);
    expect(backend.calls, isEmpty);
  });

  test('a 200 refusal cannot confirm a job change or payout', () async {
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true);
    final client = MockClient(
      (request) async => request.method == 'GET'
          ? backend.handle(request)
          : http.Response(
              '{"success":false}',
              200,
              headers: {'content-type': 'application/json'},
            ),
    );
    worker = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
    await worker.refreshTasksFromBackend();
    expect(await worker.acceptTask(job.id), isFalse);
    expect(await worker.rejectTask(job.id, 'decline'), isFalse);
    expect(await worker.cancelTask(job.id, 'cancel'), isFalse);
    expect(await worker.requestPayout(amountInRupees: 500), isFalse);
    expect(worker.needsAcceptance(worker.getTaskById(job.id)!), isTrue);
  });

  testWidgets(
    'offer timer resets on replacement, accept then go offline and reopen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 1900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final job = backend.addBooking(start: DateTime.now());
      await worker.refreshTasksFromBackend();
      final task = worker.getTaskById(job.id)!;
      worker.tasksNotifier.value = [
        task.copyWith(acceptanceExpiresAt: DateTime(2000)),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 1900),
              textScaler: TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: WorkerDashboardView(
                onNavigateToTab: (_) {},
                repository: worker,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(tr('worker.dashboard.acceptance_window_expired')),
        findsOneWidget,
      );
      worker.tasksNotifier.value = [task];
      await tester.pumpAndSettle();
      final accept = find.text(tr('worker.dashboard.accept_job'));
      await tester.ensureVisible(accept);
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(job.workerId, workerProfileId);
      expect(await worker.startTransit(job.id), isTrue);
      expect(await worker.toggleAvailability(false), isTrue);
      await tester.pumpAndSettle();
      final restored = reopen();
      await restored.refreshTasksFromBackend();
      expect(restored.getTaskById(job.id)?.status, WorkerTaskStatus.onTheWay);
      expect(backend.workerOnline, isFalse);
      expect(backend.unknown, isEmpty);
    },
  );

  testWidgets('decline confirmation hides only the open offer', (tester) async {
    tester.view.physicalSize = const Size(360, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final job = backend.addBooking(start: DateTime.now());
    await worker.refreshTasksFromBackend();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 1900),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: WorkerDashboardView(
              onNavigateToTab: (_) {},
              repository: worker,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final decline = find.text(tr('worker.dashboard.reject'));
    await tester.ensureVisible(decline);
    await tester.pumpAndSettle();
    await tester.tap(decline);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: decline),
    );
    await tester.pumpAndSettle();
    expect(worker.getTaskById(job.id)?.status, WorkerTaskStatus.rejected);
    expect(job.workerId, isNull);
    expect(job.status, 'CONFIRMED');
    expect(backend.calls.any((c) => c.endsWith('/decline')), isFalse);
  });

  testWidgets('rejected KYC explains why and offers a replacement document', (
    tester,
  ) async {
    final client = MockClient(
      (request) async => request.url.path.endsWith('/kyc/status')
          ? http.Response(
              '{"success":true,"data":{"overallStatus":"REJECTED","documents":[{"rejectionReason":"Photo blurred"}]}}',
              200,
              headers: {'content-type': 'application/json'},
            )
          : backend.handle(request),
    );
    worker = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
    await tester.pumpWidget(
      MaterialApp(home: WorkerKycScreen(repository: worker)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Photo blurred'), findsOneWidget);
    expect(
      find.text(tr('worker.kyc.resubmit_verification_document')),
      findsOneWidget,
    );
    expect(find.text(tr('worker.kyc.resubmit_document')), findsOneWidget);
  });

  testWidgets(
    'payout form refuses fractional paise and requests only the entered amount',
    (tester) async {
      final job = backend.addBooking(status: 'COMPLETED', assigned: true);
      job.cashHandedIn = true;
      job.earnedPaise = 85000;
      await tester.pumpWidget(
        MaterialApp(home: WorkerEarningsPayoutScreen(repository: worker)),
      );
      await tester.pumpAndSettle();
      final submit = find.text(
        tr('worker.earnings_payout.confirm_payout_request'),
      );
      for (final amount in ['500.005', '500.25']) {
        await tester.enterText(find.byType(TextFormField).first, amount);
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        await tester.tap(submit);
        await tester.pumpAndSettle();
        if (amount == '500.005') expect(backend.workerPayouts, isEmpty);
      }
      expect(backend.workerPayouts.single['amountPaise'], 50025);
      expect(backend.workerPayouts.single['status'], 'REQUESTED');
      expect(backend.unknown, isEmpty);
    },
  );
}
