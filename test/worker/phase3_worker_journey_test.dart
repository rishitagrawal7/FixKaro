import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/cash_upi_earnings_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_job_receipt_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';

void main() {
  group('P1: Worker Journey Widget Flow (Fake Repository State)', () {
    testWidgets('walks through KYC verified -> offer/job -> receipt -> earnings', (tester) async {
      final repo = WorkerRepository.instance;
      final prevProfile = repo.profileNotifier.value;
      final prevTasks = List<WorkerTask>.from(repo.tasksNotifier.value);

      final testTask = WorkerTask(
        id: 'journey_job_1',
        taskNumber: 'FK-JRN-01',
        title: 'AC Service & Gas Refill',
        category: 'AC Repair',
        description: 'Standard AC service',
        clientName: 'Aarav Sharma',
        clientPhone: '+919876543210',
        address: 'Sector 18, Noida',
        city: 'Noida',
        pincode: '201301',
        scheduledDate: DateTime.now().add(const Duration(minutes: 30)),
        timeSlot: '10:00 AM',
        estimatedEarnings: 850,
        status: WorkerTaskStatus.inProgress,
        isExpress: true,
        expressBonusPaise: 10000,
        paymentStatus: 'PENDING',
        distanceKm: 2.4,
        etaMinutes: 12,
      );

      repo.profileNotifier.value = prevProfile.copyWith(
        isOnline: true,
        todayEarnings: 850,
        cashInHand: 850,
        cashLimit: 5000,
      );
      repo.tasksNotifier.value = [testTask];

      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerKycScreen(
            initialKycStatus: {'verificationStatus': 'VERIFIED', 'documentNumber': 'XXXX9988'},
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(WorkerKycScreen), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerTaskDetailsScreen(taskId: 'journey_job_1'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('AC'), findsWidgets);

      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerJobReceiptScreen(bookingId: 'journey_job_1'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WorkerJobReceiptScreen), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: CashUpiEarningsScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CashUpiEarningsScreen), findsOneWidget);

      repo.profileNotifier.value = prevProfile;
      repo.tasksNotifier.value = prevTasks;
    });
  });
}
