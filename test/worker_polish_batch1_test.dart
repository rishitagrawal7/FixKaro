import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/presentation/widgets/worker_permission_dialog.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('WorkerPermissionDialog shows Hindi rationale for location, camera, notification', (tester) async {
    FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.hindi;
    addTearDown(() => FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.english);
    for (final kind in [
      WorkerPermissionKind.locationDenied,
      WorkerPermissionKind.cameraDenied,
      WorkerPermissionKind.notificationDenied,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: Scaffold(body: WorkerPermissionDialog(kind: kind)),
        ),
      );
      await tester.pump();
      expect(find.byType(AlertDialog), findsOneWidget);
      if (kind == WorkerPermissionKind.locationDenied) {
        expect(find.textContaining('लोकेशन'), findsWidgets);
      } else if (kind == WorkerPermissionKind.cameraDenied) {
        expect(find.textContaining('कैमरा'), findsWidgets);
      } else {
        expect(find.textContaining('नोटिफिकेशन'), findsWidgets);
      }
    }
  });

  testWidgets('Worker core views render cleanly without overflow at 320x640 and 360x640', (tester) async {
    for (final size in [const Size(320, 640), const Size(360, 640)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: Scaffold(body: WorkerDashboardView(onNavigateToTab: (_) {})),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const Scaffold(body: WorkerTasksView()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const Scaffold(body: WorkerEarningsView()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('WorkerTaskDetailsScreen handles pop mid-await safely without context error', (tester) async {
    final task = WorkerTask(
      id: 'bk-pop-1',
      taskNumber: 'FK-POP-1',
      title: 'Tap Fix',
      category: 'Plumbing',
      status: WorkerTaskStatus.pending,
      clientName: 'Aarav',
      clientPhone: '+919999999999',
      address: '12 Lashkar',
      city: 'Gwalior',
      pincode: '474001',
      scheduledDate: DateTime(2026, 12, 2),
      timeSlot: '10:00 AM',
      estimatedEarnings: 199,
      description: 'Tap leak',
    );

    WorkerRepository.instance.tasksNotifier.value = [task];
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(ctx).push(
                MaterialPageRoute(builder: (_) => WorkerTaskDetailsScreen(taskId: task.id)),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept Job'));
    await tester.pump();
    // Pop screen mid-await
    Navigator.of(tester.element(find.byType(WorkerTaskDetailsScreen))).pop();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
