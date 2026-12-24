import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_approval_engine_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_refund_policy_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_services_catalog_view.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// API_CONTRACT_AUDIT.md money findings, against fakes with the backend's response shapes.

http.Response reply(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

http.Response ok(Object? data) => reply(200, {'success': true, 'data': data});

http.Response refused(int status, String code, String message) =>
    reply(status, {'success': false, 'error': {'code': code, 'message': message}});

/// Runs [body] against [handler]; anything it returns null for gets an empty list. Requests are collected in [seen].
Future<void> server(
  http.Response? Function(http.Request req) handler,
  Future<void> Function() body, [
  List<http.Request>? seen,
]) =>
    http.runWithClient(
      body,
      () => MockClient((req) async {
        seen?.add(req);
        // These four answer with an object; every other unhandled route with an empty list
        final isObject = ['/overview', '/pnl', '/ledger', '/settings'].any(req.url.path.endsWith);
        return handler(req) ?? ok(isObject ? <String, Object>{} : <Object>[]);
      }),
    );

Future<void> show(WidgetTester tester, Widget view) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
  await tester.pumpAndSettle();
}

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  // No ensureVisible: it also scrolls the Money Hub TabBarView off the tab under test
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

const service = {
  'id': 'srv_1',
  'title': 'Tap Repair',
  'categoryId': 'cat_1',
  'basePricePaise': 29950,
  'durationMinutes': 45,
  'isActive': true,
};

const catalog = AdminServicesCatalogView(
  initialCategories: [
    {'id': 'cat_1', 'name': 'Plumbing', 'slug': 'plumbing'},
  ],
  initialServices: [service],
);

