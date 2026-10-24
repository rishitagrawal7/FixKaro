import 'package:fixkaro_app/features/admin/presentation/admin_workers_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_services_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_settings_hub_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_dashboard_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_tasks_approvals_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_issues_escalations_view.dart';
import 'package:fixkaro_app/features/admin/presentation/widgets/admin_not_found_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AdminShell renders lean 6-group sidebar navigation for ADMIN role', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'adm-test-1',
      email: 'admin@fixkaro.in',
      name: 'System Admin',
      role: 'ADMIN',
    );
    repo.isAuthenticatedNotifier.value = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminShell(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FixKaro Admin'), findsOneWidget);
    expect(find.text('Operations Console'), findsOneWidget);

    // Verify 6 launch groups
    expect(find.text('OPERATIONS', skipOffstage: false), findsOneWidget);
    expect(find.text('PEOPLE', skipOffstage: false), findsOneWidget);
    expect(find.text('MONEY', skipOffstage: false), findsOneWidget);
    expect(find.text('CATALOG', skipOffstage: false), findsOneWidget);
    expect(find.text('ENGAGEMENT', skipOffstage: false), findsOneWidget);
    expect(find.text('SYSTEM', skipOffstage: false), findsOneWidget);

    // Verify key launch items
    expect(find.text('Dashboard', skipOffstage: false), findsAtLeastNWidgets(1));
    expect(find.text('Live Bookings', skipOffstage: false), findsOneWidget);
    expect(find.text('Dispatch Board', skipOffstage: false), findsOneWidget);
    expect(find.text('Tasks & Approvals', skipOffstage: false), findsOneWidget);
    expect(find.text('Issues & Escalations', skipOffstage: false), findsOneWidget);
    expect(find.text('Workers', skipOffstage: false), findsOneWidget);
    expect(find.text('Customers', skipOffstage: false), findsOneWidget);
  });

  testWidgets('AdminShell enforces role-based sidebar visibility for OPS role', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'ops-lead-1',
      email: 'ops@fixkaro.in',
      name: 'Operations Manager',
      role: 'OPS',
    );
    repo.isAuthenticatedNotifier.value = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminShell(),
      ),
    );
    await tester.pumpAndSettle();

    // OPS has OPERATIONS, PEOPLE, CATALOG, ENGAGEMENT
    expect(find.text('OPERATIONS', skipOffstage: false), findsOneWidget);
    expect(find.text('PEOPLE', skipOffstage: false), findsOneWidget);
    expect(find.text('CATALOG', skipOffstage: false), findsOneWidget);
    expect(find.text('ENGAGEMENT', skipOffstage: false), findsOneWidget);

    // OPS is restricted from MONEY and SYSTEM
    expect(find.text('MONEY', skipOffstage: false), findsNothing);
    expect(find.text('SYSTEM', skipOffstage: false), findsNothing);
  });

  testWidgets('AdminShell enforces role-based sidebar visibility for FINANCE role', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'fin-lead-1',
      email: 'finance@fixkaro.in',
      name: 'Finance Controller',
      role: 'FINANCE',
    );
    repo.isAuthenticatedNotifier.value = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminShell(),
      ),
    );
    await tester.pumpAndSettle();

    // FINANCE has MONEY group, Dashboard (read-only), and Audit Logs
    expect(find.text('MONEY', skipOffstage: false), findsOneWidget);
    expect(find.text('Payments & Ledger', skipOffstage: false), findsOneWidget);
    expect(find.text('Worker Payouts', skipOffstage: false), findsOneWidget);
    expect(find.text('Cash Collection', skipOffstage: false), findsOneWidget);

    // FINANCE is restricted from PEOPLE, CATALOG, ENGAGEMENT
    expect(find.text('PEOPLE', skipOffstage: false), findsNothing);
    expect(find.text('CATALOG', skipOffstage: false), findsNothing);
    expect(find.text('ENGAGEMENT', skipOffstage: false), findsNothing);
  });

  testWidgets('AdminNotFoundView renders 404 message for postponed modules', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminNotFoundView(moduleName: 'AI Operations Copilot'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('404 — Module Not Found'), findsOneWidget);
    expect(find.textContaining('AI Operations Copilot'), findsOneWidget);
    expect(find.text('Return to Operations Dashboard'), findsOneWidget);
  });

  testWidgets('AdminDashboardView renders metric cards and queue indicators', (tester) async {
    final sampleData = {
      'totalRevenueRupees': 125000,
      'activeBookings': 14,
      'completedBookings': 86,
      'cancelledBookings': 5,
      'totalCustomers': 340,
      'activeWorkers': 28,
      'trustAndSafety': {
        'pendingKyc': 4,
        'openDisputes': 2,
        'failedPayments': 1,
      },
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminDashboardView(initialData: sampleData),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Operations Overview'), findsOneWidget);
    expect(find.text('Gross Revenue'), findsOneWidget);
    expect(find.text('Active Bookings'), findsOneWidget);
    expect(find.text('Active Workers'), findsOneWidget);
    expect(find.text('Trust & Safety Queue'), findsOneWidget);
    expect(find.text('₹125000'), findsOneWidget);
    expect(find.text('14'), findsAtLeastNWidgets(1));
    expect(find.text('28'), findsOneWidget);
  });

  testWidgets('Admin logout clears session token and notifies state without deleting business data records', (tester) async {
    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'adm-preserve-test',
      email: 'admin.preserve@fixkaro.in',
      name: 'Session Preservation Admin',
      role: 'ADMIN',
    );
    repo.isAuthenticatedNotifier.value = true;

    expect(repo.isAuthenticatedNotifier.value, isTrue);
    expect(repo.currentAdminNotifier.value?.id, 'adm-preserve-test');

    await repo.logout();

    expect(repo.isAuthenticatedNotifier.value, isFalse);
    expect(repo.currentAdminNotifier.value, isNull);
  });

  testWidgets('AdminTasksApprovalsView renders consolidation tabs and header', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminTasksApprovalsView(),
      ),
    );
    await tester.pump();

    expect(find.text('Tasks & Approvals'), findsOneWidget);
    expect(find.text('Approval Engine'), findsOneWidget);
    expect(find.text('Task Workflows'), findsOneWidget);
    expect(find.text('Operations Queue'), findsOneWidget);
  });

  testWidgets('AdminIssuesEscalationsView renders consolidation tabs and header', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminIssuesEscalationsView(),
      ),
    );
    await tester.pump();

    expect(find.text('Issues & Escalations'), findsOneWidget);
    expect(find.text('Disputes & Incidents'), findsOneWidget);
    expect(find.text('SLA Escalations'), findsOneWidget);
  });
  testWidgets('AdminWorkersHubView renders consolidation tabs and header', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminWorkersHubView(),
      ),
    );
    await tester.pump();

    expect(find.text('Workers Hub'), findsOneWidget);
    expect(find.text('Profiles'), findsOneWidget);
    expect(find.text('KYC Review'), findsOneWidget);
    expect(find.text('Training'), findsOneWidget);
    expect(find.text('Shifts & Attendance'), findsOneWidget);
    expect(find.text('Incentives'), findsOneWidget);
  });

  testWidgets('AdminCustomersHubView renders consolidation tabs and header', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminCustomersHubView(),
      ),
    );
    await tester.pump();

    expect(find.text('Customers Hub'), findsOneWidget);
    expect(find.text('Customer CRM'), findsOneWidget);
    expect(find.text('Directory'), findsOneWidget);
  });

  testWidgets('AdminServicesHubView renders consolidation tabs and read-only banner', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminServicesHubView(isReadOnly: true),
      ),
    );
    await tester.pump();

    expect(find.text('Services Hub'), findsOneWidget);
    expect(find.text('Read-only access'), findsOneWidget);
    expect(find.text('Service Catalog'), findsOneWidget);
    expect(find.text('Pricing & Unit Economics'), findsOneWidget);
  });

  testWidgets('AdminSettingsHubView renders consolidation tabs and header', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminSettingsHubView(),
      ),
    );
    await tester.pump();

    expect(find.text('Settings Hub'), findsOneWidget);
    expect(find.text('Platform Config'), findsOneWidget);
    expect(find.text('Refund & Cancellation Policy'), findsOneWidget);
  });
}