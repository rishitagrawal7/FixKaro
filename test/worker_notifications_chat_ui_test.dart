import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_job_chat_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_notifications_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('WorkerNotificationsView renders header and empty state cleanly', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WorkerNotificationsView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Partner Alerts'), findsOneWidget);
    expect(find.text('No notifications'), findsOneWidget);
  });

  testWidgets('WorkerJobChatScreen renders chat header and message composer for active jobs', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerJobChatScreen(
          jobId: 'job-123',
          clientName: 'Rahul Sharma',
          taskNumber: 'WRK-TASK-1001',
          isTerminal: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rahul Sharma'), findsOneWidget);
    expect(find.text('Job WRK-TASK-1001'), findsOneWidget);
    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
  });

  testWidgets('WorkerJobChatScreen renders read-only banner for terminal jobs', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerJobChatScreen(
          jobId: 'job-done-123',
          clientName: 'Rahul Sharma',
          taskNumber: 'WRK-TASK-1001',
          isTerminal: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('This job is completed/closed. Messages are read-only.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('WorkerTaskDetailsScreen chat button navigates to WorkerJobChatScreen', (tester) async {
    final repo = WorkerRepository.instance;
    final testTask = WorkerTask(
      id: 'task-chat-nav-test',
      taskNumber: 'TSK-9988',
      title: 'AC Deep Clean',
      category: 'Appliance Repair',
      description: 'Comprehensive AC servicing and coil cleaning',
      clientName: 'Amit Patel',
      clientPhone: '+91 98765 43210',
      address: 'Sector 62, Noida',
      city: 'Noida',
      pincode: '201301',
      scheduledDate: DateTime.now(),
      timeSlot: '10:00 AM - 12:00 PM',
      estimatedEarnings: 799.0,
      status: WorkerTaskStatus.inProgress,
    );

    repo.tasksNotifier.value = [testTask];

    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerTaskDetailsScreen(taskId: 'task-chat-nav-test'),
      ),
    );
    await tester.pumpAndSettle();

    final chatButton = find.byIcon(Icons.chat_bubble_outline_rounded);
    expect(chatButton, findsOneWidget);
    await tester.tap(chatButton);
    await tester.pumpAndSettle();

    expect(find.text('Amit Patel'), findsOneWidget);
    expect(find.text('Job TSK-9988'), findsOneWidget);
  });
}
