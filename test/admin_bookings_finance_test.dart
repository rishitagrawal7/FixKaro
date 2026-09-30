import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_payments_payouts_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AdminBookingsView renders bookings and manual dispatch actions', (tester) async {
    final sampleBookings = [
      {
        'id': 'bk-uuid-1',
        'bookingReference': 'FK-2026-001',
        'status': 'CONFIRMED',
        'totalPaise': 59900,
        'scheduledStartTime': '2026-08-26 10:00 AM',
      },
      {
        'id': 'bk-uuid-2',
        'bookingReference': 'FK-2026-002',
        'status': 'ASSIGNED',
        'totalPaise': 129900,
        'scheduledStartTime': '2026-08-26 02:00 PM',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminBookingsView(initialBookings: sampleBookings),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FK-2026-001'), findsOneWidget);
    expect(find.text('FK-2026-002'), findsOneWidget);
    expect(find.text('₹599'), findsOneWidget);
    expect(find.text('₹1299'), findsOneWidget);
    expect(find.text('Assign Worker'), findsOneWidget);
    expect(find.text('Unassign'), findsOneWidget);
  });

  testWidgets('AdminPaymentsPayoutsView renders ledger and payout approvals', (tester) async {
    final samplePayments = [
      {
        'id': 'pay-001',
        'bookingId': 'bk-uuid-1',
        'status': 'CAPTURED',
        'amountPaise': 59900,
        'method': 'UPI_INTENT',
      },
    ];

    final samplePayouts = [
      {
        'id': 'payout-101',
        'workerId': 'wrk-01',
        'status': 'PROCESSING',
        'amountPaise': 245000,
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminPaymentsPayoutsView(
            initialPayments: samplePayments,
            initialPayouts: samplePayouts,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Customer Payments Ledger'), findsOneWidget);
    expect(find.text('Worker Payout Approvals'), findsOneWidget);
    expect(find.text('₹599.00'), findsOneWidget);
    expect(find.text('Refund'), findsOneWidget);

    // Switch to Payouts tab
    await tester.tap(find.text('Worker Payout Approvals'));
    await tester.pumpAndSettle();

    expect(find.text('₹2450.00'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
  });
}
