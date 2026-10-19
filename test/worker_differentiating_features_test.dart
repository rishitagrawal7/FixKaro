import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_smart_earnings_sheet.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_route_planner_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_customer_notes_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_conflict_warning_dialog.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_reliability_score_screen.dart';

void main() {
  final repository = WorkerRepository.instance;

  group('Worker App — Next 5 Differentiating Features Tests', () {
    // -----------------------------------------------------------------------
    // FEATURE 1: SMART JOB EARNINGS PREVIEW
    // -----------------------------------------------------------------------
    testWidgets('1. WorkerSmartEarningsPreviewSheet renders transparent breakdown', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: Scaffold(
            body: WorkerSmartEarningsPreviewSheet(
              bookingId: 'booking-test-123',
              taskTitle: 'Kitchen Tap Leakage Repair',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Smart Job Earnings Preview'), findsOneWidget);
      expect(find.text('Kitchen Tap Leakage Repair'), findsOneWidget);
      expect(find.text('JOB EARNINGS BREAKDOWN'), findsOneWidget);
      expect(find.text('Service earning'), findsOneWidget);
      expect(find.text('Travel allowance'), findsOneWidget);
      expect(find.text('Estimated platform fee'), findsOneWidget);
      expect(find.text('Estimated net earning'), findsOneWidget);
    });

    test('1b. fetchSmartEarningsPreview returns transparent numbers and effective hourly rate', () async {
      final res = await repository.fetchSmartEarningsPreview('booking-test-123');
      expect(res, isA<Map<String, dynamic>>());
      expect(res['isEstimateAvailable'], isTrue);
      expect(res['serviceEarning'], isNotNull);
      expect(res['travelAllowance'], isNotNull);
      expect(res['estimatedPlatformFee'], isNotNull);
      expect(res['estimatedNetEarning'], isNotNull);
      expect(res['effectiveHourlyRate'], isNotNull);
    });

    // -----------------------------------------------------------------------
    // FEATURE 2: SMART ROUTE PLANNER
    // -----------------------------------------------------------------------
    testWidgets('2. WorkerRoutePlannerScreen renders schedule sequence and optimize action', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerRoutePlannerScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Smart Route Planner'), findsOneWidget);
      expect(find.text('Optimize Route'), findsOneWidget);
      expect(find.text('Recommended Sequence'), findsOneWidget);
    });

    test('2b. fetchSmartRoutePlan returns sequenced jobs and warnings', () async {
      final res = await repository.fetchSmartRoutePlan();
      expect(res, isA<Map<String, dynamic>>());
      expect(res['recommendedOrder'], isA<List>());
      final order = res['recommendedOrder'] as List;
      expect(order.isNotEmpty, isTrue);
      expect(res['warnings'], isA<List>());
    });

    // -----------------------------------------------------------------------
    // FEATURE 3: CUSTOMER PREFERENCES & SERVICE NOTES
    // -----------------------------------------------------------------------
    testWidgets('3. WorkerCustomerNotesScreen displays operational preferences without private data leaks', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerCustomerNotesScreen(
            bookingId: 'booking-test-123',
            customerName: 'Aarav Mehta',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aarav Mehta • Notes'), findsOneWidget);
      expect(find.text('Customer Preferences'), findsOneWidget);
      expect(find.text('Service & Operational Notes'), findsOneWidget);
      expect(find.text('Add Operational Note'), findsOneWidget);
      // Privacy safeguard: Ensure sensitive fields are not shown
      expect(find.text('Credit Card'), findsNothing);
      expect(find.text('Bank Account'), findsNothing);
    });

    test('3b. addCustomerServiceNote persists note for the specific booking scope', () async {
      final added = await repository.addCustomerServiceNote('booking-test-123', 'Customer requested arrival after 5 PM.');
      expect(added, isTrue);

      final prefs = await repository.fetchCustomerPreferencesAndNotes('booking-test-123');
      final notes = (prefs['operationalNotes'] as List).cast<Map<String, dynamic>>();
      expect(notes.any((n) => n['note'] == 'Customer requested arrival after 5 PM.'), isTrue);
    });

    // -----------------------------------------------------------------------
    // FEATURE 4: SMART JOB CONFLICT & DOUBLE-BOOKING GUARD
    // -----------------------------------------------------------------------
    testWidgets('4. WorkerConflictWarningDialog renders conflict warnings and actions', (tester) async {
      bool accepted = false;
      bool declined = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: Scaffold(
            body: WorkerConflictWarningDialog(
              targetBookingId: 'booking-conflict-1',
              conflictMessage: 'Travel time makes this job difficult.',
              conflicts: const [
                {
                  'existingJobTitle': 'Pipe Joint Sealing',
                  'existingTime': '14:00',
                  'locality': 'City Centre',
                  'estimatedTravelMinutes': 32,
                  'message': 'Overlap detected.',
                }
              ],
              onProceedAccept: () => accepted = true,
              onDecline: () => declined = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Schedule Conflict Detected'), findsOneWidget);
      expect(find.text('Travel time makes this job difficult.'), findsOneWidget);
      expect(find.text('Accept Anyway'), findsOneWidget);
      expect(find.text('Decline Job'), findsOneWidget);

      await tester.tap(find.text('Accept Anyway'));
      await tester.pumpAndSettle();
      expect(accepted, isTrue);
      expect(declined, isFalse);
    });

    test('4b. checkJobConflict detects insufficient travel gaps', () async {
      final conflict = await repository.checkJobConflict(
        targetBookingId: 'booking-overlap-1',
        scheduledTime: '14:15',
        locality: 'S.P. Ashram',
      );
      expect(conflict['hasConflict'], isTrue);
      final list = conflict['conflicts'] as List;
      expect(list.isNotEmpty, isTrue);
    });

    // -----------------------------------------------------------------------
    // FEATURE 5: WORKER RELIABILITY & TRUST SCORE
    // -----------------------------------------------------------------------
    testWidgets('5. WorkerReliabilityScoreScreen displays breakdown and explanation', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerReliabilityScoreScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Worker Reliability & Trust Score'), findsOneWidget);
      expect(find.text('FIXKARO RELIABILITY SCORE'), findsOneWidget);
      expect(find.text('Score Components'), findsOneWidget);
      expect(find.text('On-time arrival'), findsOneWidget);
      expect(find.text('Job completion'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Cancellation control'), 200);
      expect(find.text('Cancellation control'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('What affects my score?'), 200);
      expect(find.text('What affects my score?'), findsOneWidget);
    });

    test('5b. fetchWorkerReliabilityScore provides component scores without black-box logic', () async {
      final res = await repository.fetchWorkerReliabilityScore();
      expect(res, isA<Map<String, dynamic>>());
      expect(res['hasSufficientData'], isTrue);
      expect(res['overallScore'], 92);
      final components = res['components'] as Map<String, dynamic>;
      expect(components['onTimeArrival'], 96);
      expect(components['jobCompletion'], 94);
      expect(components['acceptedJobs'], 91);
      expect(components['cancellationControl'], 88);
      expect(components['customerExperience'], 95);
    });
  });
}
