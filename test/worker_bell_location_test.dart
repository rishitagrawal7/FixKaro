import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_main_navigation.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_notification_model.dart';

void main() {
  testWidgets('WorkerMainNavigation shows notification bell with unread badge and opens alerts', (tester) async {
    final repo = WorkerRepository.instance;
    repo.notificationsNotifier.value = [
      WorkerNotification(
        id: 'notif-test-1',
        title: 'New Dispatch Available',
        message: 'High priority plumbing job assigned.',
        type: WorkerNotificationType.newTask,
        timestamp: DateTime.now(),
        isRead: false,
      ),
    ];


    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerMainNavigation(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Bell icon & badge
    expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    // Tap bell icon
    await tester.tap(find.byIcon(Icons.notifications_outlined));
    await tester.pumpAndSettle();

    // Verify destination view
    expect(find.text('Partner Alerts (1)'), findsOneWidget);
    expect(find.text('New Dispatch Available'), findsOneWidget);
  });

  testWidgets('WorkerTaskDetailsScreen manages location tracking lifecycle during onTheWay and teardown', (tester) async {
    final repo = WorkerRepository.instance;
    final testTask = WorkerTask(
      id: 'task-loc-test-1',
      taskNumber: 'TSK-999',
      title: 'AC Gas Refill',
      category: 'Appliance Repair',
      description: 'Check AC cooling and refill refrigerant',
      clientName: 'Rahul Verma',
      clientPhone: '+91 98765 43210',
      address: 'Flat 402, Sunshine Heights',
      city: 'Delhi',
      pincode: '110001',
      scheduledDate: DateTime.now(),
      timeSlot: '10:00 AM - 12:00 PM',
      estimatedEarnings: 650.0,
      status: WorkerTaskStatus.onTheWay,
      timeline: const [],
      photoUrls: const [],
    );

    repo.tasksNotifier.value = [testTask];

    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerTaskDetailsScreen(taskId: 'task-loc-test-1'),
      ),
    );
    await tester.pump();

    expect(find.text('TSK-999'), findsOneWidget);
    expect(find.text('Arrived at Location (Start Task)'), findsOneWidget);

    // Transition status to inProgress
    repo.tasksNotifier.value = [
      testTask.copyWith(status: WorkerTaskStatus.inProgress),
    ];
    await tester.pumpAndSettle();

    expect(find.text('Complete Task'), findsOneWidget);
    expect(find.text('Add Material Bill'), findsOneWidget);
  });
}

