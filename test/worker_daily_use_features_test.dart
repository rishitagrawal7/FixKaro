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
    // Feature 1 — JOB PREFERENCE
    // ─────────────────────────────────────────────────────────────────────
    group('Feature 1: Job Preference', () {
      test('setJobPreference marks a job as preferred in local notifier', () async {
        expect(repo.preferredJobIdsNotifier.value.contains(testJobId), isFalse);

        final result = await repo.setJobPreference(testJobId, true);
        expect(result, isA<bool>());
        expect(repo.preferredJobIdsNotifier.value.contains(testJobId), isTrue);
      });

      test('preferredJobIdsNotifier is a ValueNotifier<Set<String>>', () {
        expect(repo.preferredJobIdsNotifier, isNotNull);
        expect(repo.preferredJobIdsNotifier.value, isA<Set<String>>());
      });

      test('setJobPreference false removes job from local preferred set', () async {
        repo.preferredJobIdsNotifier.value = {testJobId, 'OTHER-JOB'};
        await repo.setJobPreference(testJobId, false);
        expect(repo.preferredJobIdsNotifier.value.contains(testJobId), isFalse);
        expect(repo.preferredJobIdsNotifier.value.contains('OTHER-JOB'), isTrue);
      });

      test('fetchJobPreferences returns a list without throwing', () async {
        final prefs = await repo.fetchJobPreferences();
        expect(prefs, isA<List<String>>());
      });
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
    // Feature 5 — BEFORE / AFTER PROOF
    // ─────────────────────────────────────────────────────────────────────
    group('Feature 5: Before & After Proof', () {
      test('submitBeforeAfterProof returns a result map without throwing', () async {
        final result = await repo.submitBeforeAfterProof(
          testJobId,
          beforePhotos: ['https://cdn.fixkaro.in/proof/before1.jpg'],
          afterPhotos: ['https://cdn.fixkaro.in/proof/after1.jpg'],
          checklistCompleted: [
            {'item': 'Initial Diagnostic', 'done': true},
            {'item': 'Safety Check', 'done': true},
          ],
          workSummary: 'Replaced faulty valve and verified pressure flow.',
        );
        expect(result, isNotNull);
        expect(result!['passportReferenceId'], isNotNull);
        expect(result['receiptReferenceId'], isNotNull);
      });

      test('fetchBeforeAfterProof returns proof or null safely', () async {
        final proof = await repo.fetchBeforeAfterProof(testJobId);
        expect(proof, anyOf(isNull, isA<Map<String, dynamic>>()));
      });
    });

    // ─────────────────────────────────────────────────────────────────────
    // Feature 6 — JOB TIME TRACKER
    // ─────────────────────────────────────────────────────────────────────
    group('Feature 6: Job Time Tracker', () {
      test('fetchJobTimeTracker returns tracking data', () async {
        final tracker = await repo.fetchJobTimeTracker(testJobId);
        expect(tracker, isA<Map<String, dynamic>>());
        expect(tracker['bookingId'], equals(testJobId));
      });

      test('recordJobTimeTrackerAction ARRIVED returns updated state', () async {
        final result = await repo.recordJobTimeTrackerAction(
          testJobId,
          'ARRIVED',
          note: 'Technician reached customer location',
        );
        expect(result, isA<Map<String, dynamic>>());
        expect(result['logs'], isNotEmpty);
      });

      test('recordJobTimeTrackerAction START returns running state', () async {
        final result = await repo.recordJobTimeTrackerAction(
          testJobId,
          'START',
          note: 'Service initiated',
        );
        expect(result['status'], equals('RUNNING'));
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
    // Feature 8 — EARNING GOAL
    // ─────────────────────────────────────────────────────────────────────
    group('Feature 8: Earning Goal', () {
      test('fetchWorkerEarningGoals returns goals with progress metrics', () async {
        final goals = await repo.fetchWorkerEarningGoals();
        expect(goals, isA<Map<String, dynamic>>());
        expect(goals['dailyTargetPaise'], isNotNull);
        expect(goals['weeklyTargetPaise'], isNotNull);
        expect(goals['dailyProgressPercent'], isNotNull);
      });

      test('setWorkerEarningGoals updates targets successfully', () async {
        final ok = await repo.setWorkerEarningGoals(
          dailyTargetRupees: 800.0,
          weeklyTargetRupees: 4000.0,
        );
        expect(ok, isTrue);
      });
    });

    // ─────────────────────────────────────────────────────────────────────
    // Preference Notifier Integrity
    // ─────────────────────────────────────────────────────────────────────
    group('preferredJobIdsNotifier integrity', () {
      test('notifier reflects all added IDs without duplicates', () async {
        repo.preferredJobIdsNotifier.value = {};
        const id1 = 'JOB-A';
        const id2 = 'JOB-B';
        repo.preferredJobIdsNotifier.value = {id1};
        repo.preferredJobIdsNotifier.value = {...repo.preferredJobIdsNotifier.value, id2};
        expect(repo.preferredJobIdsNotifier.value.length, 2);
        expect(repo.preferredJobIdsNotifier.value.contains(id1), isTrue);
        expect(repo.preferredJobIdsNotifier.value.contains(id2), isTrue);

        repo.preferredJobIdsNotifier.value = {...repo.preferredJobIdsNotifier.value, id1};
        expect(repo.preferredJobIdsNotifier.value.length, 2);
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
