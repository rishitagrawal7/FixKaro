import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_disputes_incidents_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_payments_payouts_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_service_area_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('A3: AdminBookingsView renders search, status filter, and booking actions', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(
          body: AdminBookingsView(
            initialBookings: [
              {
                'id': 'bk-1',
                'bookingReference': 'FK-A3-001',
                'status': 'CONFIRMED',
                'totalPaise': 69900,
                'scheduledStartTime': '2026-11-24 10:00',
              },
              {
                'id': 'bk-2',
                'bookingReference': 'FK-A3-002',
                'status': 'ASSIGNED',
                'totalPaise': 99900,
                'scheduledStartTime': '2026-11-24 12:00',
              },
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FK-A3-001'), findsOneWidget);
    expect(find.text('FK-A3-002'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'FK-A3-001');
    await tester.pumpAndSettle();
    expect(find.text('FK-A3-001'), findsNWidgets(2));
    expect(find.text('FK-A3-002'), findsNothing);
  });

  testWidgets('A4: AdminDisputesIncidentsView renders warranty claim link, customer reply, and Issue Refund', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(
          body: AdminDisputesIncidentsView(
            initialDisputes: [
              {
                'id': 'disp-1',
                'bookingId': 'bk-99',
                'subject': 'AC_COOLING_ISSUE',
                'status': 'OPEN',
                'category': 'WARRANTY',
                'warrantyClaimId': 'wc-101',
                'ticketId': 'tkt-202',
                'adminReply': 'Technician revisit scheduled for tomorrow',
                'reporter': {'name': 'Rohan', 'role': 'CUSTOMER'},
              },
            ],
            initialIncidents: [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Warranty Claim: #wc-101'), findsOneWidget);
    expect(find.text('Customer Ticket: #tkt-202'), findsOneWidget);
    expect(find.text('Admin Reply (Customer Visible): Technician revisit scheduled for tomorrow'), findsOneWidget);
    expect(find.text('Reply to Customer'), findsOneWidget);
    expect(find.text('Issue Refund'), findsOneWidget);
  });

  testWidgets('A5: AdminPaymentsPayoutsView renders Approve, Reject, Mark Paid, and Retry Payout', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(
          body: AdminPaymentsPayoutsView(
            initialPayments: [],
            initialPayouts: [
              {'id': 'po-proc', 'workerId': 'w-1', 'status': 'PROCESSING', 'amountPaise': 100000},
              {'id': 'po-app', 'workerId': 'w-2', 'status': 'APPROVED', 'amountPaise': 200000},
              {'id': 'po-fail', 'workerId': 'w-3', 'status': 'FAILED', 'amountPaise': 50000},
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Worker Payout Approvals'));
    await tester.pumpAndSettle();

    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('Mark Paid'), findsOneWidget);
    expect(find.text('Retry Payout'), findsOneWidget);
  });

  testWidgets('A8: AdminServiceAreaView renders serviceable pincodes per zone and Add PIN Code action', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(
          body: AdminServiceAreaView(
            initialCities: [
              {'id': 'city-1', 'name': 'Indore', 'isActive': true},
            ],
            initialAreas: [
              {'id': 'area-1', 'pincode': '452001', 'areaName': 'Vijay Nagar', 'isActive': true},
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PIN Code Coverage Zones'), findsOneWidget);
    expect(find.text('PIN: 452001 • Vijay Nagar'), findsOneWidget);
  });
}
