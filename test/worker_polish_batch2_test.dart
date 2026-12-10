import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Offline SOS enqueues idempotently without double-submit', () async {
    WorkerConnectivityService.instance.isOnlineNotifier.value = false;
    WorkerRepository.instance.isLoggedInNotifier.value = true;

    final res1 = await WorkerRepository.instance.triggerSos(bookingId: 'bk-sos-1', reason: 'Help');
    final res2 = await WorkerRepository.instance.triggerSos(bookingId: 'bk-sos-1', reason: 'Help');

    expect(res1?['queuedOffline'], isTrue);
    expect(res2?['queuedOffline'], isTrue);
    final sosActions = WorkerOfflineSyncService.instance.queueNotifier.value
        .where((a) => a.actionType == 'TRIGGER_SOS' && a.targetId == 'bk-sos-1')
        .toList();
    expect(sosActions.length, equals(1));
  });

  testWidgets('Pending job offer masks full street address until accepted', (tester) async {
    WorkerRepository.instance.tasksNotifier.value = [
      WorkerTask(
        id: 'bk-mask-1',
        taskNumber: 'FK-100',
        title: 'Tap Repair',
        category: 'Plumbing',
        status: WorkerTaskStatus.pending,
        clientName: 'Aarav',
        clientPhone: '+919999999999',
        address: 'House 42 Secret Lane',
        city: 'Gwalior',
        pincode: '474001',
        scheduledDate: DateTime(2026, 12, 2),
        timeSlot: '10:00 AM',
        estimatedEarnings: 199,
        description: 'Fix tap',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(body: WorkerTasksView()),
      ),
    );
    await tester.pump();
    expect(find.textContaining('House 42 Secret Lane'), findsNothing);
    expect(find.textContaining('Gwalior - 474001'), findsOneWidget);
  });

  testWidgets('WorkerDashboardView shows cash-in-hand limit warning at >= 70% of limit', (tester) async {
    WorkerRepository.instance.profileNotifier.value = const WorkerProfile(
      id: 'w-cash-1',
      name: 'Test Worker',
      cashInHand: 4200,
      cashLimit: 5000,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(body: WorkerDashboardView(onNavigateToTab: (_) {})),
      ),
    );
    await tester.pump();
    expect(find.textContaining('4200 / ₹5000'), findsOneWidget);
  });
}
