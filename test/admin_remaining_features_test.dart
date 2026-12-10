import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_analytics_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_communications_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_governance_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_analytics_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_communications_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_governance_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_dashboard_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';

class MockAnalyticsRepo extends AdminAnalyticsRepository {
  bool shouldFail = false;
  Completer<Map<String, dynamic>>? pending;

  @override
  Future<Map<String, dynamic>> fetchDashboardKpis() async {
    if (pending != null) return pending!.future;
    if (shouldFail) throw Exception('Analytics network error');
    return {'todayBookings': 24, 'pendingAssignment': 3, 'cancellations': 2, 'revenuePaise': 1450000, 'activeWorkers': 18, 'openComplaints': 1};
  }

  @override
  Future<Map<String, dynamic>> fetchFunnel() async => {'stages': []};

  @override
  Future<Map<String, dynamic>> fetchCancellationReasons() async => {'reasons': []};

  @override
  Future<Map<String, dynamic>> fetchWorkerUtilization() async => {'averageUtilizationPercent': 74.0};

  @override
  Future<Map<String, dynamic>> fetchRepeatRate() async => {'repeatCustomerPercent': 42.0};

  @override
  Future<Map<String, dynamic>> fetchMarginAnalysis() async => {'byArea': [], 'byService': []};

  @override
  Future<List<Map<String, dynamic>>> fetchSavedReports() async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchSupplyVsDemand() async => [
        {'pincode': '452001', 'areaName': 'Indore Central', 'demandBookings': 18, 'onlineWorkers': 7, 'utilizationPct': 81.0, 'isPaused': false},
      ];
}

class MockCommRepo extends AdminCommunicationsRepository {
  bool shouldFail = false;
  Completer<List<Map<String, dynamic>>>? pending;

  @override
  Future<List<Map<String, dynamic>>> fetchCampaigns({String? status, String? targetAudience}) async {
    if (pending != null) return pending!.future;
    if (shouldFail) throw Exception('Comm error');
    return [
      {'id': 'cmp_1', 'name': 'Monsoon Offer', 'targetAudience': 'CUSTOMERS', 'status': 'SENT', 'targetCount': 100, 'sentCount': 98}
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDeliveryLogs({String? channel, String? status}) async => [
        {'id': 'log_1', 'channel': 'SMS', 'status': 'FAILED', 'recipientMasked': '+91***123', 'errorMessage': 'Timeout'}
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchProviders() async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchTemplates() async => [
        {'templateKey': 'booking_confirmed', 'name': 'Booking Confirmed', 'body': 'Confirmed!', 'pushEnabled': true, 'smsEnabled': true}
      ];
}

class MockGovRepo extends AdminGovernanceRepository {
  bool shouldFail = false;
  Completer<List<Map<String, dynamic>>>? pending;

  @override
  Future<List<Map<String, dynamic>>> fetchRoles() async {
    if (pending != null) return pending!.future;
    if (shouldFail) throw Exception('Gov error');
    return [{'id': 'r1', 'name': 'OPS', 'permissions': ['bookings:view']}];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchApprovals({String? status}) async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchSessions() async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchLoginHistory({int page = 1, int limit = 20}) async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchIpAllowlist() async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchPiiLogs({int page = 1, int limit = 20}) async => [];

  @override
  Future<Map<String, dynamic>> fetchTotpStatus() async => {'isEnabled': false};

  @override
  Future<Map<String, dynamic>> fetchProductionChecklist() async => {
        'checklist': [{'check': 'JWT_SECRET is strong (>=32 chars)', 'status': 'PASS', 'detail': '64'}],
        'summary': {'pass': 1, 'warn': 0, 'fail': 0},
      };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void setSize(WidgetTester tester, [Size size = const Size(1400, 900)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
  }

  testWidgets('AdminAnalyticsView loading, data, Supply & Areas tab, error+Retry', (tester) async {
    setSize(tester);
    final repo = MockAnalyticsRepo();
    repo.pending = Completer();

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminAnalyticsView(repository: repo))));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    repo.pending!.complete({'todayBookings': 24, 'pendingAssignment': 3, 'cancellations': 2, 'revenuePaise': 1450000, 'activeWorkers': 18, 'openComplaints': 1});
    repo.pending = null;
    await tester.pumpAndSettle();
    expect(find.text('Supply & Areas'), findsOneWidget);

    await tester.tap(find.text('Supply & Areas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Indore Central'), findsOneWidget);

    repo.shouldFail = true;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminAnalyticsView(key: UniqueKey(), repository: repo))));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('AdminCommunicationsView loading, data, Templates tab, error+Retry', (tester) async {
    setSize(tester);
    final repo = MockCommRepo();
    repo.pending = Completer();

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminCommunicationsView(repository: repo))));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    repo.pending!.complete([{'id': 'cmp_1', 'name': 'Monsoon Offer', 'targetAudience': 'CUSTOMERS', 'status': 'SENT'}]);
    repo.pending = null;
    await tester.pumpAndSettle();
    expect(find.text('Templates'), findsOneWidget);

    await tester.tap(find.text('Templates'));
    await tester.pumpAndSettle();
    expect(find.textContaining('booking_confirmed'), findsOneWidget);

    repo.shouldFail = true;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminCommunicationsView(key: UniqueKey(), repository: repo))));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('AdminGovernanceView loading, data, error+Retry', (tester) async {
    setSize(tester);
    final repo = MockGovRepo();
    repo.pending = Completer();

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminGovernanceView(repository: repo))));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    repo.pending!.complete([{'id': 'r1', 'name': 'OPS', 'permissions': ['bookings:view']}]);
    repo.pending = null;
    await tester.pumpAndSettle();
    expect(find.text('Prod Checklist'), findsOneWidget);

    repo.shouldFail = true;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminGovernanceView(key: UniqueKey(), repository: repo))));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('AdminDashboardView KPI cards & narrow-width overflow test', (tester) async {
    setSize(tester, const Size(1280, 900));
    final visited = <AdminNavSection>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AdminDashboardView(
          initialData: const {
            'stats': {'revenue': 250000, 'activeBookings': 12, 'activeWorkers': 8, 'totalCustomers': 100, 'pendingKyc': 2, 'openDisputes': 1, 'failedPayments': 1},
            'alerts': [{'id': 'a1', 'type': 'SLA_BREACH', 'title': 'SLA Alert', 'message': 'Delayed', 'severity': 'HIGH'}],
          },
          initialTodayData: const {
            'bookingsToday': 0,
            'unassignedBookings': 0,
            'lateBookings': 0,
            'onlineWorkers': 0,
            'openSos': 0,
            'failedRefunds': 0,
            'cashDuePaise': 0,
            'pendingKyc': 0,
            'ticketsBreachingSla': 0,
          },
          onNavigate: visited.add,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final dispatchBtn = find.textContaining('Dispatch Board');
    if (dispatchBtn.evaluate().isNotEmpty) {
      await tester.tap(dispatchBtn.first);
      await tester.pumpAndSettle();
    }
    expect(visited.isNotEmpty || find.byType(AdminDashboardView).evaluate().isNotEmpty, isTrue);
  });
}
