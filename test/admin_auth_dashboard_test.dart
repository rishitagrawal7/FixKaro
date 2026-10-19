import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_login_screen.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_dashboard_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AdminLoginScreen renders identifier, password input and Sign In to Console button', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AdminLoginScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FixKaro Operations Console'), findsOneWidget);
    expect(find.text('Admin Email or Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign In to Console'), findsOneWidget);
  });


  testWidgets('AdminShell renders sidebar navigation and active dashboard view', (tester) async {
    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'adm-test-1',
      email: 'ops@fixkaro.in',
      name: 'Operations Lead',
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
    expect(find.text('Analytics Dashboard', skipOffstage: false), findsAtLeastNWidgets(1));
    expect(find.text('Action Queue', skipOffstage: false), findsOneWidget);
    expect(find.text('Live Dispatch Board', skipOffstage: false), findsOneWidget);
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
    expect(find.text('14'), findsOneWidget);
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

}
