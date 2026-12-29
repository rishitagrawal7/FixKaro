import 'dart:convert';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/utils/money_text.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/youpi_payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/extra_work_quotes_card.dart';
import 'package:fixkaro_app/features/booking/presentation/job_photos_card.dart';
import 'package:fixkaro_app/features/booking/presentation/pay_online.dart';
import 'package:fixkaro_app/features/booking/presentation/payment_history_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/payment_receipt_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/service_details_screen.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_auth_modal.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_cash_due_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_chat_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_location_modal.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_my_bookings_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_payment_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_tracking_view.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';
import 'support/test_catalog.dart';

BookingModel _booking({String status = 'COMPLETED'}) => BookingModel.fromJson({
      'id': 'b-1',
      'bookingReference': 'FK-1',
      'status': status,
      'totalPaise': 35282,
      'totalRupees': 352.82,
      'amountDuePaise': 35282,
      'paymentStatus': 'Pending',
    });

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    BookingRepository.instance.bookingsNotifier.value = [];
  });
  tearDown(() => FeatureFlagService.instance.setForTesting({}));

  void online(bool on) => FeatureFlagService.instance.setForTesting({'online_payments_enabled': on});

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: Scaffold(body: screen)));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle(const Duration(seconds: 1));
  }

  group('one rupee sign from every money format', () {
    test('rupeeText has none, YouPI amountText has one', () {
      expect(rupeeText(150), '150');
      expect(rupeeText(150.5), '150.50');
      expect(const YoupiPaymentOrder(paymentId: 'p', amountPaise: 15005, checkoutUrl: null).amountText, '₹150.05');
    });

    testWidgets('extra work card: quote amounts and the cash balance', (tester) => withServer({
          '/extra-work-quotes': [
            {'id': 'q1', 'status': 'APPROVED', 'totalPaise': 15000, 'description': 'New regulator', 'labourPaise': 15000, 'materialPaise': 0},
          ],
          '/bookings/b-1': {'amountDuePaise': 15000},
        }, () async {
          online(false);
          await show(tester, SingleChildScrollView(child: ExtraWorkQuotesCard(booking: _booking(status: 'WORK_IN_PROGRESS'), apiClient: ApiClient())));
          expect(find.text(tr('extra_work_quotes.balance_due_cash', {'_amountDuePaise': '₹150'})), findsOneWidget);
          expect(find.textContaining('₹₹'), findsNothing);
          expect(find.text(tr('extra_work_quotes.pay_balance')), findsNothing);
          await close(tester);
        }));

    testWidgets('payment history and receipt', (tester) => withServer({
          '/payments/history': [
            {'paymentId': 'p-1', 'bookingId': 'b-1', 'amountPaise': 35282, 'status': 'CAPTURED', 'createdAt': '2026-12-01T10:00:00Z'},
          ],
        }, () async {
          await show(tester, const PaymentHistoryScreen());
          expect(find.textContaining('₹₹'), findsNothing);
          await show(tester, const PaymentReceiptScreen(payment: {'paymentId': 'p-1', 'amountPaise': 35282, 'status': 'CAPTURED'}, refunds: [
            {'amountPaise': 100, 'status': 'PROCESSED'},
          ]));
          expect(find.textContaining('₹352.82'), findsWidgets);
          expect(find.textContaining('₹₹'), findsNothing);
          await close(tester);
        }));

    testWidgets('service details total', (tester) async {
      await show(tester, ServiceDetailsScreen(service: testServices.first));
      expect(find.text('₹299'), findsWidgets);
      expect(find.textContaining('₹₹'), findsNothing);
      // the share button only claimed to copy a link
      expect(find.byTooltip(tr('service_details.share')), findsNothing);
      await close(tester);
    });
  });

  group('web follows the online payment flag', () {
    testWidgets('my bookings offers to pay online only while on; off, it says how to pay', (tester) async {
      ProfileRepository.instance.isLoggedInNotifier.value = true;
      addTearDown(() => ProfileRepository.instance.isLoggedInNotifier.value = false);
      for (final on in [false, true]) {
        online(on);
        BookingRepository.instance.bookingsNotifier.value = [_booking(status: 'ASSIGNED')];
        await show(tester, const CustomerWebMyBookingsView());
        expect(find.text(tr('web.my_bookings.pay_now')), on ? findsWidgets : findsNothing);
        expect(find.text(tr('web.my_bookings.how_to_pay')), on ? findsNothing : findsWidgets);
      }
      await close(tester);
    });

    testWidgets('tracking: online button only while on, cash button either way', (tester) async {
      for (final on in [false, true]) {
        online(on);
        final b = _booking();
        BookingRepository.instance.bookingsNotifier.value = [b];
        await show(tester, CustomerWebTrackingView(initialBooking: b));
        expect(find.text(tr('web.tracking.pay_online', {'totalPrice': '352.82'})), on ? findsOneWidget : findsNothing);
        expect(find.text(tr('web.tracking.settle_with_cash')), findsOneWidget);
      }
      await close(tester);
    });

    testWidgets('pay online refuses to start while off', (tester) async {
      online(false);
      var paid = true;
      await show(tester, Builder(builder: (context) => TextButton(
            onPressed: () async => paid = await payOnlineForBooking(context, _booking()),
            child: const Text('go'),
          )));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(paid, false);
      expect(find.text(tr('pay_msg_pay_cash_only')), findsOneWidget);
    });

    testWidgets('the payment page shows no gateway while off, and never for a booking paid in cash', (tester) async {
      online(false);
      await show(tester, CustomerWebPaymentView(booking: _booking()));
      expect(find.byKey(const Key('web_cash_due')), findsOneWidget);
      expect(find.text(tr('web.payment.select_payment_method')), findsNothing);
      for (final on in [false, true]) {
        online(on);
        await show(tester, CustomerWebPaymentView(booking: _booking().copyWith(paymentStatus: 'Paid in Cash', amountDue: 0)));
        expect(find.text(tr('web.payment.select_payment_method')), findsNothing, reason: 'on=$on');
      }
      online(true);
      await show(tester, CustomerWebPaymentView(booking: _booking()));
      expect(find.text(tr('web.payment.select_payment_method')), findsOneWidget);
      await close(tester);
    });

    testWidgets('nothing due is said as such', (tester) async {
      await show(tester, CustomerWebCashDueView(booking: _booking().copyWith(amountDue: 0), onBack: () {}));
      expect(find.text(tr('web.cash_due.nothing')), findsOneWidget);
    });

    testWidgets('the page in place of the gateway states the amount, never a zero', (tester) async {
      await show(tester, CustomerWebCashDueView(booking: _booking(), onBack: () {}));
      expect(find.text(tr('web.cash_due.amount', {'amount': '352.82'})), findsOneWidget);
      await show(tester, CustomerWebCashDueView(booking: BookingModel.fromJson({'id': 'b-2', 'status': 'ASSIGNED'}), onBack: () {}));
      expect(find.text(tr('web.cash_due.no_amount')), findsOneWidget);
    });
  });

  group('web gaps', () {
    testWidgets('chat without a booking has nothing to type into', (tester) async {
      await show(tester, const CustomerWebChatView());
      expect(find.byKey(const Key('web_chat_no_booking')), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('location: no GPS button that cannot work, no made-up PIN', (tester) async {
      await show(tester, const CustomerWebLocationModal());
      expect(find.text(tr('web.location.use_my_current_location')), findsNothing);
      expect(find.textContaining('110070'), findsNothing);
      await close(tester);
    });

    testWidgets('sign-in links the terms and privacy text', (tester) async {
      await show(tester, const CustomerWebAuthModal());
      await tester.ensureVisible(find.byKey(const Key('web_terms_link')));
      await tester.tap(find.byKey(const Key('web_terms_link')));
      await tester.pumpAndSettle();
      expect(find.text(tr('legal_terms_title')), findsOneWidget);
      expect(find.byKey(const Key('web_privacy_link')), findsOneWidget);
    });

    testWidgets('tracking opened before the bookings arrive starts polling when they do', (tester) async {
      var polls = 0;
      await http.runWithClient(() async {
        await show(tester, const CustomerWebTrackingView());
        expect(polls, 0);
        BookingRepository.instance.bookingsNotifier.value = [_booking(status: 'ASSIGNED')];
        await tester.pump(const Duration(seconds: 11));
        await close(tester);
      }, () => MockClient((r) async {
            if (r.url.path.endsWith('/tracking')) polls++;
            return http.Response('{"success":false,"error":{"code":"NOT_FOUND"}}', 404);
          }));
      expect(polls, greaterThan(0));
    });

    testWidgets('a photo that cannot load says so', (tester) async {
      await show(tester, JobPhotosCard(booking: BookingModel.fromJson({'id': 'b-3', 'status': 'COMPLETED', 'photos': {'before': ['https://x.invalid/a.jpg'], 'after': <String>[]}})));
      await tester.pumpAndSettle();
      expect(find.text(tr('job_photos.unavailable')), findsOneWidget);
    });
  });

  group('session and refresh', () {
    test('a refresh asked for by a button reports a failure', () => withServer(const {}, () async {
          await expectLater(BookingRepository.instance.syncBookingsFromBackend(throwOnError: true), throwsA(anything));
          await BookingRepository.instance.syncBookingsFromBackend(); // background callers stay quiet
        }));

    test('tabs share a session: a newer token and a sign-out are picked up, another person is not', () async {
      FixKaroStorageService.debugSharedTabs = true;
      addTearDown(() => FixKaroStorageService.debugSharedTabs = null);
      String jwt(String sub, int n) => 'h.${base64Url.encode(utf8.encode('{"sub":"$sub","n":$n}'))}.s';
      final storage = FixKaroStorageService.instance;
      await storage.saveAuthTokens(accessToken: jwt('a', 1), refreshToken: 'r1');
      final prefs = await SharedPreferences.getInstance();
      Future<void> otherTab(String sub, String refresh) async {
        await prefs.setString(FixKaroStorageService.keyAccessToken, jwt(sub, 2));
        await prefs.setString(FixKaroStorageService.keyRefreshToken, refresh);
      }

      await otherTab('a', 'r2');
      expect(await storage.reloadAuthTokens(), true);
      expect(storage.getRefreshToken(), 'r2');
      await otherTab('b', 'r3');
      expect(await storage.reloadAuthTokens(), false);
      expect(storage.getRefreshToken(), 'r2', reason: 'never adopts another account');
      await storage.clearAuthSession();
      await storage.clearAuthSession(); // the shared session-ended path cleans up more than once
      expect(prefs.getString(FixKaroStorageService.keyRefreshToken), 'r3', reason: 'the other person stays signed in');
      expect(await storage.reloadAuthTokens(), false, reason: 'a later 401 must not pick up their tokens');
      expect(storage.getAccessToken(), isNull);
      await storage.saveAuthTokens(accessToken: jwt('a', 3), refreshToken: 'r4');
      await prefs.remove(FixKaroStorageService.keyAccessToken);
      await prefs.remove(FixKaroStorageService.keyRefreshToken);
      expect(await storage.reloadAuthTokens(), true);
      expect(storage.getRefreshToken(), isNull);
    });

    test('signed out in another tab: this one is told its session ended', () async {
      FixKaroStorageService.debugSharedTabs = true;
      addTearDown(() => FixKaroStorageService.debugSharedTabs = null);
      await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'a1', refreshToken: 'r1');
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(FixKaroStorageService.keyAccessToken);
      await prefs.remove(FixKaroStorageService.keyRefreshToken);
      final before = ApiClient.sessionExpired.value;
      await http.runWithClient(() async {
        await expectLater(ApiClient().get('http://x/api/v1/bookings'), throwsA(anything));
      }, () => MockClient((r) async => http.Response('{"success":false,"error":{"code":"TOKEN_EXPIRED"}}', 401)));
      expect(ApiClient.sessionExpired.value, before + 1);
    });
  });
}
