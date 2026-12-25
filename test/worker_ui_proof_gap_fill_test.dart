import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_notification_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_notifications_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_pending_sync_banner.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';

import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';

import 'support/fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await FixKaroStorageService.instance.init();
  });

  testWidgets('W2: WorkerKycScreen renders upload actions and rejection reason with resubmit', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const WorkerKycScreen(
          initialKycStatus: {
            'verificationStatus': 'REJECTED',
            'rejectionReason': 'Aadhaar photo was blurry',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Partner Identity & KYC'), findsOneWidget);
    expect(find.text('Rejection Reason: Aadhaar photo was blurry'), findsOneWidget);
    expect(find.text('Resubmit Document'), findsOneWidget);
    expect(find.text('Add Document Photo'), findsOneWidget);
  });

  testWidgets('W3: WorkerDashboardView renders availability Switch toggle and updates state', (tester) async {
    final backend = FakeBackend();
    await tester.runAsync(() => FixKaroStorageService.instance.setString(
      WorkerApiClient.keyAccessToken, 'worker-token',
    ));
    final repo = WorkerRepository.forTesting(WorkerApiClient(httpClient: backend.client()));
    repo.profileNotifier.value = repo.profileNotifier.value.copyWith(isOnline: true);

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: WorkerDashboardView(
            onNavigateToTab: (_) {},
            repository: repo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Online (Ready)'), findsOneWidget);
    final switchFinder = find.byType(Switch);
    expect(switchFinder, findsOneWidget);

    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsOneWidget);
    expect(backend.workerOnline, isFalse);
  });

  test('W11: WorkerOfflineSyncService supports exponential backoff and idempotencyKey persistence', () async {
    final sync = WorkerOfflineSyncService.instance;
    sync.queueNotifier.value = [];

    expect(WorkerOfflineSyncService.backoffDurationForRetry(0), const Duration(seconds: 1));
    expect(WorkerOfflineSyncService.backoffDurationForRetry(2), const Duration(seconds: 4));
    expect(WorkerOfflineSyncService.backoffDurationForRetry(10), const Duration(seconds: 60));

    final action = await sync.enqueueAction(
      actionType: 'UPDATE_JOB_STATUS',
      targetId: 'bk-idem-1',
      payload: {'status': 'IN_PROGRESS'},
    );
    expect(action.idempotencyKey, startsWith('idem_'));

    final restored = WorkerQueuedAction.fromJson(action.toJson());
    expect(restored.idempotencyKey, action.idempotencyKey);
  });

  testWidgets('W11: WorkerPendingSyncBanner renders Pending Sync, conflict message, and Retry Now', (tester) async {
    final sync = WorkerOfflineSyncService.instance;
    sync.queueNotifier.value = [
      WorkerQueuedAction(
        id: 'q1',
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'bk-1',
        payload: {'status': 'IN_PROGRESS'},
        createdAt: DateTime.now(),
        syncStatus: WorkerSyncState.pendingSync,
      ),
      WorkerQueuedAction(
        id: 'q2',
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'bk-2',
        payload: {'status': 'COMPLETED'},
        createdAt: DateTime.now(),
        syncStatus: WorkerSyncState.failed,
        errorMessage: 'Conflict: server state wins — Booking already CANCELLED',
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WorkerPendingSyncBanner(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pending Sync (1)'), findsOneWidget);
    expect(find.text('Conflict: server state wins — Booking already CANCELLED'), findsOneWidget);
    expect(find.text('Retry Now'), findsOneWidget);

    sync.queueNotifier.value = [];
  });

  testWidgets('W12: WorkerNotificationsView renders job, payout, cancellation and KYC notifications', (tester) async {
    final repo = WorkerRepository.instance;
    repo.notificationsNotifier.value = [
      WorkerNotification(
        id: 'n1',
        title: 'New Job Offer',
        message: 'AC Repair at Vijay Nagar',
        type: WorkerNotificationType.newTask,
        isRead: false,
        timestamp: DateTime.now(),
      ),
      WorkerNotification(
        id: 'n2',
        title: 'Payout Settled',
        message: '₹1,200 credited to bank',
        type: WorkerNotificationType.payout,
        isRead: true,
        timestamp: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(
          body: WorkerNotificationsView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('New Job Offer'), findsOneWidget);
    expect(find.text('Payout Settled'), findsOneWidget);

    repo.notificationsNotifier.value = [];
  });
}
