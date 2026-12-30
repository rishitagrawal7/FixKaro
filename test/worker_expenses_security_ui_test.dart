import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/answering_worker_repo.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_security_sessions_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

import 'package:fixkaro_app/core/services/localization_service.dart';

void main() {
  testWidgets('WorkerTaskDetailsScreen shows Add Material Bill button during inProgress and opens form', (tester) async {
    final repo = WorkerRepository.instance;
    final testTask = WorkerTask(
      id: 'task-exp-test-1',
      taskNumber: 'TSK-EXP-101',
      title: 'Pipe Leakage Repair',
      category: 'Plumbing',
      description: 'Replace cracked bathroom water outlet pipe',
      clientName: 'Amit Sharma',
      clientPhone: '+91 99887 76655',
      address: 'Sector 15, Block C',
      city: 'Delhi',
      pincode: '110085',
      scheduledDate: DateTime.now(),
      timeSlot: '02:00 PM - 04:00 PM',
      estimatedEarnings: 500.0,
      status: WorkerTaskStatus.inProgress,
      timeline: const [],
      photoUrls: const [],
    );

    repo.tasksNotifier.value = [testTask];

    await tester.pumpWidget(const MaterialApp(home: WorkerTaskDetailsScreen(taskId: 'task-exp-test-1')));
    await tester.pumpAndSettle();

    expect(find.text('Add Material Bill'), findsOneWidget);
    expect(find.text('Complete Task'), findsOneWidget);

    // Tap Add Material Bill button
    await tester.tap(find.text('Add Material Bill'));
    await tester.pumpAndSettle();

    expect(find.text('Add Spare Part / Material Expense'), findsOneWidget);
    expect(find.text('Material / Spare Part Description'), findsOneWidget);
    expect(find.text('Amount (₹)'), findsOneWidget);
    expect(find.text('Submit Expense Claim'), findsOneWidget);
  });

  testWidgets('WorkerSecuritySessionsScreen renders active device and revocation action', (tester) async {
    final repo = await answeringWorkerRepo(tester, <Object>[]);
    await tester.pumpWidget(MaterialApp(home: WorkerSecuritySessionsScreen(repository: repo)));
    await tester.pumpAndSettle();

    expect(find.text('Active Devices & Security'), findsOneWidget);
    expect(find.text('This Device'), findsOneWidget);
    expect(find.text('(Active Now)'), findsOneWidget);
  });

  testWidgets('WorkerProfileView renders navigation entry for Active Devices & Security Sessions', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(body: WorkerProfileView(onLogout: () {})),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Active Devices & Security Sessions'), findsOneWidget);
  });

  testWidgets('a job assigned to the worker can be declined before setting off', (tester) async {
    WorkerRepository.instance.tasksNotifier.value = [
      WorkerTask(
        id: 'task-decline-1',
        taskNumber: 'TSK-DEC-1',
        title: 'AC Service',
        category: 'AC',
        description: '',
        clientName: 'Priya',
        clientPhone: '',
        address: 'Phool Bagh',
        city: 'Gwalior',
        pincode: '474001',
        scheduledDate: DateTime.now(),
        timeSlot: '10:00 AM',
        estimatedEarnings: 500,
        status: WorkerTaskStatus.accepted,
        timeline: const [],
        photoUrls: const [],
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: const WorkerTaskDetailsScreen(taskId: 'task-decline-1'),
      ),
    );
    await tester.pumpAndSettle();
    final decline = find.byKey(const Key('decline_assigned_job'));
    expect(decline, findsOneWidget);
    await tester.ensureVisible(decline);
    await tester.tap(decline);
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.task_details.decline_reassignment')), findsOneWidget);
    expect(find.textContaining('99'), findsNothing);
  });
}
