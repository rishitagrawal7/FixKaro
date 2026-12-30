/// Admin money and ops screens, tapped through against the shared fake backend.
library;

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_approval_engine_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_audit_logs_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b17_platform_views.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_collection_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_disputes_incidents_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_kyc_review_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_operations_alerts_panel.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_operations_queue_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  final backend = FakeBackend();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'admin-token', refreshToken: 'r');
    backend.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  void scenario(String name, Future<void> Function(WidgetTester tester) body) {
    testWidgets(name, (tester) => backend.run(() async {
          tester.view.physicalSize = const Size(2600, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await body(tester);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle(const Duration(seconds: 1));
        }));
  }

  Future<void> show(WidgetTester tester, Widget view) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.tap(finder.first);
    await settle(tester);
  }

  Future<FakeBooking> cancelWithCompensation(WidgetTester tester, String rupees, {bool assigned = true, bool paid = false}) async {
    final b = backend.addBooking(status: assigned ? 'ASSIGNED' : 'CONFIRMED', assigned: assigned);
    if (paid) b.paymentStatus = 'Paid';
    await show(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
    await tap(tester, find.byKey(Key('details_${b.id}')));
    await tap(tester, find.widgetWithText(ElevatedButton, 'Cancel'));
    await tester.enterText(find.widgetWithText(TextField, 'Worker Compensation (Rs)'), rupees);
    await tester.enterText(find.widgetWithText(TextField, 'Mandatory Cancellation Reason *'), 'Customer not home');
    await tap(tester, find.text('Confirm Cancel'));
    return b;
  }

  scenario('cancel compensation is credited to the worker in paise', (tester) async {
    await cancelWithCompensation(tester, '150.50');
    expect(backend.workerCreditPaise, 15050);
    expect(find.textContaining("Rs 150.50 added to the worker's balance"), findsOneWidget);
  });

  scenario('compensation over the founder limit is reported as waiting, not credited', (tester) async {
    await cancelWithCompensation(tester, '2000');
    expect(backend.workerCreditPaise, 0);
    expect(find.textContaining('waiting for founder approval'), findsOneWidget);
  });

  scenario('a lost connection after the cancel never claims the compensation', (tester) async {
    backend.down.add('/financial-adjustments');
    await cancelWithCompensation(tester, '100');
    expect(find.textContaining('compensation result is unknown'), findsOneWidget);
    expect(find.textContaining("added to the worker's balance"), findsNothing);
  });

  scenario('nobody assigned: compensation blocks the cancel', (tester) async {
    final b = await cancelWithCompensation(tester, '100', assigned: false);
    expect(find.textContaining('nobody to compensate'), findsOneWidget);
    expect(b.status, 'CONFIRMED');
  });

  scenario('a cancel whose refund was not confirmed says the status is unknown', (tester) async {
    backend.refundFails = true;
    await cancelWithCompensation(tester, '0', paid: true);
    expect(find.textContaining('Refund status unknown, check before retrying'), findsOneWidget);
    expect(find.textContaining('No refund was sent'), findsNothing);
  });

  scenario('an over-limit request shows Founder only and no Approve', (tester) async {
    backend.approvals.add({'id': 'APR-ADJ-9', 'entityType': 'PAYMENT_REFUND', 'actionType': 'PARTIAL_REFUND', 'amountPaise': 900000, 'amountRupees': 0, 'status': 'PENDING_APPROVAL'});
    await show(tester, const AdminApprovalEngineView());
    expect(find.byKey(const Key('approval_founder_only_APR-ADJ-9')), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });

  scenario('a founder refusal from the server takes Approve away', (tester) async {
    backend.approvals.add({'id': 'APR-PRICE-1', 'entityType': 'ADJUST_PRICE', 'actionType': 'ADJUST_PRICE', 'differencePaise': 900000, 'amountRupees': 0, 'status': 'PENDING_APPROVAL'});
    await show(tester, const AdminApprovalEngineView());
    await tap(tester, find.text('Approve'));
    expect(find.textContaining('Only the founder can approve it'), findsOneWidget);
    expect(find.byKey(const Key('approval_founder_only_APR-PRICE-1')), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });

  scenario('an unread approval inbox is an error, not an empty one', (tester) async {
    backend.down.add('/approvals/requests');
    await show(tester, const AdminApprovalEngineView());
    expect(find.text('Failed to load approval workflow requests.'), findsOneWidget);
    expect(find.text('Approval Inbox Empty'), findsNothing);
  });

  scenario('KYC: offline says so, and a refused approval shows why', (tester) async {
    backend.down.add('/kyc/review-queue');
    await show(tester, const AdminKycReviewView());
    expect(find.text('Failed to load KYC review queue.'), findsOneWidget);
    backend.down.clear();
    await tap(tester, find.text('Retry'));
    await tap(tester, find.text('Approve'));
    await tap(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Approve')));
    expect(find.text('KYC not updated: This document was already decided.'), findsOneWidget);
    expect(find.text('Document marked as VERIFIED'), findsNothing);
  });

  scenario('a failed KYC load does not blank the rest of the operations queue', (tester) async {
    backend.down.add('/kyc/review-queue');
    await show(tester, const AdminOperationsQueueView());
    expect(find.textContaining('KYC not loaded'), findsOneWidget);
    expect(find.text('Unassigned Bookings Queue'), findsOneWidget);
  });

  scenario('cash: an amount the server did not send is not zero', (tester) async {
    await show(tester, AdminCashCollectionView(repository: AdminRepository.instance));
    expect(find.text('Collected: — | In Hand: —'), findsOneWidget);
    expect(find.text('₹0.00'), findsNothing);
  });

  scenario('cash and audit: a failed load is an error, not an empty list', (tester) async {
    backend.down.addAll({'/cash-collection/workers', '/audit-logs'});
    await show(tester, AdminCashCollectionView(repository: AdminRepository.instance));
    expect(find.text('Failed to load cash collection records.'), findsOneWidget);
    await show(tester, const AdminAuditLogsView());
    expect(find.text('Failed to load system audit trails.'), findsOneWidget);
  });

  scenario('alerts name the checks that failed and are not Normal', (tester) async {
    backend.failedAlertSources = ['Worker SOS', 'Failed refunds'];
    await show(tester, const SingleChildScrollView(child: AdminOperationsAlertsPanel()));
    expect(find.text('Some checks failed to load: Worker SOS, Failed refunds.'), findsOneWidget);
    expect(find.text('Normal'), findsNothing);
  });

  scenario('Config Lifecycle shows a refusal and stays on screen', (tester) async {
    backend.configWritesRefused = true;
    await show(tester, AdminConfigLifecycleView(repository: AdminRepository.instance));
    expect(find.textContaining('History could not be loaded'), findsOneWidget);
    await tap(tester, find.widgetWithText(ElevatedButton, 'Approve'));
    expect(find.text('Not approved: Only the founder can change this.'), findsOneWidget);
    expect(find.textContaining('checkout_rules (v2)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  scenario('Config Lifecycle: a list the server refuses is an error with Retry', (tester) async {
    backend.down.add('/config-lifecycle');
    await show(tester, AdminConfigLifecycleView(repository: AdminRepository.instance));
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('No config lifecycle entries yet.'), findsNothing);
  });

  scenario('Reply to Customer says nothing was sent', (tester) async {
    final b = backend.addBooking();
    backend.tickets.add({'id': 't1', 'bookingId': b.id, 'status': 'OPEN', 'priority': 'LOW', 'subject': 'Late', 'description': 'Late', 'createdAt': DateTime.now().toIso8601String()});
    await show(tester, const AdminDisputesIncidentsView());
    await tap(tester, find.text('Reply to Customer'));
    expect(find.textContaining('Not sent'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
