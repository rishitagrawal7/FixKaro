import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_financial_settlement_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_operations_queue_view.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/youpi_payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_booking_details_modal.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_catalog.dart';

/// API_CONTRACT_AUDIT.md money lists and money views, against fakes with the backend's response shapes.

http.Response reply(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

http.Response ok(Object? data) => reply(200, {'success': true, 'data': data});

http.Response refused(int status, String code) =>
    reply(status, {'success': false, 'error': {'code': code, 'message': 'refused by test server'}});

/// Runs [body] against [handler]; anything it returns null for gets an empty list (an empty object on the
/// Money Hub routes that answer with one).
Future<void> server(http.Response? Function(http.Request req) handler, Future<void> Function() body) =>
    http.runWithClient(
      body,
      () => MockClient((req) async {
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
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  Future<void> hub(WidgetTester tester, int tab) =>
      show(tester, AdminMoneyHubView(initialTab: tab, repository: AdminMoneyHubRepository()));

  test('M-13: withdrawal, bank-change and payment-rule lists arrive as a bare list', () async {
    await server((req) => ok([{'id': 'w-1', 'worker_id': 'wp-1', 'amount': 500, 'status': 'PENDING'}]), () async {
      expect(await AdminRepository.instance.fetchB17Withdrawals(), hasLength(1));
      expect(await AdminRepository.instance.fetchB17BankChangeRequests(), hasLength(1));
      expect(await AdminRepository.instance.fetchB17PaymentRules(), hasLength(1));
    });
  });

  test('M-07: the YouPI desk reads the overview, which arrives without an envelope', () async {
    await server((req) => ok({'usedTodayPaise': 12345, 'pending': <Object>[], 'observerSilent': true}), () async {
      final overview = await AdminMoneyHubRepository().fetchYoupiOverview();
      expect(overview['usedTodayPaise'], 12345);
      expect(overview['observerSilent'], true);
    });
  });

  test('M-08: UPI is offered when the server says it is available', () async {
    await server((req) => ok({'available': true, 'merchantVpa': 'fixkaro@okbank', 'perBookingCapPaise': 200000, 'sessionMinutes': 15}), () async {
      final status = await YoupiPaymentRepository.instance.status();
      expect(status.available, true);
      expect(status.perBookingCapPaise, 200000);
    });
  });

  testWidgets('M-22: the ledger screen shows the Money Hub ledger and no settlement cycles', (tester) async {
    await server((req) {
      if (!req.url.path.endsWith('/admin/money-hub/ledger')) return null;
      return ok({
        'entries': [
          {'id': 'l-1', 'entryType': 'WORKER_EARNING', 'entityType': 'WORKER', 'entityId': 'wp-1', 'amountPaise': 41250, 'direction': 'CREDIT', 'narrative': 'Job FK-1', 'createdAt': '2026-12-20T10:00:00.000Z'},
        ],
        'totalDebitsPaise': 0,
        'totalCreditsPaise': 41250,
        'isBalanced': false,
      });
    }, () async {
      await show(tester, const AdminFinancialSettlementView());
      expect(find.text('CREDIT - ₹412.50 (WORKER_EARNING)'), findsOneWidget);
      expect(find.textContaining('Settlement Cycles'), findsNothing);
    });
  });

  testWidgets('M-23: a new (REQUESTED) withdrawal is in the operations queue, to the paisa', (tester) async {
    await server((req) {
      if (!req.url.path.endsWith('/admin/payouts')) return null;
      return ok([
        {'id': 'p-1', 'workerId': 'wp-1', 'amountPaise': 50050, 'status': 'REQUESTED'},
        {'id': 'p-2', 'workerId': 'wp-2', 'amountPaise': 90000, 'status': 'PAID'},
      ]);
    }, () async {
      await show(tester, const AdminOperationsQueueView());
      expect(find.text('Payout Request: ₹500.50'), findsOneWidget);
      expect(find.textContaining('₹900'), findsNothing);
    });
  });

  testWidgets('M-26: payments and adjustments show the fields the server sends', (tester) async {
    await server((req) {
      if (req.url.path.endsWith('/money-hub/payments')) {
        return ok([{'id': 'pay-1', 'bookingId': 'bk-1', 'gatewayOrderId': 'order_9', 'gatewayPaymentId': 'pay_XY', 'amountPaise': 49950, 'feePaise': 0, 'status': 'CAPTURED'}]);
      }
      if (req.url.path.endsWith('/money-hub/adjustments')) {
        return ok([{'id': 'adj-1', 'workerName': 'Asha', 'type': 'BONUS', 'amountPaise': 100, 'reasonCode': 'X', 'reason': 'good', 'status': 'APPROVED', 'approvedByName': 'Meena'}]);
      }
      return null;
    }, () async {
      await hub(tester, 1);
      expect(find.textContaining('Gateway ID: pay_XY'), findsOneWidget);
      expect(find.textContaining('ONLINE'), findsNothing);
      await tapOn(tester, find.text('Penalties & Bonuses'));
      expect(find.textContaining('Approved by: Meena'), findsOneWidget);
    });
  });

  testWidgets('M-27: a PAID payout is not shown as pending, and keeps its paise', (tester) async {
    await server((req) {
      if (req.url.path.endsWith('/payouts')) {
        return ok([{'id': 'p-1', 'amountPaise': 123450, 'status': 'PAID'}]);
      }
      return ok(<String, Object>{});
    }, () async {
      // Signed in before the screen loads; built here so that it talks to this server
      await tester.runAsync(() => FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test'));
      WorkerRepository.instance.isLoggedInNotifier.value = true;
      await show(tester, const WorkerEarningsView());
      expect(find.text(tr('worker.earnings_payout.status_paid')), findsOneWidget);
      expect(find.text('₹1234.50'), findsOneWidget);
      expect(find.byIcon(Icons.pending_outlined), findsNothing);
    });
  });

  testWidgets('M-28: a blocked account is not told its session expired', (tester) async {
    AuthRepository.instance.currentUserNotifier.value = const AuthUser(id: 'usr-1', phone: '+91 90000 00001', role: 'CUSTOMER');
    ProfileRepository.instance.login(
      profile: UserProfile(id: 'usr-1', name: 'Test', email: 't@example.com', phone: '+91 90000 00001', memberSince: DateTime(2025, 1, 1)),
    );
    await server((req) => refused(403, 'CUSTOMER_BLOCKED'), () async {
      await show(
        tester,
        BookingSummaryScreen(
          service: testServices.first,
          address: BookingRepository.instance.getAddresses().first,
          date: DateTime.now().add(const Duration(days: 2)),
          timeSlot: '09:00 AM - 11:00 AM',
        ),
      );
      await tester.ensureVisible(find.text('Confirm Booking'));
      await tapOn(tester, find.text('Confirm Booking'));
      expect(find.descendant(of: find.byType(SnackBar), matching: find.text(tr('err_account_blocked'))), findsOneWidget);
      expect(find.text(tr('booking_summary.session_expired')), findsNothing);
    });
  });

  test('M-30: a retried payout keeps its key until it is accepted; another amount gets its own', () async {
    final keys = <String>[];
    var failing = true;
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
    final repo = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((req) async {
      if (!req.url.path.endsWith('/payouts/request')) return ok(<String, Object>{});
      keys.add(jsonDecode(req.body)['idempotencyKey'] as String);
      return failing ? refused(500, 'INTERNAL_ERROR') : ok({'id': 'p-1', 'status': 'REQUESTED'});
    })));
    repo.isLoggedInNotifier.value = true;

    expect(await repo.requestPayout(amountInRupees: 700), false);
    await repo.requestPayout(amountInRupees: 800);
    failing = false;
    expect(await repo.requestPayout(amountInRupees: 700), true);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await repo.requestPayout(amountInRupees: 700);

    expect(keys[2], keys[0], reason: 'the retry of an unconfirmed request');
    expect(keys[1], isNot(keys[0]), reason: 'a changed amount');
    expect(keys[3], isNot(keys[0]), reason: 'a new request after success');
  });

  test('M-31: Money Hub lists are read past the first page', () async {
    List<Object> rows(int from, int count) => [for (var i = from; i < from + count; i++) {'id': 'r-$i', 'code': 'C$i', 'amountPaise': 100}];
    await server((req) {
      final page = int.parse(req.url.queryParameters['page'] ?? '1');
      final limit = int.parse(req.url.queryParameters['limit'] ?? '20');
      // 130 rows on the server, paged as it pages them
      final from = (page - 1) * limit;
      final count = (130 - from).clamp(0, limit);
      if (req.url.path.endsWith('/money-hub/ledger')) {
        return ok({'entries': rows(from, (250 - from).clamp(0, limit)), 'totalDebitsPaise': 1, 'totalCreditsPaise': 1, 'isBalanced': true});
      }
      return ok(rows(from, count));
    }, () async {
      final repo = AdminMoneyHubRepository();
      expect(await repo.fetchRefunds(status: 'FAILED'), hasLength(130));
      expect(await repo.fetchPayments(), hasLength(130));
      expect(await repo.fetchAdjustments(), hasLength(130));
      expect(await repo.fetchInvoices(), hasLength(130));
      expect(await AdminRepository.instance.fetchAdminCoupons(), hasLength(130));
      expect((await repo.fetchLedger())['entries'], hasLength(250));
      expect(await AdminRepository.instance.fetchFinancialLedgerEntries(), hasLength(250));
    });
  });

  testWidgets('a refund already with the gateway is not listed as awaiting approval', (tester) async {
    await server((req) {
      if (!req.url.path.endsWith('/money-hub/refunds')) return null;
      // The server filters on the stored status; after an action the screen reloads every refund
      final rows = [
        {'id': 'ref-1', 'bookingId': 'bk-gateway', 'amountPaise': 100, 'status': 'PENDING'},
        {'id': 'ref-2', 'bookingId': 'bk-waiting', 'amountPaise': 200, 'status': 'PENDING_APPROVAL'},
      ];
      return ok(rows);
    }, () async {
      await hub(tester, 2);
      await tapOn(tester, find.widgetWithText(FilterChip, 'Pending Approval'));
      expect(find.textContaining('bk-waiting'), findsOneWidget);
      expect(find.textContaining('bk-gateway'), findsNothing);
    });
  });

  testWidgets('an interstate invoice shows its IGST', (tester) async {
    await server((req) {
      if (!req.url.path.endsWith('/money-hub/invoices')) return null;
      return ok([{'id': 'inv-1', 'invoiceNumber': 'INV-1', 'totalAmountPaise': 118000, 'taxableAmountPaise': 100000, 'cgstAmountPaise': 0, 'sgstAmountPaise': 0, 'igstAmountPaise': 18000}]);
    }, () async {
      await hub(tester, 10);
      expect(find.textContaining('IGST: Rs 180.00'), findsOneWidget);
    });
  });

  Future<void> moneyTab(WidgetTester tester, List<Object> payments, Future<void> Function() check) async {
    const booking = {'id': 'bk_1', 'bookingReference': 'FK-1', 'status': 'CONFIRMED', 'totalPaise': 100050};
    await server((req) {
      if (req.url.path.endsWith('/bookings-center/bk_1')) {
        return ok({...booking, 'payments': payments, 'moneyBreakdown': {'totalPaise': 100050, 'totalRupees': 1000.5}});
      }
      if (req.url.path.endsWith('/bookings-center')) return ok([booking]);
      return null;
    }, () async {
      await show(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
      await tapOn(tester, find.byKey(const Key('details_bk_1')));
      await tapOn(tester, find.text('Money'));
      await check();
    });
  }

  testWidgets('an unpaid booking is not "Total Paid", and a cancel refunds nothing', (tester) async {
    await moneyTab(tester, [{'id': 'pay-1', 'status': 'CREATED', 'amountPaise': 100050}], () async {
      expect(find.text('Booking Total: Rs 1000.5'), findsOneWidget);
      expect(find.text('No online payment received'), findsOneWidget);
      expect(find.textContaining('Total Paid'), findsNothing);
      await tapOn(tester, find.text('Refund / Cancel'));
      expect(find.text('Fee Preview: Total Rs 1000.50 | Fee Rs 0 | Refund Rs 0'), findsOneWidget);
    });
  });

  testWidgets('a captured payment is shown as paid, from the server amount', (tester) async {
    // BigInt columns reach the app as strings or numbers
    await moneyTab(tester, [{'id': 'pay-1', 'status': 'CAPTURED', 'amountPaise': '100050'}], () async {
      expect(find.text('Total Paid: Rs 1000.50'), findsOneWidget);
    });
  });

  test('a 502 "cancelled, refund failed" is a cancelled booking', () async {
    await server((req) => refused(502, 'REFUND_FAILED_BOOKING_CANCELLED'), () async {
      final result = await BookingRepository.instance.cancelBookingOnBackend('bk-1', reason: 'test');
      expect(result?['status'], 'CANCELLED');
      expect(result?['refundFailed'], true);
    });
  });

  testWidgets('web: a failed refund shows the booking cancelled and says the refund failed', (tester) async {
    final list = (jsonDecode(File('test/fixtures/customer/bookings.json').readAsStringSync()) as Map)['data'] as List;
    final booking = BookingModel.fromJson({...Map<String, dynamic>.from(list.first as Map), 'status': 'CONFIRMED'})
        .copyWith(paymentStatus: 'Paid Online');
    BookingRepository.instance.bookingsNotifier.value = [booking];
    await server((req) => req.url.path.endsWith('/cancel') ? refused(502, 'REFUND_FAILED_BOOKING_CANCELLED') : null, () async {
      await show(tester, SizedBox(width: 640, height: 1100, child: CustomerWebBookingDetailsModal(booking: booking)));
      await tester.ensureVisible(find.text(tr('cancel_booking')).last);
      await tapOn(tester, find.text(tr('cancel_booking')).last);
      await tester.ensureVisible(find.text(tr('web.booking_details.confirm_cancellation')));
      await tapOn(tester, find.text(tr('web.booking_details.confirm_cancellation')));
      expect(find.text(tr('web.booking_details.cancelled_refund_failed')), findsOneWidget);
      final stored = BookingRepository.instance.bookingsNotifier.value.single;
      expect(stored.statusEnum, BookingStatus.cancelled);
      expect(stored.paymentStatus, 'Paid Online', reason: 'a refused refund is not "processing"');
    });
  });
}
