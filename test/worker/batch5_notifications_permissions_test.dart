import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/features/worker/domain/worker_error_helper.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/widgets/worker_permission_dialog.dart';
import 'package:fixkaro_app/features/worker/services/worker_fcm_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_job_reminder_service.dart';

void main() {
  WorkerTask makeTask({
    required String id,
    required WorkerTaskStatus status,
    required DateTime scheduledDate,
  }) {
    return WorkerTask(
      id: id,
      taskNumber: 'FXK-$id',
      title: 'AC Repair',
      category: 'AC',
      description: 'AC service',
      clientName: 'Ramesh',
      clientPhone: '9876543210',
      address: 'Sector 18',
      city: 'Noida',
      pincode: '201301',
      scheduledDate: scheduledDate,
      timeSlot: '10:00 AM',
      estimatedEarnings: 500,
      status: status,
    );
  }

  group('Batch 5 Reminders, FCM, Permissions, Error & Null Safety', () {
    test('C2: WorkerJobReminderService triggers 60m, 15m, and late arrival once', () {
      final service = WorkerJobReminderService.instance;
      service.resetDispatched();
      final now = DateTime(2026, 11, 28, 10, 0);

      final tasks = [
        makeTask(
          id: 't60',
          status: WorkerTaskStatus.accepted,
          scheduledDate: now.add(const Duration(minutes: 50)),
        ),
        makeTask(
          id: 't15',
          status: WorkerTaskStatus.accepted,
          scheduledDate: now.add(const Duration(minutes: 10)),
        ),
        makeTask(
          id: 'tLate',
          status: WorkerTaskStatus.accepted,
          scheduledDate: now.subtract(const Duration(minutes: 20)),
        ),
      ];

      final first = service.evaluateTasks(tasks, now: now);
      expect(first.length, 3);
      expect(
        first.map((r) => r.type).toSet(),
        {
          WorkerReminderType.reminder60m,
          WorkerReminderType.reminder15m,
          WorkerReminderType.lateArrival,
        },
      );

      final second = service.evaluateTasks(tasks, now: now);
      expect(second, isEmpty);
    });

    test('G5/H5: WorkerFcmService maps payloads to routes and high-priority channels', () {
      final newJob = WorkerFcmService.resolveRouteForPayload({
        'type': 'JOB_ASSIGNED',
        'jobId': 'job-123',
      });
      expect(newJob.target, WorkerNotificationTarget.jobDetails);
      expect(newJob.jobId, 'job-123');
      expect(newJob.channelId, WorkerFcmService.channelNewJob);

      final cancel = WorkerFcmService.resolveRouteForPayload({
        'type': 'JOB_CANCELLED',
        'bookingId': 'job-456',
      });
      expect(cancel.target, WorkerNotificationTarget.jobDetails);
      expect(cancel.jobId, 'job-456');
      expect(cancel.channelId, WorkerFcmService.channelCancellation);

      final payout = WorkerFcmService.resolveRouteForPayload({'type': 'PAYOUT_CREDITED'});
      expect(payout.target, WorkerNotificationTarget.earnings);

      final empty = WorkerFcmService.resolveRouteForPayload({});
      expect(empty.target, WorkerNotificationTarget.home);
    });

    testWidgets('H1: WorkerPermissionDialog renders Hindi + English and Settings button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WorkerPermissionDialog(kind: WorkerPermissionKind.locationDeniedForever),
          ),
        ),
      );
      expect(find.textContaining('Location Permission Required'), findsOneWidget);
      expect(find.textContaining('Open Settings'), findsOneWidget);
      // The same dialog in Hindi
      FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.hindi;
      addTearDown(() => FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.english);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WorkerPermissionDialog(kind: WorkerPermissionKind.locationDeniedForever),
          ),
        ),
      );
      expect(find.textContaining('लोकेशन की अनुमति ज़रूरी है'), findsOneWidget);
    });

    test('H1/H10: WorkerErrorHelper maps raw ApiException to friendly EN/HI text', () {
      const conflict = ApiException(code: 'CONFLICT', statusCode: 409, message: 'Conflict');
      expect(WorkerErrorHelper.friendlyMessage(conflict), contains('already taken'));
      expect(WorkerErrorHelper.friendlyMessage(conflict, isHindi: true), contains('पहले ही'));

      final netErr = Exception('SocketException: Failed host lookup');
      expect(WorkerErrorHelper.friendlyMessage(netErr), contains('internet connection'));
    });

    test('H10: Defensive parsing handles empty/null malformed payloads without throwing', () {
      final profile = WorkerProfile.fromBackendJson({});
      expect(profile.cashInHand, 0);
      expect(profile.cashLimit, greaterThanOrEqualTo(0));

      final task = WorkerTask.fromBackendJson({'id': null, 'totalPaise': 'bad'});
      expect(task.id, isA<String>());
      expect(task.estimatedEarnings, isA<num>());
    });
  });
}
