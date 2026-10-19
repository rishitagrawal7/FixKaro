import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tips_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_performance_bonus_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_emergency_replacement_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_job_quality_report_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_advance_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Worker Next 5 Features Unit & Widget Tests', () {
    test('WorkerRepository tips submission and history', () async {
      final repo = WorkerRepository.instance;
      final res = await repo.submitTip('BK-TEST-1', 25000);
      expect(res['amountPaise'], equals(25000));
      expect(res['amountRupees'], equals(250.0));

      final tips = await repo.fetchWorkerTips();
      expect(tips['totalTipsCount'], isA<int>());
      expect(tips['tips'], isA<List>());
    });

    test('WorkerRepository performance bonus retrieval and claim', () async {
      final repo = WorkerRepository.instance;
      final bonus = await repo.fetchPerformanceBonus();
      expect(bonus['currentPeriod'], isNotNull);
      expect(bonus['criteria'], isNotNull);
      expect(bonus['workerProgress'], isNotNull);

      final claim = await repo.claimPerformanceBonus();
      expect(claim['status'], equals('CREDITED'));
    });

    test('WorkerRepository emergency replacement and status', () async {
      final repo = WorkerRepository.instance;
      final req = await repo.requestEmergencyReplacement(
        'BK-REP-01',
        reason: 'MEDICAL_EMERGENCY',
      );
      expect(req['status'], equals('PENDING_APPROVAL'));

      final status = await repo.fetchEmergencyReplacementStatus('BK-REP-01');
      expect(status['status'], isNotNull);
    });

    test('WorkerRepository job quality report submission', () async {
      final repo = WorkerRepository.instance;
      final rep = await repo.submitJobQualityReport(
        'BK-QUAL-01',
        category: 'SCOPE_MISMATCH',
        description: 'Customer added 2 more heavy appliances to wire.',
      );
      expect(rep['status'], equals('SUBMITTED'));

      final history = await repo.fetchJobQualityReports('BK-QUAL-01');
      expect(history, isA<List>());
    });

    test('WorkerRepository earnings advance eligibility and request', () async {
      final repo = WorkerRepository.instance;
      final elig = await repo.fetchEarningsAdvanceEligibility();
      expect(elig['completedUnpaidEarningsRupees'], isNotNull);
      expect(elig['maxAdvanceAllowedRupees'], isNotNull);

      final adv = await repo.requestEarningsAdvance(300000);
      expect(adv['status'], equals('REQUESTED'));
    });

    testWidgets('WorkerTipsScreen displays tips header and received list', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: WorkerTipsScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Customer Tips & Rewards'), findsOneWidget);
      expect(find.text('TOTAL CUSTOMER TIPS'), findsOneWidget);
      expect(find.textContaining('100% of customer tips'), findsOneWidget);
    });

    testWidgets('WorkerPerformanceBonusScreen renders targets and progress', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: WorkerPerformanceBonusScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Performance & Bonuses'), findsOneWidget);
      expect(find.textContaining('Bonus Incentive'), findsOneWidget);
      expect(find.text('Incentive Bonus History'), findsOneWidget);
    });

    testWidgets('WorkerEmergencyReplacementScreen allows submitting handoff reason', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerEmergencyReplacementScreen(bookingId: 'BK-TEST-55'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Emergency Job Replacement'), findsOneWidget);
      expect(find.textContaining('For genuine emergencies only'), findsOneWidget);
      expect(find.text('Select Emergency Reason'), findsOneWidget);
    });

    testWidgets('WorkerJobQualityReportScreen displays issue category and submission form', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerJobQualityReportScreen(bookingId: 'BK-TEST-77'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Job Quality & Scope Report'), findsOneWidget);
      expect(find.text('Issue Category'), findsOneWidget);
      expect(find.text('Submit Job Quality Report'), findsOneWidget);
    });

    testWidgets('WorkerEarningsAdvanceScreen displays early access balance', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: WorkerEarningsAdvanceScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Worker Earnings Advance'), findsOneWidget);
      expect(find.text('COMPLETED UNPAID EARNINGS'), findsOneWidget);
      expect(find.text('Request Instant Advance'), findsOneWidget);
    });
  });
}
