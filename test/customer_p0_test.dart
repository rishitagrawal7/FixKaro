// Customer P0 and pilot must-have fixes: cart time, cash only, serviceability, support, next steps.
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/user_message.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/payment_model.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_confirmation_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/help_cards.dart';
import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';
import 'package:fixkaro_app/features/booking/presentation/payment_method_selector_card.dart';
import 'package:fixkaro_app/features/booking/presentation/report_issue_sheet.dart';
import 'package:fixkaro_app/features/cart/domain/cart_item.dart';
import 'package:fixkaro_app/features/cart/presentation/review_order_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_support_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_server.dart';

const _service = PopularService(
  id: 'deep-clean',
  name: 'Full Home Deep Cleaning',
  description: 'Deep cleaning service',
  price: 'Starting ₹1499',
  rating: 4.9,
  duration: '120 min',
  categoryId: 'cleaning',
);
const _address = UserAddress(
  id: 'addr-1',
  title: 'Home',
  houseFlatNumber: 'Flat 3',
  street: 'Main Road',
  area: 'Lashkar',
  city: 'Gwalior',
  pincode: '474001',
);

BookingModel _booking() => BookingRepository.instance.createBooking(
    service: _service, address: _address, date: DateTime.now(), timeSlot: '09:00 AM - 11:00 AM');

Future<void> _show(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2600);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => FeatureFlagService.instance.setForTesting({}));

  test('cart custom time books the time picked, 12h or 24h, and never invents 9:00', () {
    final day = DateTime(2027, 1, 5);
    expect(scheduledStartFor(day, 'Custom Slot (3:30 PM)'), DateTime(2027, 1, 5, 15, 30));
    expect(scheduledStartFor(day, 'Custom Slot (12:05 AM)'), DateTime(2027, 1, 5, 0, 5));
    expect(scheduledStartFor(day, 'Custom Slot (15:45)'), DateTime(2027, 1, 5, 15, 45));
    expect(scheduledStartFor(day, '11:00 AM - 01:00 PM'), DateTime(2027, 1, 5, 11));
    expect(() => scheduledStartFor(day, 'Custom Slot'), throwsFormatException);
  });

  testWidgets('cash only unless online payments are switched on', (tester) async {
    Widget card() => Scaffold(
        body: PaymentMethodSelectorCard(selectedMethod: PaymentMethodType.payOnCompletion, onChanged: (_) {}));
    await _show(tester, card());
    expect(find.text(PaymentMethodType.payOnCompletion.label), findsOneWidget);
    expect(find.text(PaymentMethodType.upi.label), findsNothing);

    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
    await tester.pumpWidget(const SizedBox());
    await _show(tester, card());
    expect(find.text(PaymentMethodType.upi.label), findsOneWidget);
  });

  test('nobody online is not "we do not serve you" for a served PIN', () async {
    const offline = {'serviceAvailable': false, 'eligibleWorkerCount': 0};
    Future<Map<String, dynamic>?> check(bool served) async {
      Map<String, dynamic>? result;
      await withServer({
        '/check-eligibility': offline,
        '/service-areas/474001': {'pincode': '474001', 'isServiceable': served},
      }, () async => result = await BookingRepository.instance.checkAreaBookable(pincode: '474001'));
      return result;
    }

    expect(await check(true), containsPair('serviceAvailable', true));
    expect(await check(true), containsPair('noProOnline', true));
    expect(await check(false), containsPair('serviceAvailable', false));
  });

  test('the server\'s "area not serviceable" has its own message', () {
    expect(userMessage(ApiException(code: 'AREA_NOT_SERVICEABLE', message: 'x', statusCode: 400)),
        tr('err_not_serviceable'));
  });

  testWidgets('a worker\'s reply is not labelled FixKaro Support', (tester) async {
    await withServer({
      '/disputes': [
        {
          'id': 't1',
          'status': 'OPEN',
          'subject': 'Problem',
          'messages': [
            {'senderRole': 'WORKER', 'messageText': 'from the worker'},
          ],
        },
      ],
    }, () async => _show(tester, Scaffold(body: ReportIssueSheet(booking: _booking()))));
    expect(find.text('from the worker'), findsOneWidget);
    expect(find.text('Professional'), findsOneWidget);
    expect(find.text('FixKaro Support'), findsNothing);
  });

  testWidgets('support without a booking: no made-up number, and the dialog closes', (tester) async {
    BookingRepository.instance.bookingsNotifier.value = [];
    await _show(tester, const CustomerSupportScreen());
    await tester.tap(find.text(tr('customer_support.booking_issue')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr('customer_support.raise_support_ticket')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1800'), findsNothing);
    expect(find.textContaining(r'\n'), findsNothing);
    expect(find.byKey(const Key('support_report_problem')), findsOneWidget);
    await tester.tap(find.text(tr('customer_support.understood')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('warranty claims are listed with tickets', (tester) async {
    await _show(
        tester,
        Scaffold(
          body: CustomerTicketsTab(
            loadTickets: () async => {'tickets': <dynamic>[]},
            loadClaims: () async => [
              {'status': 'SUBMITTED', 'issueCategory': 'LEAK', 'description': 'tap leaks again'},
            ],
          ),
        ));
    expect(find.textContaining('tap leaks again'), findsOneWidget);
  });

  testWidgets('a long search says what to do; a new one does not', (tester) async {
    await _show(tester, Scaffold(body: SlowSearchNotice(since: DateTime.now())));
    expect(find.byKey(const Key('slow_search_notice')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, Scaffold(body: SlowSearchNotice(since: DateTime.now().subtract(const Duration(minutes: 11)))));
    expect(find.byKey(const Key('slow_search_notice')), findsOneWidget);
    expect(find.byKey(const Key('help_contacts')), findsOneWidget);
  });

  testWidgets('after booking: what happens next, with the cash amount', (tester) async {
    final booking = _booking();
    await _show(tester, BookingConfirmationScreen(booking: booking));
    expect(find.byKey(const Key('booking_next_steps')), findsOneWidget);
    expect(find.text(tr('next_steps.pay', {'amount': booking.totalPrice.toStringAsFixed(2)})), findsOneWidget);
  });

  testWidgets('cancel rule is stated when there is no late fee', (tester) async {
    await _show(tester, Scaffold(body: LateFeeNotice(load: () async => {'enabled': false})));
    expect(find.text(tr('cancel_rule.free')), findsOneWidget);
    expect(find.text(tr('cancel_rule.on_the_way')), findsOneWidget);
  });

  testWidgets('no server price: Retry shown and Confirm disabled', (tester) async {
    await withServer(const {}, () async {
      await _show(
          tester,
          ReviewOrderScreen(
            cartItems: [CartItem(id: 'c1', service: _service, unitPrice: 199, addedAt: DateTime(2027))],
            address: _address,
            date: DateTime(2027, 1, 5),
            timeSlot: '09:00 AM - 11:00 AM',
            recipient: const BookingRecipient(),
            instructions: const SpecialInstructions(),
          ));
    });
    expect(find.byKey(const Key('quote_retry')), findsOneWidget);
    final confirm = tester.widgetList<ElevatedButton>(find.byWidgetPredicate((w) => w is ElevatedButton)).last;
    expect(confirm.onPressed, isNull);
  });
}
