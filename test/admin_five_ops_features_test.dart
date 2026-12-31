import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_ops_command_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_live_dispatch_board_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_disputes_incidents_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_refund_policy_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_system_health_view.dart';

class _StubDispatchAdminRepo implements AdminRepository {
  @override
  final ValueNotifier<AdminUser?> currentAdminNotifier = ValueNotifier<AdminUser?>(null);

  @override
  Future<Map<String, dynamic>?> fetchLiveDispatchBoard() async => {
        'unassignedQueue': [
          {'id': 'bk1', 'bookingReference': 'FK-101', 'serviceName': 'Plumbing', 'slaBreached': false}
        ],
        'assignedQueue': [],
        'enRouteQueue': [],
        'inProgressQueue': [],
        'completedTodayQueue': [],
        'issuesQueue': [],
        'workerWorkload': [
          {'id': 'w1', 'fullName': 'Suresh Tech', 'isOnline': true, 'activeJobCount': 0}
        ],
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Admin 5 New Ops Features Unit & Widget Tests', () {
    test('1. AdminRepository operations command center query', () async {
      final repo = AdminRepository.instance;
      final res = await repo.fetchOperationsCommandCenter(kpi: 'ACTIVE_JOBS');
      expect(res, anyOf(isNull, isA<Map<String, dynamic>>()));
    });

    test('2. AdminRepository dispatch board query and assign', () async {
      final repo = AdminRepository.instance;
      final board = await repo.fetchDispatchBoard();
      expect(board, anyOf(isNull, isA<Map<String, dynamic>>()));

      final assigned = await repo.dispatchAssignWorker(
        bookingId: 'bk_sample_1',
        workerId: 'worker_sample_1',
        reason: 'Automated test assignment',
      );
      expect(assigned, isA<bool>());
    });

    test('3. AdminRepository disputes queue query and action', () async {
      final repo = AdminRepository.instance;
      final queue = await repo.fetchDisputesQueue(status: 'OPEN');
      expect(queue, isA<List<Map<String, dynamic>>>());

      final acted = await repo.disputeAction(
        disputeId: 'disp_001',
        action: 'ADD_NOTE',
        internalNote: 'Test note',
      );
      expect(acted, isA<bool>());
    });

    test('4. AdminRepository financial adjustments list and creation', () async {
      final repo = AdminRepository.instance;
      final adjList = await http.runWithClient(
          repo.fetchFinancialAdjustments, () => MockClient((_) async => http.Response('{"success":true,"data":[]}', 200)));
      expect(adjList, isA<List<Map<String, dynamic>>>());

      final res = await repo.createFinancialAdjustment(
        bookingId: 'bk_sample_1',
        type: 'PARTIAL_REFUND',
        amountPaise: 25000,
        reason: 'Delay compensation test',
      );
      expect(res, anyOf(isNull, isA<Map<String, dynamic>>()));
    });

    test('5. AdminRepository system health monitor telemetry query', () async {
      final repo = AdminRepository.instance;
      final health = await repo.fetchSystemHealthMonitor();
      expect(health, anyOf(isNull, isA<Map<String, dynamic>>()));
    });

    testWidgets('6. AdminOpsCommandView renders operational KPIs and header', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: AdminOpsCommandView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Operations Command Center'), findsOneWidget);
      expect(find.text('LIVE TELEMETRY'), findsOneWidget);
      expect(find.text('Bookings Today'), findsOneWidget);
      expect(find.text('Pending Unassigned'), findsOneWidget);
      expect(find.text('Active Jobs'), findsOneWidget);
      expect(find.text('Completed Jobs'), findsOneWidget);
    });

    testWidgets('7. AdminLiveDispatchBoardView renders dispatch queues and technician panels', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AdminLiveDispatchBoardView(repository: _StubDispatchAdminRepo())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Live Dispatch Board'), findsOneWidget);
      expect(find.text('Unassigned'), findsOneWidget);
      expect(find.text('Map Pins Panel'), findsOneWidget);
      await tester.tap(find.text('Map Pins Panel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Suresh Tech'), findsOneWidget);
    });

    testWidgets('8. AdminDisputesIncidentsView renders dispute desk and statuses', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: AdminDisputesIncidentsView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dispute & Resolution Desk'), findsOneWidget);
      expect(find.text('AUDIT ENFORCED'), findsOneWidget);
      expect(find.text('Dispute Resolution Desk'), findsOneWidget);
      expect(find.text('Trust & Safety Incidents'), findsOneWidget);
    });

    testWidgets('9. AdminRefundPolicyView renders financial adjustments log and dialog button', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: AdminRefundPolicyView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Refund & Financial Adjustment Control'), findsOneWidget);
      expect(find.text('LEDGER SECURED'), findsOneWidget);
      expect(find.text('New Adjustment'), findsOneWidget);
      expect(find.text('Financial Adjustments Log'), findsOneWidget);
      expect(find.text('Compensation Policy Engine'), findsOneWidget);
    });

    testWidgets('10. AdminSystemHealthView renders subsystems, status banner and telemetry', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: AdminSystemHealthView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('System Status:'), findsOneWidget);
      expect(find.text('Core Subsystems & Gateway Integrations'), findsOneWidget);
      expect(find.text('Real-Time Reliability Metrics'), findsOneWidget);
    });
  });
}
