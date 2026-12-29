import 'dart:async';
import 'dart:convert';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/cash_payment_recorder.dart';
import 'package:fixkaro_app/features/booking/data/payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/payment_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/extra_work_quotes_card.dart';
import 'package:fixkaro_app/features/customer/presentation/customer_payment_status_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_booking_details_modal.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_my_bookings_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_payment_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_tracking_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

/// REVIEW_BATCH_10 blocker: after "I paid in cash" no screen may offer a second, online payment. The
/// server's booking still reads "Pending" until the professional confirms.
void main() {
  final backend = FakeBackend();
  final bookings = BookingRepository.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'customer-token', refreshToken: 'r');
    CashPaymentRecorder.forgetMemory();
    backend.reset();
    // Online payment is offered only when the server says so: on here, so hiding it means the claim did it
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
    addTearDown(() => FeatureFlagService.instance.setForTesting({}));
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: Scaffold(body: screen)));
    await settle(tester);
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f.first);
    await settle(tester);
    await tester.tap(f.first);
    await settle(tester);
  }

  void scenario(String name, Future<void> Function(WidgetTester, FakeBooking, BookingModel) body) {
    testWidgets(name, (tester) => backend.run(() async {
          tester.view.physicalSize = const Size(1200, 2400);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          final job = backend.addBooking(status: 'COMPLETED', assigned: true);
          final booking = BookingModel.fromJson(backend.customerView(job));
          bookings.bookingsNotifier.value = [booking];
          await body(tester, job, booking);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle(const Duration(seconds: 1));
        }));
  }

  Finder payOnline(BookingModel b) => find.text(tr('web.tracking.pay_online', {'totalPrice': b.totalPrice.toStringAsFixed(2)}));

  Future<void> sayPaidOnWeb(WidgetTester tester) async {
    await tapOn(tester, find.text(tr('web.tracking.settle_with_cash')));
    await tapOn(tester, find.text(tr('web.tracking.confirm')));
  }

  Future<void> expectNoOnlinePayment(WidgetTester tester, BookingModel booking, {required String status}) async {
    await show(tester, CustomerWebTrackingView(initialBooking: booking));
    expect(payOnline(booking), findsNothing, reason: 'web tracking');

    await show(tester, CustomerWebPaymentView(booking: booking));
    expect(find.text(tr('web.payment.select_payment_method')), findsNothing, reason: 'web payment view');
    expect(find.text(status), findsOneWidget);
    expect(find.text(tr('web.payment.pay_amount', {'amount': booking.totalPrice.toStringAsFixed(2)})), findsNothing, reason: 'pay button');
    expect(find.text(tr('web.payment.back_to_my_bookings')), findsOneWidget);

    await show(tester, CustomerWebBookingDetailsModal(booking: booking, onPay: (_) {}));
    expect(find.text(tr('web.booking_details.pay_invoice')), findsNothing, reason: 'web details');

    await show(tester, const CustomerWebMyBookingsView());
    expect(find.text(tr('web.my_bookings.pay_now')), findsNothing, reason: 'web bookings list');

    await show(tester, ActiveBookingTrackingScreen(bookingId: booking.id));
    expect(find.byKey(const Key('tracking_pay_online')), findsNothing, reason: 'mobile tracking');

    final result = await PaymentRepository.instance
        .processPayment(bookingId: booking.id, method: PaymentMethodType.upi, amount: booking.totalPrice);
    expect(result.message, tr('pay_msg_cash_claimed'));
    expect(backend.calls.where((c) => c.contains('/payments/')), isEmpty);
  }

  Future<void> claim(String bookingId) =>
      CashPaymentRecorder(record: (id, amount, key) async => true, onRecorded: (_) {}).submit(bookingId, 100);

  String waiting(BookingModel b) => tr('active_booking_tracking.cash_waiting_confirm', {'totalPrice': b.totalPrice.toStringAsFixed(2)});

  scenario('web: once the cash claim is sent, no screen offers online payment, also after a reload', (tester, job, booking) async {
    await show(tester, CustomerWebTrackingView(initialBooking: booking));
    expect(payOnline(booking), findsOneWidget);
    await sayPaidOnWeb(tester);
    expect(payOnline(booking), findsNothing);
    expect(find.byKey(const Key('web_tracking_cash_waiting')), findsOneWidget);

    CashPaymentRecorder.forgetMemory(); // reload: only what was stored is left
    await expectNoOnlinePayment(tester, booking, status: waiting(booking));
  });

  scenario('a cash claim with no answer offers only "cash" again, not a second way to pay', (tester, job, booking) async {
    backend.down.add('/cash-collections/request');
    await show(tester, CustomerWebTrackingView(initialBooking: booking));
    await sayPaidOnWeb(tester);
    expect(payOnline(booking), findsNothing);
    expect(find.byKey(const Key('web_tracking_cash_unknown')), findsOneWidget);
    expect(find.text(tr('web.tracking.settle_with_cash')), findsOneWidget);

    CashPaymentRecorder.forgetMemory();
    await expectNoOnlinePayment(tester, booking, status: tr('cash_claim_unanswered'));
    expect(find.byKey(const Key('tracking_cash_unknown')), findsOneWidget);
    expect(find.text(tr('active_booking_tracking.paid_in_cash')), findsOneWidget);

    backend.down.clear();
    await show(tester, CustomerWebTrackingView(initialBooking: booking));
    await sayPaidOnWeb(tester);
    expect(find.byKey(const Key('web_tracking_cash_waiting')), findsOneWidget);
    expect(payOnline(booking), findsNothing);
  });

  scenario('web with online payments off: a sent claim is shown, the cash is not asked for again', (tester, job, booking) async {
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': false});
    await show(tester, CustomerWebPaymentView(booking: booking));
    expect(find.byKey(const Key('web_cash_due')), findsOneWidget);

    await claim(booking.id);
    await show(tester, CustomerWebPaymentView(booking: booking));
    expect(find.byKey(const Key('web_cash_due')), findsNothing);
    expect(find.byKey(const Key('web_payment_cash_claimed')), findsOneWidget);
    expect(find.text(waiting(booking)), findsOneWidget);
  });

  scenario('the extra-work balance and the payment retry offer no online payment either', (tester, job, booking) async {
    final api = ApiClient(httpClient: MockClient((request) async {
      final Object data = request.url.path.endsWith('/extra-work-quotes')
          ? [{'id': 'q1', 'status': 'APPROVED', 'title': 'Tap', 'totalAmountPaise': 10000}]
          : {'amountDuePaise': 10000};
      return http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json'});
    }));
    final balance = find.text(tr('extra_work_quotes.pay_online', {'_amountDuePaise': '₹100'}));
    final retry = find.byKey(const Key('payment_status_retry'));
    Future<void> showBoth(Finder matchBalance, Matcher m) async {
      await show(tester, ExtraWorkQuotesCard(booking: booking, apiClient: api));
      expect(matchBalance, m);
      await show(tester, CustomerPaymentStatusView(booking: booking.copyWith(paymentStatus: 'Payment Failed')));
      expect(retry, m);
    }

    await showBoth(balance, findsOneWidget);
    await CashPaymentRecorder(record: (id, amount, key) async => true, onRecorded: (_) {}).submit(booking.id, 100);
    await showBoth(balance, findsNothing);
  });

  scenario('a failed online attempt is not retried after a cash claim', (tester, job, booking) async {
    job.status = 'PAYMENT_FAILED'; // the screen reads the booking again from the server
    final failed = booking.copyWith(status: 'PAYMENT_FAILED', paymentStatus: 'Payment Failed');
    final retry = find.byKey(const Key('tracking_retry_payment'));
    bookings.bookingsNotifier.value = [failed];
    await show(tester, ActiveBookingTrackingScreen(bookingId: booking.id));
    expect(retry, findsOneWidget);
    await CashPaymentRecorder(record: (id, amount, key) async => true, onRecorded: (_) {}).submit(booking.id, 100);
    bookings.bookingsNotifier.value = [failed];
    await show(tester, ActiveBookingTrackingScreen(bookingId: booking.id));
    expect(retry, findsNothing);
  });

  Future<PaymentResult> pay(String bookingId) =>
      PaymentRepository.instance.processPayment(bookingId: bookingId, method: PaymentMethodType.upi, amount: 100);

  scenario('a claim made while the order is being created keeps the checkout shut', (tester, job, booking) async {
    var opened = false;
    PaymentRepository.checkoutForTesting = (options) async {
      opened = true;
      return null;
    };
    addTearDown(() => PaymentRepository.checkoutForTesting = null);
    final result = await http.runWithClient(
      () => pay(booking.id),
      () => MockClient((request) async {
        await claim(booking.id);
        return http.Response(jsonEncode({'success': true, 'data': {'gatewayOrderId': 'order_1', 'keyId': 'rzp_test_k', 'amountPaise': 100}}), 200,
            headers: {'content-type': 'application/json'});
      }),
    );
    expect(opened, isFalse);
    expect(result.message, tr('pay_msg_cash_claimed'));
  });

  scenario('"cash" is off while an online payment is in progress, on web and mobile', (tester, job, booking) async {
    late Completer<Never?> sheet;
    PaymentRepository.checkoutForTesting = (options) => sheet.future;
    addTearDown(() => PaymentRepository.checkoutForTesting = null);
    bool enabled(String label) =>
        tester.widget<OutlinedButton>(find.ancestor(of: find.text(label), matching: find.bySubtype<OutlinedButton>())).onPressed != null;

    for (final (screen, online, cash) in <(Widget, Finder, String)>[
      (CustomerWebTrackingView(initialBooking: booking), payOnline(booking), tr('web.tracking.settle_with_cash')),
      (ActiveBookingTrackingScreen(bookingId: booking.id), find.byKey(const Key('tracking_pay_online')), tr('active_booking_tracking.paid_in_cash')),
    ]) {
      sheet = Completer<Never?>();
      await show(tester, screen);
      expect(enabled(cash), isTrue);
      await tapOn(tester, online);
      expect(PaymentRepository.instance.paying.value, isTrue);
      expect(enabled(cash), isFalse, reason: cash);
      sheet.complete(null); // the customer closes the payment window
      await settle(tester);
      expect(enabled(cash), isTrue);
    }
  });

  scenario('a second tab sees the first one\'s claim, and never overwrites it', (tester, job, booking) async {
    expect(CashPaymentRecorder.blocksOnlinePayment(booking.id), isFalse);
    PaymentRepository.checkoutForTesting = (options) async => null; // never the real Razorpay sheet
    addTearDown(() => PaymentRepository.checkoutForTesting = null);
    // The other tab writes to the shared store behind this tab's back
    SharedPreferences.setMockInitialValues({'customer_cash_claimed_bookings': booking.id});
    expect((await pay(booking.id)).message, tr('pay_msg_cash_claimed'));

    SharedPreferences.setMockInitialValues({'customer_cash_claimed_bookings': 'other-tab'});
    await claim('this-tab');
    final stored = (await SharedPreferences.getInstance()).getString('customer_cash_claimed_bookings')!.split(',');
    expect(stored, containsAll(['other-tab', 'this-tab']));
  });

  test('a refused claim leaves online payment open; a refused retry does not clear an unanswered one', () async {
    var answer = () async => false;
    final recorder = CashPaymentRecorder(record: (id, amount, key) => answer(), onRecorded: (_) {});
    await recorder.submit('b-refused', 100);
    expect(CashPaymentRecorder.blocksOnlinePayment('b-refused'), isFalse);

    answer = () async => throw const ApiException(code: 'NETWORK_TIMEOUT', message: '', statusCode: 408, outcomeUnknown: true);
    await recorder.submit('b-lost', 100);
    answer = () async => false;
    await recorder.submit('b-lost', 100);
    expect(CashPaymentRecorder.blocksOnlinePayment('b-lost'), isTrue);
  });
}
