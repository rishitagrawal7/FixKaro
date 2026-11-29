import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_dashboard_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleDashboardData = {
    'stats': {
      'revenue': 250000,
      'activeBookings': 42,
      'activeWorkers': 18,
      'totalCustomers': 350,
      'pendingKyc': 5,
      'openDisputes': 3,
      'failedPayments': 2,
    },
    'alerts': [
      {
        'id': 'alt-1',
        'type': 'SLA_BREACH',
        'title': 'SLA Warning',
        'message': 'Booking BK-101 delayed assignment',
        'severity': 'HIGH',
      },
      {
        'id': 'alt-2',
        'type': 'PAYMENT_FAILED',
        'title': 'Payment Error',
        'message': 'Payment #882 failed gateway check',
        'severity': 'CRITICAL',
      },
    ],
  };

  testWidgets('Dashboard KPI cards, queue items, alerts and command button trigger navigation', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    AdminNavSection? navigatedSection;

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminDashboardView(
            initialData: sampleDashboardData,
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
            onNavigate: (section) {
              navigatedSection = section;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Open Operations Command button -> dispatchBoard
    final opCommandFinder = find.text('Open Operations Command');
    expect(opCommandFinder, findsOneWidget);
    await tester.ensureVisible(opCommandFinder);
    await tester.tap(opCommandFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.dispatchBoard));

    // 2. Active Bookings metric card -> bookings
    final activeBookingsFinder = find.text('Active Bookings');
    expect(activeBookingsFinder, findsOneWidget);
    await tester.ensureVisible(activeBookingsFinder);
    await tester.tap(activeBookingsFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.bookings));

    // 3. Active Workers metric card -> workers
    final activeWorkersFinder = find.text('Active Workers');
    expect(activeWorkersFinder, findsOneWidget);
    await tester.ensureVisible(activeWorkersFinder);
    await tester.tap(activeWorkersFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.workers));

    // 4. Total Customers metric card -> customers
    final totalCustomersFinder = find.text('Total Customers');
    expect(totalCustomersFinder, findsOneWidget);
    await tester.ensureVisible(totalCustomersFinder);
    await tester.tap(totalCustomersFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.customers));

    // 5. Pending KYC metric card -> kyc
    final pendingKycFinder = find.text('Pending KYC').last;
    expect(pendingKycFinder, findsOneWidget);
    await tester.ensureVisible(pendingKycFinder);
    await tester.tap(pendingKycFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.kyc));

    // 6. Open Disputes metric card -> issuesEscalations
    final openDisputesFinder = find.text('Open Disputes');
    expect(openDisputesFinder, findsOneWidget);
    await tester.ensureVisible(openDisputesFinder);
    await tester.tap(openDisputesFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.issuesEscalations));

    // 7. Queue Item: Pending KYC Reviews -> kyc
    final queueKycFinder = find.text('Pending KYC Reviews');
    expect(queueKycFinder, findsOneWidget);
    await tester.ensureVisible(queueKycFinder);
    await tester.tap(queueKycFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.kyc));

    // 8. Queue Item: Open Dispute Tickets -> issuesEscalations
    final queueDisputeFinder = find.text('Open Dispute Tickets');
    expect(queueDisputeFinder, findsOneWidget);
    await tester.ensureVisible(queueDisputeFinder);
    await tester.tap(queueDisputeFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.issuesEscalations));

    // 9. Queue Item: Failed Payments -> payments
    final queuePaymentsFinder = find.text('Failed Payments');
    expect(queuePaymentsFinder, findsOneWidget);
    await tester.ensureVisible(queuePaymentsFinder);
    await tester.tap(queuePaymentsFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.payments));

    // 10. Alert row: SLA Warning -> bookings
    final slaAlertFinder = find.text('SLA Warning');
    expect(slaAlertFinder, findsOneWidget);
    await tester.ensureVisible(slaAlertFinder);
    await tester.tap(slaAlertFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.bookings));

    // 11. Alert row: Payment Error -> payments
    final paymentAlertFinder = find.text('Payment Error');
    expect(paymentAlertFinder, findsOneWidget);
    await tester.ensureVisible(paymentAlertFinder);
    await tester.tap(paymentAlertFinder);
    await tester.pumpAndSettle();
    expect(navigatedSection, equals(AdminNavSection.payments));
  });
}
