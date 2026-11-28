import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_maintenance_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_photo_service.dart';

void main() {
  group('Batch 1 data models, photo compression and maintenance gate', () {
    test('WorkerProfile.fromBackendJson parses cash, counts, earnings and timestamp', () {
      final profile = WorkerProfile.fromBackendJson({
        'id': 'w-1',
        'fullName': 'Ramesh Kumar',
        'cashInHandPaise': 150000,
        'cashLimitPaise': 500000,
        'pending_job_count': 2,
        'unread_notif_count': 4,
        'month_earnings': 12500.5,
        'lastCacheUpdatedAt': '2026-11-28T10:00:00.000Z',
      });

      expect(profile.cashInHand, 1500.0);
      expect(profile.cashLimit, 5000.0);
      expect(profile.pendingJobCount, 2);
      expect(profile.unreadNotifCount, 4);
      expect(profile.monthEarnings, 12500.5);
      expect(profile.lastCacheUpdatedAt, DateTime.utc(2026, 11, 28, 10));
    });

    test('WorkerTask.fromBackendJson parses distanceKm, etaMinutes, isExpress, expressBonusPaise', () {
      final task = WorkerTask.fromBackendJson({
        'id': 'job-1',
        'bookingReference': 'FXK-101',
        'scheduledStartTime': '2026-11-28T12:00:00.000Z',
        'totalAmountPaise': 49900,
        'distance_km': 3.4,
        'eta_minutes': 14,
        'is_express': true,
        'express_bonus_paise': 10000,
      });

      expect(task.distanceKm, 3.4);
      expect(task.etaMinutes, 14);
      expect(task.isExpress, isTrue);
      expect(task.expressBonusPaise, 10000);
    });

    test('WorkerPhotoService.compressForUpload returns file under 500KB fallback safely', () async {
      final tmpDir = Directory.systemTemp.createTempSync('fk_photo_test_');
      final file = File('${tmpDir.path}/sample.jpg')..writeAsBytesSync(List<int>.filled(1024, 1));
      final out = await WorkerPhotoService.compressForUpload(file);
      expect(out.existsSync(), isTrue);
      expect(out.lengthSync(), lessThanOrEqualTo(WorkerPhotoService.maxTargetBytes));
      tmpDir.deleteSync(recursive: true);
    });

    testWidgets('WorkerMaintenanceScreen renders maintenance UI and force update UI', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerMaintenanceScreen(
            maintenanceMessage: 'Scheduled upgrade in progress',
          ),
        ),
      );
      expect(find.textContaining('Under Maintenance'), findsOneWidget);
      expect(find.text('Scheduled upgrade in progress'), findsOneWidget);
      expect(find.textContaining('Retry'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerMaintenanceScreen(
            isForceUpdate: true,
            minVersion: '2.0.0',
          ),
        ),
      );
      expect(find.textContaining('Update Required'), findsOneWidget);
      expect(find.textContaining('2.0.0'), findsOneWidget);
    });
  });
}
