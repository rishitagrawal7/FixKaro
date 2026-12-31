/// Admin money screens: unconfirmed refunds, lost replies, request keys and failed loads.
library;

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_operations_queue_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_payments_payouts_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_refund_policy_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

const unknownText = 'Refund status unknown, check before retrying';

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

  int posts(String path) => backend.sent.where((r) => r.path.endsWith(path)).length;
  List<Object?> keys(String path) => [for (final r in backend.sent.where((r) => r.path.endsWith(path))) r.body['idempotencyKey']];

  Future<FakeBooking> openCancel(WidgetTester tester, {String compensation = '0'}) async {
    final b = backend.addBooking(status: 'ASSIGNED', assigned: true)..paymentStatus = 'Paid';
    await show(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
    await tap(tester, find.byKey(Key('details_${b.id}')));
    await tap(tester, find.widgetWithText(ElevatedButton, 'Cancel'));
    await tester.enterText(find.widgetWithText(TextField, 'Worker Compensation (Rs)'), compensation);
    await tester.enterText(find.widgetWithText(TextField, 'Mandatory Cancellation Reason *'), 'Customer not home');
    return b;
  }

  group('cancel', () {
    scenario('a short refund is unknown, never "no refund was sent"', (tester) async {
      backend.refundPaise = 100;
      await openCancel(tester);
      await tap(tester, find.text('Confirm Cancel'));
      expect(find.textContaining(unknownText), findsOneWidget);
      expect(find.textContaining('No refund was sent'), findsNothing);
    });

    scenario('a full refund is not reported as unknown', (tester) async {
      await openCancel(tester);
      await tap(tester, find.text('Confirm Cancel'));
      expect(find.text('Booking cancelled'), findsOneWidget);
      expect(find.textContaining(unknownText), findsNothing);
    });

    scenario('a cancel that times out says the refund status is unknown', (tester) async {
      backend.lostReply.add('/cancel');
      await openCancel(tester);
      await tap(tester, find.text('Confirm Cancel'));
      expect(find.textContaining(unknownText), findsOneWidget);
    });

    scenario('retry after a lost reply still credits the compensation once, under one key', (tester) async {
      backend.lostReply.add('/cancel');
      final b = await openCancel(tester, compensation: '150');
      await tap(tester, find.text('Confirm Cancel'));
      expect(backend.workerCreditPaise, 0);
      backend.lostReply.clear();
      await tap(tester, find.text('Confirm Cancel')); // the server now says: already cancelled
      expect(backend.workerCreditPaise, 15000);
      expect(keys('/financial-adjustments'), ['comp:${b.id}']);
      expect(find.textContaining(unknownText), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget); // only the booking details are left
    });

    Future<void> loseThenRetry(WidgetTester tester, void Function(FakeBooking b) between) async {
      backend.lostReply.add('/cancel');
      final b = await openCancel(tester, compensation: '150');
      await tap(tester, find.text('Confirm Cancel'));
      backend.lostReply.clear();
      between(b);
      await tap(tester, find.text('Confirm Cancel'));
    }

    scenario('retry does not credit when the log already has this booking\'s compensation', (tester) async {
      await loseThenRetry(tester, (b) => backend.adjustments.add({'id': 'adj-9', 'bookingId': b.id, 'type': 'WORKER_EARNING_ADJUSTMENT', 'amountPaise': 15000}));
      expect(posts('/financial-adjustments'), 0);
      expect(find.textContaining("check the worker's balance"), findsOneWidget);
    });

    scenario('retry does not credit while a compensation waits for the founder', (tester) async {
      await loseThenRetry(tester, (b) => backend.adjustments.add({'id': 'APR-ADJ-1', 'entityId': b.id, 'type': 'WORKER_EARNING_ADJUSTMENT', 'amountPaise': 15000}));
      expect(posts('/financial-adjustments'), 0);
    });

    scenario('retry does not credit when the adjustment log cannot be read', (tester) async {
      await loseThenRetry(tester, (_) => backend.adjustmentsUnreadable = true);
      expect(posts('/financial-adjustments'), 0);
      expect(find.textContaining("check the worker's balance"), findsOneWidget);
    });

    scenario('another booking\'s or a refund entry does not stop the retry credit', (tester) async {
      await loseThenRetry(tester, (b) => backend.adjustments.addAll([
            {'id': 'adj-1', 'bookingId': 'another', 'type': 'WORKER_EARNING_ADJUSTMENT'},
            {'id': 'adj-2', 'bookingId': b.id, 'type': 'PARTIAL_REFUND'},
          ]));
      expect(posts('/financial-adjustments'), 1);
      expect(backend.workerCreditPaise, 15000);
    });

    scenario('a booking somebody else cancelled is not credited', (tester) async {
      final b = await openCancel(tester, compensation: '150');
      b.status = 'CANCELLED';
      await tap(tester, find.text('Confirm Cancel'));
      expect(posts('/financial-adjustments'), 0);
      expect(find.textContaining('Cannot cancel a CANCELLED booking'), findsOneWidget);
    });
  });

  group('refund request', () {
    Future<void> fill(WidgetTester tester, String amount) async {
      await tester.enterText(find.widgetWithText(TextField, 'Booking Reference / ID'), 'FK-2026-000001');
      await tester.enterText(find.widgetWithText(TextField, 'Amount (Rs)'), amount);
      await tester.enterText(find.widgetWithText(TextField, 'Reason'), 'Service not done');
    }

    Future<void> open(WidgetTester tester) async {
      await show(tester, AdminMoneyHubView(initialTab: 2, repository: AdminMoneyHubRepository()));
      await tap(tester, find.text('Request Refund'));
      await fill(tester, '100');
    }

    scenario('a double tap sends one request with a key in the body', (tester) async {
      await open(tester);
      await tester.tap(find.text('Submit Request'));
      await tester.tap(find.text('Submit Request'), warnIfMissed: false);
      await settle(tester);
      expect(posts('/refunds/request'), 1);
      expect(keys('/refunds/request').single, isNotNull);
    });

    scenario('a retry sends the same key; a new amount gets a new one', (tester) async {
      backend.lostReply.add('/refunds/request');
      await open(tester);
      await tap(tester, find.text('Submit Request'));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('It may still have gone through'), findsOneWidget);
      expect(find.textContaining('Refund request status unknown, check the list before retrying'), findsOneWidget);
      expect(find.textContaining('Refund not requested'), findsNothing);
      await tap(tester, find.text('Submit Request'));
      await fill(tester, '90');
      backend.lostReply.clear();
      await tap(tester, find.text('Submit Request'));
      final sent = keys('/refunds/request');
      expect(sent, hasLength(3));
      expect(sent[0], isNotNull);
      expect(sent[1], sent[0]);
      expect(sent[2], isNot(sent[0]));
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('a failed load is an error with Retry, not an empty list', () {
    scenario('a later refunds reload that works clears the error', (tester) async {
      backend.down.add('/money-hub/refunds');
      await show(tester, AdminMoneyHubView(initialTab: 2, repository: AdminMoneyHubRepository()));
      expect(find.textContaining('Could not load'), findsOneWidget);
      backend.down.clear();
      await tap(tester, find.widgetWithText(FilterChip, 'All'));
      expect(find.textContaining('Could not load'), findsNothing);
    });

    for (final (path, tab, empty) in [
      ('/money-hub/payments', 1, 'No payments found'),
      ('/money-hub/payout-batches', 3, null),
      ('/money-hub/refunds', 2, null),
      ('/money-hub/adjustments', 5, null),
      ('/money-hub/reconciliation', 8, null),
    ]) {
      scenario('money hub $path', (tester) async {
        backend.down.add(path);
        await show(tester, AdminMoneyHubView(initialTab: tab, repository: AdminMoneyHubRepository()));
        expect(find.textContaining('Could not load'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        if (empty != null) expect(find.text(empty), findsNothing);
        final before = backend.calls.where((c) => c.endsWith(path)).length;
        await tap(tester, find.text('Retry'));
        expect(backend.calls.where((c) => c.endsWith(path)).length, greaterThan(before));
      });
    }

    for (final path in ['/admin/payments', '/admin/payouts', '/reconciliation/daily']) {
      scenario('payments and payouts $path', (tester) async {
        backend.down.add(path);
        await show(tester, const AdminPaymentsPayoutsView());
        expect(find.text('Failed to load financial records.'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
      });
    }

    scenario('financial adjustments', (tester) async {
      backend.down.add('/financial-adjustments');
      await show(tester, const AdminRefundPolicyView());
      expect(find.textContaining('Failed to load adjustments'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('No Adjustments Recorded'), findsNothing);
    });

    scenario('operations queue payouts, without blanking the rest', (tester) async {
      backend.down.add('/admin/payouts');
      await show(tester, const AdminOperationsQueueView());
      expect(find.textContaining('Payouts not loaded'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Unassigned Bookings Queue'), findsOneWidget);
    });

    test('the repository does not turn a failure into an empty list', () async {
      await backend.run(() async {
        backend.down.addAll({'/admin/payments', '/admin/payouts', '/reconciliation/daily', '/financial-adjustments'});
        final repo = AdminRepository.instance;
        await expectLater(repo.fetchPayments(), throwsA(anything));
        await expectLater(repo.fetchPayouts(), throwsA(anything));
        await expectLater(repo.fetchDailyReconciliation(), throwsA(anything));
        await expectLater(repo.fetchFinancialAdjustments(), throwsA(anything));
      });
    });
  });
}
