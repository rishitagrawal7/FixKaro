import 'package:fixkaro_app/core/services/localization_service.dart';
import '../support/worker_dues_fake.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/cash_upi_earnings_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_extra_work_quotes_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_main_navigation.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_maintenance_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_photo_service.dart';

void main() {
  group('Item 1: Specific Feature Tests (A2, H3, H7, D5, D6, G2, G4, H9)', () {
    testWidgets('A2: WorkerDashboardView shows cached data and Last updated label when offline', (tester) async {
      final repo = WorkerRepository.instance;
      final prev = repo.profileNotifier.value;
      final prevOnline = WorkerConnectivityService.instance.isOnlineNotifier.value;

      WorkerConnectivityService.instance.isOnlineNotifier.value = false;
      repo.profileNotifier.value = prev.copyWith(
        name: 'Ramesh Cached',
        todayEarnings: 450,
        lastCacheUpdatedAt: DateTime.now().subtract(const Duration(minutes: 5)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkerDashboardView(onNavigateToTab: (_) {}),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Last updated: 5 min ago'), findsOneWidget);

      WorkerConnectivityService.instance.isOnlineNotifier.value = prevOnline;
      repo.profileNotifier.value = prev;
    });

    test('H3: WorkerPhotoService.compressForUpload outputs under 500 KB for large image', () async {
      final tmpDir = await Directory.systemTemp.createTemp('fk_photo_test_');
      final src = File('${tmpDir.path}${Platform.pathSeparator}large.jpg');
      await src.writeAsBytes(Uint8List(1200 * 1024));

      WorkerPhotoService.compressOverride = (file, quality) async {
        if (quality >= 75) return Uint8List(650 * 1024);
        return Uint8List(320 * 1024);
      };

      final compressed = await WorkerPhotoService.compressForUpload(src);
      expect(compressed.lengthSync(), lessThan(WorkerPhotoService.maxTargetBytes));

      WorkerPhotoService.compressOverride = null;
      await tmpDir.delete(recursive: true);
    });

    testWidgets('H7: WorkerMaintenanceScreen renders maintenance message and retry', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: WorkerMaintenanceScreen(
            isForceUpdate: false,
            maintenanceMessage: 'Scheduled maintenance until 6 PM',
            onRetry: () => retried = true,
          ),
        ),
      );
      expect(find.textContaining('Scheduled maintenance'), findsOneWidget);
      await tester.tap(find.byType(ElevatedButton).first);
      expect(retried, isTrue);
    });

    testWidgets('D5: WorkerExtraWorkQuotesScreen renders quote screen for job', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerExtraWorkQuotesScreen(jobId: 'job_d5', taskNumber: 'FK-D5'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(WorkerExtraWorkQuotesScreen), findsOneWidget);
      expect(find.textContaining('Extra Work'), findsWidgets);
    });

    testWidgets('D6 UPI QR: CashUpiEarningsScreen renders QrImageView for cashless pay', (tester) async {
      final server = DuesFake()..fields = {
        'dueToFixKaroPaise': 12345,
        'collectionConfig': {'enabled':true,'upiId':'fixture@mock'},
      };
      final repo = await server.signedIn();
      await tester.pumpWidget(MaterialApp(home: CashUpiEarningsScreen(repository:repo)));
      await tester.pumpAndSettle();

      final qrButton = find.textContaining('QR').first;
      await tester.ensureVisible(qrButton);
      await tester.tap(qrButton);
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(server.reads, 2);
      expect(find.text('₹123.45'), findsOneWidget);
    });

    testWidgets('G2: WorkerTasksView filters job history by search query', (tester) async {
      final repo = WorkerRepository.instance;
      final prevTasks = List<WorkerTask>.from(repo.tasksNotifier.value);
      repo.tasksNotifier.value = [
        WorkerTask(
          id: 't1',
          taskNumber: 'FK-101',
          title: 'AC Compressor Repair',
          category: 'AC',
          description: 'AC work',
          clientName: 'Raj',
          clientPhone: '9999999999',
          address: 'Sector 1',
          city: 'Noida',
          pincode: '201301',
          scheduledDate: DateTime.now(),
          timeSlot: '10:00 AM',
          estimatedEarnings: 500,
          status: WorkerTaskStatus.completed,
        ),
        WorkerTask(
          id: 't2',
          taskNumber: 'FK-102',
          title: 'Kitchen Sink Plumbing',
          category: 'Plumbing',
          description: 'Pipe fix',
          clientName: 'Simran',
          clientPhone: '8888888888',
          address: 'Sector 2',
          city: 'Noida',
          pincode: '201301',
          scheduledDate: DateTime.now(),
          timeSlot: '12:00 PM',
          estimatedEarnings: 400,
          status: WorkerTaskStatus.completed,
        ),
      ];

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: WorkerTasksView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Completed').first);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Kitchen');
      await tester.pumpAndSettle();

      expect(find.textContaining('Kitchen Sink Plumbing'), findsOneWidget);
      expect(find.textContaining('AC Compressor Repair'), findsNothing);

      repo.tasksNotifier.value = prevTasks;
    });

    testWidgets('G4: WorkerMainNavigation SOS opens choices without dispatch and can be cancelled', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerMainNavigation(),
        ),
      );
      await tester.pump();

      final sosButton = find.byIcon(Icons.emergency_rounded);
      expect(sosButton, findsOneWidget);
      await tester.tap(sosButton);
      await tester.pumpAndSettle();

      expect(find.text('TRIGGER EMERGENCY SOS'), findsNothing);
      expect(find.byKey(const Key('worker_sos_title')), findsOneWidget);
      expect(find.byKey(const Key('sos_honest_note')), findsOneWidget);
      expect(find.byKey(const Key('sos_call_112')), findsOneWidget);
      expect(find.byKey(const Key('sos_share_location')), findsOneWidget);
      final cancel = find.text(tr('worker_sos_cancel'));
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('worker_sos_title')), findsNothing);
    });

    testWidgets('H9: WorkerDashboardView renders first frame without blocking on network', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkerDashboardView(onNavigateToTab: (_) {}),
          ),
        ),
      );
      expect(find.byType(WorkerDashboardView), findsOneWidget);
    });
  });
}
