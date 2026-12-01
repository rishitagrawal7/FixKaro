import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/presentation/widgets/worker_permission_dialog.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('WorkerPermissionDialog shows Hindi and English rationale for location, camera, notification', (tester) async {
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
}
