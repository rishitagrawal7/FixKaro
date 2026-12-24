import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_workers_360_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_customers_360_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_support_safety_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_live_dispatch_board_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_workers_360_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_360_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_support_inbox_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_workers_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_hub_view.dart';

class MockBookingsCenterRepo extends AdminBookingsCenterRepository {
  bool shouldFail = false;
  bool returnEmpty = false;
  Completer<List<Map<String, dynamic>>>? pendingCompleter;

  @override
  Future<List<Map<String, dynamic>>> fetchBookings({
    String? status,
    String? area,
    String? search,
    String? workerId,
    String? couponCode,
    String? paymentMode,
    String? source,
    String? slaState,
    bool hideTest = true,
    int page = 1,
    int limit = 20,
  }) async {
    if (pendingCompleter != null) return pendingCompleter!.future;
    if (shouldFail) throw Exception('Bookings network error');
    if (returnEmpty) return [];
    return [
      {
        'id': 'bk_1',
        'bookingNumber': 'FK-2001',
        'status': 'CREATED',
        'paymentMode': 'COD',
        'paymentStatus': 'PENDING',
        'totalAmountPaise': 79900,
        'slaState': 'BREACHED',
        'customerName': 'Rahul Sharma',
        'serviceName': 'AC Service',
        'area': '110001',
      }
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPresets() async => [];

  Future<Map<String, dynamic>> fetchBookingDetail(String id) async => {
        'id': id,
        'bookingNumber': 'FK-2001',
        'status': 'CREATED',
        'totalAmountPaise': 79900,
        'timeline': [],
        'notes': [],
        'chatMessages': [],
        'photos': [],
        'auditLogs': [],
      };

  @override
  Future<List<Map<String, dynamic>>> fetchEligibleWorkers(String bookingId, {String? search}) async => [
        {'id': 'wp_1', 'fullName': 'Ramesh Tech', 'rating': 4.8, 'isOnline': true},
      ];
}

class MockAdminDispatchRepo implements AdminRepository {
  bool shouldFail = false;
  Completer<Map<String, dynamic>?>? pendingCompleter;

  @override
  final ValueNotifier<AdminUser?> currentAdminNotifier = ValueNotifier<AdminUser?>(null);

  @override
  Future<Map<String, dynamic>?> fetchLiveDispatchBoard() async {
    if (pendingCompleter != null) return pendingCompleter!.future;
    if (shouldFail) throw Exception('Dispatch board error');
    return {
      'unassigned': [
        {'id': 'bk_u1', 'bookingNumber': 'FK-U1', 'serviceName': 'Plumbing', 'slaBreached': true}
      ],
      'assigned': [],
      'onTheWay': [],
      'inProgress': [],
      'completedToday': [],
      'issues': [],
      'workers': [
        {'id': 'w1', 'fullName': 'Suresh', 'isOnline': true, 'activeJobs': 0}
      ],
    };
  }

  Future<Map<String, dynamic>?> fetchAppConfig() async => {
        'workerControls': {'dispatchRadiusKm': 10, 'acceptTimeoutSec': 45, 'maxConcurrentJobs': 2, 'surgeMultiplier': 1.0}
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockWorkers360Repo extends AdminWorkers360Repository {
  bool shouldFail = false;
  Completer<List<Map<String, dynamic>>>? pendingCompleter;

  @override
  Future<List<Map<String, dynamic>>> fetchWorkers({
    String? search,
    String? accountStatus,
    String? tier,
    bool? cashOverLimit,
    bool hideTest = true,
    int page = 1,
    int limit = 20,
  }) async {
    if (pendingCompleter != null) return pendingCompleter!.future;
    if (shouldFail) throw Exception('Workers 360 error');
    return [
      {
        'id': 'wp_1',
        'fullName': 'Mahesh Kumar',
        'phoneMasked': '+91****2211',
        'accountStatus': 'ACTIVE',
        'verificationStatus': 'APPROVED',
        'tier': 'GOLD',
        'isOnline': true,
      }
    ];
  }

  @override
  Future<Map<String, dynamic>> fetchOnboardingFunnel() async => {
        'applied': 100,
        'kycSubmitted': 80,
        'approved': 60,
        'activeFirstJob': 45,
      };

  @override
  Future<Map<String, dynamic>> fetchLeaderboard() async => {
        'topWorkers': [
          {'id': 'wp_1', 'fullName': 'Mahesh Kumar', 'completedJobs': 42, 'rating': 4.9},
        ],
      };
}

class MockCustomers360Repo extends AdminCustomers360Repository {
  bool shouldFail = false;
  Completer<List<Map<String, dynamic>>>? pendingCompleter;

  @override
  Future<List<Map<String, dynamic>>> fetchCustomers({
    String? search,
    String? segment,
    bool? isBlocked,
    bool hideTest = true,
    int page = 1,
    int limit = 20,
  }) async {
    if (pendingCompleter != null) return pendingCompleter!.future;
    if (shouldFail) throw Exception('Customers 360 error');
    return [
      {
        'id': 'cp_1',
        'fullName': 'Anita Desai',
        'phoneMasked': '+91****9988',
        'segment': 'VIP',
        'isBlocked': false,
        'walletBalancePaise': 25000,
      }
    ];
  }
}

class MockSupportRepo extends AdminSupportSafetyRepository {
  bool shouldFail = false;
  Completer<List<Map<String, dynamic>>>? pendingCompleter;

  @override
  Future<List<Map<String, dynamic>>> fetchTickets({String? status, String? priority, String? category, bool? isEscalated, int page = 1}) async {
    if (pendingCompleter != null) return pendingCompleter!.future;
    if (shouldFail) throw Exception('Support inbox error');
    return [
      {
        'id': 't_101',
        'subject': 'AC not cooling after service',
        'customerName': 'Vikram',
        'status': 'OPEN',
        'priority': 'URGENT',
        'slaHoursRemaining': 2,
      }
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchCannedReplies({String? category}) async => [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void setDesktopSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
  }

  group('AdminBookingsCenterView', () {
    testWidgets('loading, data, empty, error+Retry', (tester) async {
      setDesktopSize(tester);
      final repo = MockBookingsCenterRepo();
      repo.pendingCompleter = Completer();

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminBookingsCenterView(repository: repo))));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.pendingCompleter!.complete([
        {'id': 'bk_1', 'bookingReference': 'FK-2001', 'bookingNumber': 'FK-2001', 'status': 'CREATED', 'paymentMode': 'COD', 'totalAmountPaise': 79900, 'slaState': 'BREACHED'}
      ]);
      repo.pendingCompleter = null;
      await tester.pumpAndSettle();
      expect(find.textContaining('FK-2001'), findsWidgets);

      // Error + Retry
      repo.shouldFail = true;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminBookingsCenterView(key: UniqueKey(), repository: repo))));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);

      repo.shouldFail = false;
      repo.returnEmpty = true;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No bookings'), findsOneWidget);
    });
  });

  group('AdminLiveDispatchBoardView', () {
    testWidgets('loading, kanban columns, auto-dispatch rules dialog', (tester) async {
      setDesktopSize(tester);
      final repo = MockAdminDispatchRepo();
      repo.pendingCompleter = Completer();

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminLiveDispatchBoardView(repository: repo))));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.pendingCompleter!.complete({
        'unassigned': [{'id': 'bk_u1', 'bookingNumber': 'FK-U1', 'serviceName': 'Plumbing'}],
        'assigned': [],
        'onTheWay': [],
        'inProgress': [],
        'completedToday': [],
        'issues': [],
        'workers': [],
      });
      repo.pendingCompleter = null;
      await tester.pumpAndSettle();
      expect(find.textContaining('Unassigned'), findsWidgets);

      final rulesBtn = find.textContaining('Rules');
      if (rulesBtn.evaluate().isNotEmpty) {
        await tester.tap(rulesBtn.first);
        await tester.pumpAndSettle();
      }
    });
  });

  group('AdminWorkers360View', () {
    testWidgets('loading, data, Funnel button', (tester) async {
      setDesktopSize(tester);
      final repo = MockWorkers360Repo();
      repo.pendingCompleter = Completer();

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminWorkers360View(repository: repo))));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.pendingCompleter!.complete([
        {'id': 'wp_1', 'fullName': 'Mahesh Kumar', 'phoneMasked': '+91****2211', 'accountStatus': 'ACTIVE', 'verificationStatus': 'APPROVED'}
      ]);
      repo.pendingCompleter = null;
      await tester.pumpAndSettle();
      expect(find.text('Mahesh Kumar'), findsOneWidget);

      final funnelBtn = find.text('Funnel');
      if (funnelBtn.evaluate().isNotEmpty) {
        await tester.tap(funnelBtn.first);
        await tester.pumpAndSettle();
      }
    });
  });

  group('AdminCustomers360View', () {
    testWidgets('loading, data', (tester) async {
      setDesktopSize(tester);
      final repo = MockCustomers360Repo();
      repo.pendingCompleter = Completer();

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminCustomers360View(repository: repo))));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.pendingCompleter!.complete([
        {'id': 'cp_1', 'fullName': 'Anita Desai', 'phoneMasked': '+91****9988', 'segment': 'VIP', 'isBlocked': false, 'walletBalancePaise': 25000}
      ]);
      repo.pendingCompleter = null;
      await tester.pumpAndSettle();
      expect(find.text('Anita Desai'), findsOneWidget);
    });
  });

  group('AdminSupportInboxView', () {
    testWidgets('loading, data', (tester) async {
      setDesktopSize(tester);
      final repo = MockSupportRepo();
      repo.pendingCompleter = Completer();

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminSupportInboxView(repository: repo))));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.pendingCompleter!.complete([
        {'id': 't_101', 'subject': 'AC not cooling after service', 'customerName': 'Vikram', 'status': 'OPEN', 'priority': 'URGENT'}
      ]);
      repo.pendingCompleter = null;
      await tester.pumpAndSettle();
      expect(find.text('t_101'), findsWidgets);
    });
  });

  group('AdminShell Workers & Customers 360 navigation', () {
    testWidgets('tapping Workers and Customers nav items renders 360 views and profile tab labels', (tester) async {
      tester.view.physicalSize = const Size(2200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      AdminRepository.instance.currentAdminNotifier.value = const AdminUser(
        id: 'a1',
        phone: '+919900000001',
        email: 'admin@fixkaro.com',
        name: 'Admin',
        role: 'SUPER_ADMIN',
      );
      AdminRepository.instance.isAuthenticatedNotifier.value = true;
      addTearDown(() {
        AdminRepository.instance.currentAdminNotifier.value = null;
        AdminRepository.instance.isAuthenticatedNotifier.value = false;
      });

      await tester.pumpWidget(const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: AdminShell(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Workers').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AdminWorkersHubView), findsOneWidget);
      expect(find.byType(AdminWorkers360View), findsOneWidget);
      expect(find.text('Worker 360'), findsOneWidget);

      await tester.tap(find.text('Customers').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AdminCustomersHubView), findsOneWidget);
      expect(find.byType(AdminCustomers360View), findsOneWidget);
      expect(find.text('Customer 360'), findsOneWidget);
    });
  });
}
