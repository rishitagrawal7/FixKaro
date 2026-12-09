// test/worker_daily_use_features_test.dart
// Unit tests for the 8 daily-use features added to the FixKaro Worker app.

import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Worker Daily-Use Features — Repository Layer', () {
    late WorkerRepository repo;
    const testJobId = 'TEST-JOB-001';
    const testTaskNum = 'FK-TEST-001';
    const testClientName = 'Ravi Kumar';

    setUp(() async {
      await FixKaroStorageService.instance.init();
      repo = WorkerRepository.instance;
      await repo.logout();
      repo.tasksNotifier.value = [];
      repo.profileNotifier.value = const WorkerProfile();
    });

    // ─────────────────────────────────────────────────────────────────────
    // Feature 2 — JOB CHAT + PHOTOS
    // ─────────────────────────────────────────────────────────────────────
    group('Feature 2: Job Chat + Photos', () {
      test('fetchJobChatMessages returns list without throwing', () async {
        final messages = await repo.fetchJobChatMessages(testJobId);
        expect(messages, isA<List>());
      });

      test('sendJobChatPhoto returns boolean without throwing', () async {
        final result = await repo.sendJobChatPhoto(
          testJobId,
          'https://cdn.fixkaro.in/proof/test123.jpg',
          caption: 'Diagnostic inspection',
        );
        expect(result, isA<bool>());
      });
    });

    // ─────────────────────────────────────────────────────────────────────
    // Feature 3 — EXTRA WORK QUOTATION
    // ─────────────────────────────────────────────────────────────────────
    group('Feature 3: Extra Work Quotation', () {
      test('fetchExtraWorkQuotes returns list without throwing', () async {
        final quotes = await repo.fetchExtraWorkQuotes(testJobId);
        expect(quotes, isA<List<Map<String, dynamic>>>());
      });

      test('createExtraWorkQuote returns a result map without throwing', () async {
        final result = await repo.createExtraWorkQuote(
          testJobId,
          title: 'Extra Fan Repair',
          description: 'Capacitor replacement needed',
          partsCostRupees: 150.0,
          laborCostRupees: 300.0,
        );
        expect(result, isNotNull);
        expect(result!['title'], equals('Extra Fan Repair'));
        expect(result['status'], equals('PENDING_CUSTOMER_APPROVAL'));
      });
    });

    // ─────────────────────────────────────────────────────────────────────
    // Feature 4 — MATERIAL REQUEST
    // ─────────────────────────────────────────────────────────────────────
    group('Feature 4: Material Request', () {
      test('fetchMaterialRequests returns list without throwing', () async {
        final requests = await repo.fetchMaterialRequests(testJobId);
        expect(requests, isA<List<Map<String, dynamic>>>());
      });

      test('createMaterialRequest returns a result map without throwing', () async {
        final result = await repo.createMaterialRequest(
          testJobId,
          itemName: 'Capacitor 25µF',
          quantity: 1,
          estimatedCostRupees: 120.0,
          justification: 'Burnt capacitor needs replacement',
        );
        expect(result, isNotNull);
        expect(result!['itemName'], equals('Capacitor 25µF'));
        expect(result['status'], equals('REQUESTED'));
      });
    });

    // ─────────────────────────────────────────────────────────────────────
    // Feature 7 — CUSTOMER NO-SHOW
    // ─────────────────────────────────────────────────────────────────────
    group('Feature 7: Customer No-Show', () {
      test('fetchNoShowStatus returns status with compensation eligibility', () async {
        final status = await repo.fetchNoShowStatus(testJobId);
        expect(status, isA<Map<String, dynamic>>());
        expect(status['minWaitSeconds'], equals(600));
        expect(status['compensationPaise'], equals(15000));
      });

      test('recordNoShowContactAttempt records call channel attempt', () async {
        final ok = await repo.recordNoShowContactAttempt(
          testJobId,
          'CALL',
          note: 'No answer after 3 rings',
        );
        expect(ok, isTrue);
      });

      test('resolveCustomerNoShow resolves and awards ₹150 visit fee', () async {
        final result = await repo.resolveCustomerNoShow(testJobId);
        expect(result['success'], isTrue);
        expect(result['compensationCreditedPaise'], equals(15000));
      });
    });

    // ─────────────────────────────────────────────────────────────────────
    // Task model verification
    // ─────────────────────────────────────────────────────────────────────
    group('WorkerTask model display fields', () {
      test('pending task has correct status label and color', () {
        final task = WorkerTask(
          id: testJobId,
          taskNumber: testTaskNum,
          title: 'AC Repair',
          description: 'Gas leak fix',
          category: 'AC Service',
          address: '42 Park Lane',
          city: 'Delhi',
          pincode: '110001',
          clientName: testClientName,
          clientPhone: '9876500001',
          status: WorkerTaskStatus.pending,
          estimatedEarnings: 550,
          timeSlot: '10:00 AM - 12:00 PM',
          scheduledDate: DateTime(2026, 10, 9),
          photoUrls: const [],
          timeline: const [],
        );
        expect(task.status.label, isNotEmpty);
        expect(task.status.color, isNotNull);
        expect(task.estimatedEarnings, greaterThan(0));
      });
    });
  });
}
