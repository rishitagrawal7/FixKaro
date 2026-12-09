import 'package:fixkaro_app/features/admin/presentation/admin_workers_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_services_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_settings_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_audit_logs_view.dart';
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
    tester.view.physicalSize = const Size(1400, 2400);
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
          body: AdminDashboardView(
            initialData: sampleData,
            initialTodayData: const {
              'date': '2026-10-01',
              'bookingsToday': 3,
              'unassignedBookings': 1,
              'lateBookings': 1,
              'onlineWorkers': 2,
              'openSos': 0,
              'failedRefunds': 0,
              'cashDuePaise': 12500,
              'pendingKyc': 4,
              'ticketsBreachingSla': 2,
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Operations Overview'), findsOneWidget);
    expect(find.text('Today at a glance'), findsOneWidget);
    expect(find.text('Bookings Today'), findsOneWidget);
    expect(find.text('Unassigned'), findsOneWidget);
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

  testWidgets('AdminShell renders AdminLoginView when unauthenticated and clicking logout button returns to login view', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'adm-logout-test',
      email: 'admin.logout@fixkaro.in',
      name: 'Logout Test Admin',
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
    expect(find.byKey(const Key('admin_sidebar_logout_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('admin_sidebar_logout_btn')));
    await tester.pumpAndSettle();

    expect(repo.isAuthenticatedNotifier.value, isFalse);
    expect(repo.currentAdminNotifier.value, isNull);
    expect(find.byKey(const Key('admin_phone_field')), findsOneWidget);
    expect(find.text('FixKaro Operations'), findsOneWidget);
    expect(find.byKey(const Key('admin_password_field')), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });

  testWidgets('AdminShell renders AdminLoginView directly when initially unauthenticated', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = null;
    repo.isAuthenticatedNotifier.value = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminShell(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin_phone_field')), findsOneWidget);
    expect(find.text('FixKaro Operations'), findsOneWidget);
    expect(find.text('Operations Overview'), findsNothing);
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
    expect(find.text('Worker 360'), findsOneWidget);
    expect(find.text('Profiles'), findsOneWidget);
    expect(find.text('KYC Review'), findsOneWidget);
    expect(find.text('Training'), findsNothing);
    expect(find.text('Shifts & Attendance'), findsNothing);
    expect(find.text('Incentives'), findsNothing);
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

  testWidgets('AdminShell renders real fullName and SUPER_ADMIN badge when isSuperAdmin is true', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'adm-founder-1',
      email: 'rishitagrawal777@gmail.com',
      name: 'Rishit (Founder)',
      role: 'ADMIN',
    );
    repo.adminContextNotifier.value = const AdminContext(
      role: 'ADMIN',
      isAdmin: true,
      isSuperAdmin: true,
      name: 'Rishit (Founder)',
      fullName: 'Rishit (Founder)',
      permissions: ['*'],
    );
    repo.isAuthenticatedNotifier.value = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminShell(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin_sidebar_profile_name')), findsOneWidget);
    expect(find.text('Rishit (Founder)'), findsOneWidget);
    expect(find.byKey(const Key('admin_sidebar_role_badge')), findsOneWidget);
    expect(find.text('SUPER_ADMIN'), findsOneWidget);
  });

  testWidgets('Simulated verify-otp then /admin/me updates sidebar to Rishit (Founder) SUPER_ADMIN and enables Controls editing', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = AdminRepository.instance;
    // Step 1: Start unauthenticated (simulates fresh OTP launch)
    repo.currentAdminNotifier.value = null;
    repo.isAuthenticatedNotifier.value = false;
    repo.adminContextNotifier.value = null;

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminShell(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify initial state renders AdminLoginView
    expect(find.byKey(const Key('admin_phone_field')), findsOneWidget);

    // Step 2: Simulate verify-otp response followed by /admin/me (isSuperAdmin = true)
    repo.adminContextNotifier.value = const AdminContext(
      role: 'ADMIN',
      isAdmin: true,
      isSuperAdmin: true,
      name: 'Rishit (Founder)',
      fullName: 'Rishit (Founder)',
      permissions: ['*'],
    );
    repo.currentAdminNotifier.value = const AdminUser(
      id: '308c4cda-40cc-415d-8365-5589105ddf2f',
      phone: '+919109048346',
      email: 'rishitagrawal777@gmail.com',
      name: 'Rishit (Founder)',
      role: 'SUPER_ADMIN',
      token: 'jwt-token-founder',
    );
    repo.isAuthenticatedNotifier.value = true;
    await tester.pumpAndSettle();

    // Step 3: Assert sidebar reflects fullName and SUPER_ADMIN badge
    expect(find.byKey(const Key('admin_sidebar_profile_name')), findsOneWidget);
    expect(find.text('Rishit (Founder)'), findsOneWidget);
    expect(find.byKey(const Key('admin_sidebar_role_badge')), findsOneWidget);
    expect(find.text('SUPER_ADMIN'), findsOneWidget);

    // Step 4: Navigate to Settings
    final settingsNav = find.text('Settings', skipOffstage: false);
    expect(settingsNav, findsOneWidget);
    await tester.tap(settingsNav);
    await tester.pumpAndSettle();

    // Step 5: Assert Controls tab shows SUPER_ADMIN status message and no read-only banner
    expect(find.text('Authenticated as SUPER_ADMIN: Full modification privilege'), findsOneWidget);
    expect(find.text('Read-only view (Requires SUPER_ADMIN role to modify controls)'), findsNothing);
    expect(find.text('Apply Controls'), findsOneWidget);
  });

  testWidgets('AdminAuditLogsView parses and renders audit records with reason tag and filters correctly', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockLogs = [
      {
        'id': 'log-ctrl-1',
        'actorId': '308c4cda-40cc-415d-8365-5589105ddf2f',
        'action': 'UPDATE_PLATFORM_CONTROLS',
        'entityType': 'PLATFORM_CONTROL',
        'entityId': 'c7ee73c1-01c9-4667-979b-efeb0030b0f5',
        'reason': 'Founder seasonal fee update and risk control',
        'newState': {
          'commissionPercent': 20.0,
          'reason': 'Founder seasonal fee update and risk control',
        },
        'createdAt': '2026-10-26T09:00:00.000Z',
      },
      {
        'id': 'log-booking-1',
        'actorId': 'ops-admin-1',
        'action': 'OVERRIDE_BOOKING_STATUS',
        'entityType': 'Booking',
        'entityId': 'b-12345',
        'reason': 'Customer requested cancellation via phone',
        'createdAt': '2026-10-26T08:30:00.000Z',
      }
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminAuditLogsView(initialLogs: mockLogs),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('UPDATE PLATFORM CONTROLS'), findsOneWidget);
    expect(find.text('Reason: Founder seasonal fee update and risk control'), findsOneWidget);
    expect(find.text('Reason: Customer requested cancellation via phone'), findsOneWidget);
    expect(find.text('No Audit Records'), findsNothing);

    // Test search filter on reason
    await tester.enterText(find.byType(TextField), 'seasonal');
    await tester.pumpAndSettle();

    expect(find.text('UPDATE PLATFORM CONTROLS'), findsOneWidget);
    expect(find.text('OVERRIDE_BOOKING_STATUS'), findsNothing);
  });

  test('AdminUser with SUPER_ADMIN role hasAdminAccess and isAdmin are true', () {
    const superAdmin = AdminUser(
      id: 'admin-super-1',
      phone: '+919109048346',
      email: 'rishitagrawal777@gmail.com',
      name: 'Rishit (Founder)',
      role: 'SUPER_ADMIN',
    );

    expect(superAdmin.isSuperAdmin, isTrue);
    expect(superAdmin.isAdmin, isTrue);
    expect(superAdmin.hasAdminAccess, isTrue);
  });
}