/// The 202 a held price change gets: ApiClient hands the app only `data`.
http.Response heldPrice() => reply(202, {
      'success': true,
      'pendingApproval': true,
      'approvalId': 'APR-1',
      'message': 'Sent for approval',
      'data': {'approvalId': 'APR-1', 'status': 'PENDING_APPROVAL'},
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  group('M-06: a held price change is never shown as done', () {
    testWidgets('single price dialog', (tester) async {
      await server((req) => req.method == 'PATCH' ? heldPrice() : null, () async {
        await show(tester, catalog);
        await tapOn(tester, find.byTooltip('Price & History'));
        final dialog = find.byType(TextField);
        await tester.enterText(dialog.at(dialog.evaluate().length - 2), '900');
        await tester.enterText(dialog.at(dialog.evaluate().length - 1), 'market rate');
        await tapOn(tester, find.text('Save New Price'));
        expect(find.textContaining('sent for approval'), findsOneWidget);
        expect(find.textContaining('Price updated successfully'), findsNothing);
      });
    });

    testWidgets('bulk price', (tester) async {
      await server((req) => req.url.path.endsWith('/services/bulk-price') ? heldPrice() : null, () async {
        await show(tester, catalog);
        await tapOn(tester, find.text('Bulk Price %'));
        await tester.enterText(find.byType(TextField).last, 'festival pricing');
        await tapOn(tester, find.text('Apply Bulk Update'));
        expect(find.textContaining('sent for approval'), findsOneWidget);
        expect(find.textContaining('Updated prices for'), findsNothing);
      });
    });

    testWidgets('edit dialog sends the price only to the approval route, in exact paise', (tester) async {
      final seen = <http.Request>[];
      await server((req) {
        if (req.method != 'PATCH') return null;
        return req.url.path.endsWith('/price') ? heldPrice() : ok({'id': 'srv_1'});
      }, () async {
        await show(tester, catalog);
        await tapOn(tester, find.byTooltip('Edit Service Details'));
        await tapOn(tester, find.widgetWithText(ChoiceChip, 'Pricing'));
        final price = find.byWidgetPredicate((w) => w is TextField && w.controller?.text == '299.50');
        expect(price, findsOneWidget, reason: 'the paise are not rounded away');
        await tester.enterText(price, '1009.95');
        await tapOn(tester, find.text('Save Changes'));
        await tapOn(tester, find.text('Confirm'));
        expect(find.textContaining('sent for approval'), findsOneWidget);
        expect(find.text('Service updated successfully.'), findsNothing);
      }, seen);
      final patches = seen.where((r) => r.method == 'PATCH').toList();
      expect(jsonDecode(patches.first.body), isNot(contains('basePricePaise')));
      expect(jsonDecode(patches.last.body)['newPricePaise'], 100995);
    });
  });

  Future<void> adjust(WidgetTester tester) async {
    await tapOn(tester, find.text('New Adjustment'));
    await tester.enterText(field('Booking ID *'), 'bk-1');
    await tester.enterText(field('Adjustment Amount (₹) *'), '900');
    await tester.enterText(field('Mandatory Audit Reason *'), 'delay');
    await tapOn(tester, find.text('Authorize Adjustment'));
  }

  testWidgets('M-12: an adjustment awaiting approval is not "recorded in ledger"', (tester) async {
    await server((req) {
      if (req.method != 'POST') return null;
      return reply(202, {'success': true, 'pendingApproval': true, 'approvalId': 'APR-ADJ-1', 'message': 'Routed to Tasks & Approvals'});
    }, () async {
      await show(tester, const AdminRefundPolicyView());
      await adjust(tester);
      expect(find.text('Routed to Tasks & Approvals'), findsOneWidget);
      expect(find.textContaining('recorded in ledger'), findsNothing);
    });
  });

  testWidgets('N-05: an unconfirmed refund is not shown as rejected', (tester) async {
    await server((req) {
      if (req.method != 'POST') return null;
      return refused(409, 'REFUND_PENDING_RECONCILE', 'The refund is being confirmed. Do not pay it by hand.');
    }, () async {
      await show(tester, const AdminRefundPolicyView());
      await adjust(tester);
      expect(find.text('The refund is being confirmed. Do not pay it by hand.'), findsOneWidget);
      expect(find.textContaining('Adjustment rejected'), findsNothing);
    });
  });

  testWidgets('a routed adjustment row carries only paise and is not shown as 0', (tester) async {
    await server((req) => ok([{'id': 'bk-1', 'type': 'PARTIAL_REFUND', 'amountPaise': 90050, 'reason': 'delay'}]), () async {
      await show(tester, const AdminRefundPolicyView());
      expect(find.text('₹900.50'), findsOneWidget);
    });
  });

  test('N-06: a 409 REFUND_PENDING_RECONCILE cancel is a cancelled booking', () async {
    await server((req) => refused(409, 'REFUND_PENDING_RECONCILE', 'Your booking is cancelled.'), () async {
      final result = await BookingRepository.instance.cancelBookingOnBackend('bk-1', reason: 'test');
      expect(result?['refundPending'], true);
      expect(result?['status'], 'CANCELLED');
    });
  });

  testWidgets('M-14: price adjust sends adjustedTotalPaise and shows PENDING', (tester) async {
    final seen = <http.Request>[];
    const booking = {'id': 'bk_1', 'bookingReference': 'FK-1', 'status': 'CONFIRMED', 'totalPaise': 100000};
    await server((req) {
      if (req.url.path.endsWith('/price-adjust')) return ok({'id': 'adj_1', 'status': 'PENDING', 'adjustedTotalPaise': 85050});
      if (req.url.path.endsWith('/bookings-center/bk_1')) {
        return ok({...booking, 'payments': <Object>[], 'moneyBreakdown': {'totalPaise': 100000, 'totalRupees': 1000}});
      }
      if (req.url.path.endsWith('/bookings-center')) return ok([booking]);
      return null;
    }, () async {
      await show(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
      await tapOn(tester, find.byKey(const Key('details_bk_1')));
      await tapOn(tester, find.text('Money'));
      await tapOn(tester, find.text('Price Adjust / Credit'));
      await tester.enterText(find.byKey(const Key('price_adjust_amount')), '850.50');
      await tester.enterText(find.byKey(const Key('price_adjust_reason')), 'part not used');
      await tapOn(tester, find.text('Submit'));
      expect(find.textContaining('pending approval'), findsOneWidget);
    }, seen);
    final body = jsonDecode(seen.firstWhere((r) => r.method == 'POST').body);
    expect(body, {'adjustedTotalPaise': 85050, 'reason': 'part not used'});
  });

  // Review F1: the price-adjust route records no refund owed, so a paid bill must not be lowered
  for (final c in <({String name, Object? payments, String amount, int posts})>[
    (name: 'UPI-paid, lowered', payments: [{'status': 'CAPTURED', 'gatewayOrderId': 'youpi_1'}], amount: '850', posts: 0),
    (name: 'UPI sent but unconfirmed, lowered', payments: [{'status': 'PENDING', 'gatewayOrderId': 'youpi_1'}], amount: '850', posts: 0),
    (name: 'card-paid, lowered', payments: [{'status': 'CAPTURED', 'gatewayOrderId': 'order_1'}], amount: '850', posts: 0),
    (name: 'open card order, lowered', payments: [{'status': 'CREATED', 'gateway': 'RAZORPAY', 'gatewayOrderId': 'order_2'}], amount: '850', posts: 0),
    (name: 'failed online attempt, lowered', payments: [{'status': 'FAILED', 'gateway': 'RAZORPAY', 'gatewayOrderId': 'order_3'}], amount: '850', posts: 0),
    (name: 'payments unknown, lowered', payments: null, amount: '850', posts: 0),
    (name: 'UPI-paid, raised', payments: [{'status': 'CAPTURED', 'gatewayOrderId': 'youpi_1'}], amount: '1200', posts: 1),
    (name: 'unpaid cash, lowered', payments: [{'status': 'PENDING', 'gateway': 'PAY_ON_DELIVERY', 'gatewayOrderId': 'cash_1'}], amount: '850', posts: 1),
  ]) {
    testWidgets('F1: price adjust, ${c.name}', (tester) async {
      final seen = <http.Request>[];
      const booking = {'id': 'bk_1', 'bookingReference': 'FK-1', 'status': 'CONFIRMED', 'totalPaise': 100000};
      await server((req) {
        if (req.url.path.endsWith('/price-adjust')) return ok({'id': 'adj_1', 'status': 'APPROVED'});
        if (req.url.path.endsWith('/bookings-center/bk_1')) return ok({...booking, 'payments': ?c.payments});
        if (req.url.path.endsWith('/bookings-center')) return ok([booking]);
        return null;
      }, () async {
        await show(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
        await tapOn(tester, find.byKey(const Key('details_bk_1')));
        await tapOn(tester, find.text('Money'));
        await tapOn(tester, find.text('Price Adjust / Credit'));
        await tester.enterText(find.byKey(const Key('price_adjust_amount')), c.amount);
        await tester.enterText(find.byKey(const Key('price_adjust_reason')), 'part not used');
        await tapOn(tester, find.text('Submit'));
        expect(find.textContaining('Not saved'), c.posts == 0 ? findsOneWidget : findsNothing);
      }, seen);
      expect(seen.where((r) => r.method == 'POST').length, c.posts);
    });
  }

  testWidgets('a price override held for approval is not "Price adjusted"', (tester) async {
    await server((req) {
      if (req.url.path.endsWith('/override')) {
        return reply(202, {'success': true, 'pendingApproval': true, 'approvalId': 'APR-PRICE-1', 'message': 'Routed to Tasks & Approvals'});
      }
      if (req.url.path.endsWith('/bookings/bk_1')) return ok({'id': 'bk_1', 'status': 'CONFIRMED', 'totalPaise': 100000});
      return null;
    }, () async {
      await show(tester, const AdminBookingsView(initialBookings: [
        {'id': 'bk_1', 'bookingReference': 'FK-1', 'status': 'CONFIRMED', 'totalPaise': 100000},
      ]));
      await tapOn(tester, find.textContaining('FK-1').first);
      await tapOn(tester, find.text('Adjust Price'));
      // A raise: this screen no longer sends a lower price
      await tester.enterText(field('New Total Amount (₹) *'), '1100');
      await tester.enterText(field('Mandatory Audit Reason *'), 'goodwill');
      await tapOn(tester, find.text('Save Adjustment'));
      expect(find.text('Routed to Tasks & Approvals'), findsOneWidget);
      expect(find.textContaining('Price adjusted to'), findsNothing);
    });
  });

  for (final total in <int?>[100000, null]) {
    testWidgets('the old bookings screen never sends a lower price (total $total)', (tester) async {
      final seen = <http.Request>[];
      await server((req) {
        if (req.url.path.endsWith('/bookings/bk_1')) return ok({'id': 'bk_1', 'status': 'CONFIRMED', 'totalPaise': total});
        return null;
      }, () async {
        await show(tester, const AdminBookingsView(initialBookings: [
          {'id': 'bk_1', 'bookingReference': 'FK-1', 'status': 'CONFIRMED', 'totalPaise': 100000},
        ]));
        await tapOn(tester, find.textContaining('FK-1').first);
        await tapOn(tester, find.text('Adjust Price'));
        await tester.enterText(field('New Total Amount (₹) *'), '100');
        await tester.enterText(field('Mandatory Audit Reason *'), 'goodwill');
        await tapOn(tester, find.text('Save Adjustment'));
        expect(find.textContaining('Use Bookings Center'), findsOneWidget);
      }, seen);
      expect(seen.where((r) => r.method == 'POST'), isEmpty);
    });
  }

  Future<void> hub(WidgetTester tester, int tab) =>
      show(tester, AdminMoneyHubView(initialTab: tab, repository: AdminMoneyHubRepository()));

  testWidgets('M-16b: a bonus goes to a worker picked from the server', (tester) async {
    final seen = <http.Request>[];
    await server((req) {
      if (req.url.path.endsWith('/admin/workers')) return ok([{'id': 'wp-111-aaa', 'fullName': 'Asha Verma'}]);
      if (req.method == 'POST') return ok({'id': 'adj_1'});
      return null;
    }, () async {
      await hub(tester, 5);
      await tapOn(tester, find.text('Add Adjustment'));
      await tapOn(tester, find.byKey(const Key('adjustment_worker')));
      await tapOn(tester, find.textContaining('Asha Verma').last);
      await tester.enterText(field('Amount (Rs)'), '250');
      await tester.enterText(field('Reason & Justification'), 'great rating');
      await tapOn(tester, find.text('Create & Post to Ledger'));
    }, seen);
    final body = jsonDecode(seen.firstWhere((r) => r.method == 'POST').body);
    expect(body['workerId'], 'wp-111-aaa');
    expect(body['workerName'], 'Asha Verma');
    expect(body['amountPaise'], 25000);
  });

  testWidgets('M-17: a credit note sends an amount and a reason', (tester) async {
    final seen = <http.Request>[];
    await server((req) {
      if (req.url.path.endsWith('/money-hub/invoices')) {
        return ok([{'id': 'inv_1', 'invoiceNumber': 'INV-9', 'totalAmountPaise': 118000, 'taxableAmountPaise': 100000}]);
      }
      if (req.url.path.endsWith('/credit-note')) return ok({'creditNoteNumber': 'CN-1', 'amountPaise': 20050});
      return null;
    }, () async {
      await hub(tester, 10);
      await tapOn(tester, find.byTooltip('Issue Credit Note'));
      await tester.enterText(find.byKey(const Key('credit_note_amount')), '200.50');
      await tester.enterText(find.byKey(const Key('credit_note_reason')), 'overcharged');
      await tapOn(tester, find.text('Issue Credit Note'));
      expect(find.textContaining('CN-1 for Rs 200.50'), findsOneWidget);
    }, seen);
    expect(jsonDecode(seen.firstWhere((r) => r.method == 'POST').body), {'amountPaise': 20050, 'reason': 'overcharged'});
  });

  testWidgets('M-18b: reconciliation shows the server rows, never invented or sample figures', (tester) async {
    Map<String, Object?> row(String id, String status, int paise) => {
          'id': id,
          'gatewayOrderId': 'order_$id',
          'expectedAmountPaise': paise,
          'capturedAmountPaise': paise,
          'refundedAmountPaise': 0,
          'netAmountPaise': paise,
          'status': status,
          'discrepancyReason': null,
        };
    await server((req) {
      if (!req.url.path.endsWith('/money-hub/reconciliation')) return null;
      return reply(200, {
        'success': true,
        'data': [row('r1', 'MATCHED', 12345), row('r2', 'MATCHED', 500), row('rec_sample_1', 'DISCREPANCY', 149900)],
        'summary': {'totalChecked': 3, 'matchedCount': 2, 'discrepancyCount': 1},
      });
    }, () async {
      await hub(tester, 8);
      expect(find.text('order_r1'), findsOneWidget);
      expect(find.textContaining('Rs 123.45'), findsOneWidget);
      expect(find.text('order_rec_sample_1'), findsNothing);
      expect(find.text('245'), findsNothing);
      expect(find.textContaining('SETTL_'), findsNothing);
      expect(find.text('2'), findsNWidgets(2), reason: 'matched and total checked');
    });
  });

  testWidgets('N-04: a pending refund can be re-checked and the server message is shown', (tester) async {
    final seen = <http.Request>[];
    await server((req) {
      if (req.url.path.endsWith('/money-hub/refunds')) {
        return ok([{'id': 'ref-1', 'bookingId': 'bk-1', 'amountPaise': 49900, 'status': 'PENDING'}]);
      }
      if (req.url.path.endsWith('/refunds/ref-1/reconcile')) {
        return refused(409, 'REFUND_PENDING_RECONCILE', 'Still being confirmed by the bank.');
      }
      return null;
    }, () async {
      await hub(tester, 2);
      await tapOn(tester, find.byKey(const Key('recheck_refund_ref-1')));
      expect(find.text('Still being confirmed by the bank.'), findsOneWidget);
    }, seen);
    expect(seen.where((r) => r.method == 'POST').single.url.path, '/api/v1/admin/money-hub/refunds/ref-1/reconcile');
  });

  testWidgets('reports show no made-up tax, take rate or booking count', (tester) async {
    await server((req) {
      return req.url.path.endsWith('/money-hub/pnl') ? ok({'netPlatformMarginPaise': 5000, 'marginPercent': 4.5}) : null;
    }, () async {
      await hub(tester, 9);
      expect(find.text('Margin on net revenue: 4.5%'), findsOneWidget);
      expect(find.textContaining('16.83'), findsNothing);
      expect(find.textContaining('24,067.80'), findsNothing);
      expect(find.text('85'), findsNothing);
    });
  });

  testWidgets('coupons show the server value in rupees or percent, with no invented cost', (tester) async {
    await server((req) {
      if (!req.url.path.endsWith('/admin/coupons')) return null;
      return ok([
        {'code': 'FLAT150', 'type': 'FLAT', 'valuePaise': 15000, 'redemptionCount': 3, 'status': 'ACTIVE'},
        {'code': 'PCT10', 'type': 'PERCENTAGE', 'valuePaise': 10, 'redemptionCount': 0, 'status': 'PAUSED'},
      ]);
    }, () async {
      await hub(tester, 7);
      expect(find.text('FLAT150 — Rs 150.00 OFF'), findsOneWidget);
      expect(find.text('PCT10 — 10% OFF'), findsOneWidget);
      expect(find.text('Usage: 3 redemptions'), findsOneWidget);
      expect(find.textContaining('Total Cost'), findsNothing);
    });
  });

  testWidgets('N-08: a founder-limit refusal shows the server message', (tester) async {
    const message = 'This amount is over the founder approval limit. Only the founder can approve it.';
    await server((req) {
      if (req.method == 'POST') return refused(403, 'FOUNDER_APPROVAL_REQUIRED', message);
      if (req.url.path.endsWith('/approvals/requests')) {
        return ok([{'id': 'apr-1', 'status': 'PENDING_APPROVAL', 'actionType': 'REFUND', 'amountRupees': 9000, 'amountPaise': 900000}]);
      }
      return null;
    }, () async {
      await show(tester, const AdminApprovalEngineView());
      await tapOn(tester, find.widgetWithText(ElevatedButton, 'Approve'));
      expect(find.text(message), findsOneWidget);
      expect(find.textContaining('Self-approval'), findsNothing);
    });
  });
}
