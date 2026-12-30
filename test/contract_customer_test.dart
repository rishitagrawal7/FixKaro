import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/coupon_repository.dart';
import 'package:fixkaro_app/features/booking/data/youpi_payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/coupon_model.dart';
import 'package:fixkaro_app/features/booking/presentation/extra_work_quotes_card.dart';
import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';
import 'package:fixkaro_app/features/booking/presentation/payment_receipt_screen.dart';
import 'package:fixkaro_app/features/customer_web/data/support_repository.dart';
import 'package:fixkaro_app/features/profile/data/notification_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_server.dart';

/// Shapes taken from backend/src (controllers and routes named per test).
dynamic fixture(String name) =>
    (jsonDecode(File('test/fixtures/contract/customer/$name.json').readAsStringSync()) as Map)['data'];

/// One answer for every request; returns what the app sent.
Future<List<http.Request>> sending(Object? answer, Future<void> Function() body) async {
  final sent = <http.Request>[];
  await http.runWithClient(
    body,
    () => MockClient((request) async {
      sent.add(request);
      return http.Response(jsonEncode({'success': true, 'data': answer}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }),
  );
  return sent;
}

Map<String, dynamic> bodyOf(http.Request r) => jsonDecode(r.body) as Map<String, dynamic>;

const bookingId = '3fe38366-a444-4b64-bd74-0c2c0da30799';
const address = '44444444-4444-4444-8444-444444444444';
const items = [
  {'serviceId': 'tap-repair', 'quantity': 2}
];

void main() {
  final repo = BookingRepository.instance;

  group('booking money (booking.controller.ts)', () {
    test('quote is read in full and the request fits bookingQuoteSchema', () async {
      late BookingQuote quote;
      final sent = await sending(fixture('booking_quote'), () async {
        quote = await repo.fetchBookingQuoteFromApi(items: items, addressId: address, couponCode: 'WELCOME50', isExpress: true);
      });
      final price = quote.toBreakdown(couponCode: 'WELCOME50');
      expect([price.basePrice, price.tax, price.discountAmount, price.expressFee, price.totalAmount],
          [1198, 215.64, 50, 99, 1462.64]);
      expect([quote.totalPaise, quote.isExpress, quote.isExpressSupported], [146264, true, true]);
      expect(bodyOf(sent.single), {'items': items, 'addressId': address, 'isExpress': true, 'couponCode': 'WELCOME50'});
    });

    test('a quote with only paise still shows the right rupees', () {
      final json = Map<String, dynamic>.from(fixture('booking_quote') as Map)
        ..removeWhere((key, _) => key.endsWith('Rupees'));
      expect(BookingQuote.fromJson(json).totalRupees, 1462.64);
    });

    test('a quote with no total is refused, never offered as ₹0', () {
      for (final key in ['totalPaise', 'subtotalPaise']) {
        final json = Map<String, dynamic>.from(fixture('booking_quote') as Map)..remove(key);
        expect(() => BookingQuote.fromJson(json), throwsFormatException, reason: key);
      }
    });

    test('booking with unknown status, no address and no professional is still read', () {
      final booking = BookingModel.fromJson(Map<String, dynamic>.from((fixture('booking_unpaid_edge') as List).single as Map));
      expect([booking.totalPrice, booking.basePrice, booking.tax, booking.lateFee, booking.amountDue],
          [755.82, 599, 107.82, 49, 755.82]);
      expect(booking.assignedProfessional, isNull);
      expect(booking.review, isNull);
      expect(booking.status, 'SOME_NEW_STATUS');
      expect(() => booking.statusEnum, returnsNormally);
    });

    test('cancel returns the refund in paise', () async {
      Map<String, dynamic>? result;
      final sent = await sending(fixture('booking_cancel'), () async {
        result = await repo.cancelBookingOnBackend(bookingId, reason: 'Customer request');
      });
      expect((result!['refund'] as Map)['amountPaise'], 141364);
      expect((result!['refund'] as Map)['status'], 'PROCESSED');
      expect(bodyOf(sent.single), {'reason': 'Customer request'});
    });

    test('reschedule sends rescheduleSchema fields and slots are a list of text', () async {
      Map<String, dynamic>? slots;
      final sent = await sending(fixture('available_slots'), () async {
        slots = await repo.fetchBookingAvailableSlots(bookingId);
        await repo.rescheduleBookingOnBackend(bookingId,
            newScheduledDate: '2026-12-31', newScheduledSlot: '09:00 AM - 11:00 AM');
      });
      expect(slots!['availableDates'], ['2026-12-31', '2027-01-01']);
      expect(slots!['availableSlots'], hasLength(2));
      expect(bodyOf(sent.last), {'newScheduledDate': '2026-12-31', 'newScheduledSlot': '09:00 AM - 11:00 AM'});
    });

    test('create booking sends an ISO start time and nothing the schema needs is missing', () async {
      final sent = await sending({'id': bookingId, 'status': 'CONFIRMED'}, () async {
        await repo.createBookingFromApi(
            items: items, addressId: address, scheduledStartTime: DateTime.utc(2026, 12, 31, 4, 30), notes: 'Gate 2');
      });
      expect(bodyOf(sent.first), {
        'items': items,
        'addressId': address,
        'scheduledStartTime': '2026-12-31T04:30:00.000Z',
        'notes': 'Gate 2',
      });
    });
  });

  group('payments (payment.controller.ts, youpi.controller.ts, cash-collection.controller.ts)', () {
    test('order amount is paise, and verify reads CAPTURED', () async {
      Map<String, dynamic>? order, verified;
      final sent = await sending(fixture('payment_order'), () async => order = await repo.createPaymentOrder(bookingId));
      expect([order!['gatewayOrderId'], order!['amountPaise'], order!['keyId']],
          ['order_contract_1', 75582, 'rzp_test_contract']);
      expect(bodyOf(sent.single), {'bookingId': bookingId});

      final verify = await sending(fixture('payment_verify'), () async {
        verified = await repo.verifyPayment(razorpayOrderId: 'o', razorpayPaymentId: 'p', razorpaySignature: 's');
      });
      expect(verified!['status'], 'CAPTURED');
      expect(bodyOf(verify.single), {'razorpayOrderId': 'o', 'razorpayPaymentId': 'p', 'razorpaySignature': 's'});
    });

    test('cash claim sends whole paise', () async {
      final sent = await sending(fixture('cash_request'), () async {
        expect(await repo.recordCashPaymentOnBackend(bookingId, 755.82), isTrue);
      });
      expect(bodyOf(sent.single), {'bookingId': bookingId, 'amountPaise': 75582});
    });

    test('YouPI status and order are read, and off means unavailable', () async {
      final on = YoupiStatus.fromJson(Map<String, dynamic>.from(fixture('youpi_status') as Map));
      expect([on.available, on.merchantVpa, on.perBookingCapPaise, on.sessionMinutes], [true, 'fixkaro@upi', 200000, 15]);
      expect(YoupiStatus.fromJson(Map<String, dynamic>.from(fixture('youpi_status_off') as Map)).available, isFalse);

      late YoupiPaymentOrder order;
      final sent = await sending(fixture('youpi_order'), () async {
        order = await YoupiPaymentRepository.instance.createOrder(bookingId);
      });
      expect(order.amountText, '₹756.07');
      expect(order.checkoutUrl, isNull);
      expect(bodyOf(sent.single), {'bookingId': bookingId});
      final noAmount = Map<String, dynamic>.from(fixture('youpi_order') as Map)..remove('amountPaise');
      expect(() => YoupiPaymentOrder.fromJson(noAmount), throwsA(isA<TypeError>()));
    });

    Future<void> receiptScreen(WidgetTester tester, Map<String, dynamic> payment, Object receipt) =>
        sending(receipt, () async {
          tester.view.physicalSize = const Size(1200, 4000);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(MaterialApp(home: PaymentReceiptScreen(payment: payment, refunds: const [])));
          await tester.pumpAndSettle();
        });

    testWidgets('receipt shows the server amount and number', (tester) async {
      await receiptScreen(tester, {'paymentId': 'p1', 'status': 'CAPTURED', 'amountPaise': 75582},
          fixture('payment_receipt') as Object);
      expect(find.text('RCPT-2026-000123'), findsOneWidget);
      expect(find.text('₹755.82'), findsNWidgets(3));
    });

    testWidgets('a missing amount is a dash, never ₹0.00', (tester) async {
      final receipt = Map<String, dynamic>.from(fixture('payment_receipt') as Map)..remove('amountPaise');
      await receiptScreen(tester, {'paymentId': 'p1', 'status': 'SOMETHING_NEW'}, receipt);
      expect(find.textContaining('₹0'), findsNothing);
      expect(find.text('—'), findsWidgets);
    });

    testWidgets('late fee: amounts shown, and none invented when missing', (tester) async {
      Future<void> show(Object data) async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: LateFeeNotice(key: UniqueKey(), load: () async => data))));
        await tester.pumpAndSettle();
      }

      await show(fixture('late_fee') as Object);
      expect(find.textContaining('₹49'), findsNWidgets(2));
      await show({'enabled': true});
      expect(find.textContaining('₹'), findsNothing);
    });
  });

  group('extra work (booking.controller.ts getCustomerExtraWorkQuotesHandler)', () {
    Future<void> show(WidgetTester tester, Object quotes) => sending(quotes, () async {
          final booking = BookingModel.fromJson(Map<String, dynamic>.from((fixture('booking_unpaid_edge') as List).single as Map));
          await tester.pumpWidget(MaterialApp(
              home: Scaffold(body: SingleChildScrollView(child: ExtraWorkQuotesCard(key: UniqueKey(), booking: booking)))));
          await tester.pumpAndSettle();
        });

    testWidgets('the quote total is paise, and a missing one is not ₹0', (tester) async {
      await show(tester, fixture('extra_work_quotes') as Object);
      expect(find.textContaining('₹150.50'), findsOneWidget);
      final quote = Map<String, dynamic>.from((fixture('extra_work_quotes') as List).single as Map)..remove('totalAmountPaise');
      await show(tester, [quote]);
      expect(find.text('—'), findsOneWidget);
      expect(find.textContaining('₹0'), findsNothing);
    });
  });

  group('coupons (coupon.controller.ts)', () {
    test('list keeps paise and percentages apart', () {
      final coupons = [
        for (final c in fixture('coupons') as List) CouponModel.fromJson(Map<String, dynamic>.from(c as Map))
      ];
      expect([coupons[0].type, coupons[0].value, coupons[0].minOrderAmount, coupons[0].maxDiscountAmount, coupons[0].hasExpiry],
          [CouponType.flat, 50, 299, null, false]);
      expect([coupons[1].type, coupons[1].value, coupons[1].maxDiscountAmount, coupons[1].hasExpiry],
          [CouponType.percentage, 10, 100, true]);
    });

    test('validate reads rupees off and sends the legacy rupee orderAmount', () async {
      late CouponValidationResult result;
      final sent = await sending(fixture('coupon_validate'), () async {
        result = await CouponRepository.instance.validateCoupon('welcome50', 599);
      });
      expect([result.isValid, result.discountAmount, result.coupon!.value], [true, 50, 50]);
      expect(bodyOf(sent.single), {'code': 'WELCOME50', 'orderAmount': 599});
    });
  });

  group('addresses (address.controller.ts)', () {
    test('a saved address is read and sent back in the schema', () {
      final a = UserAddress.fromJson(Map<String, dynamic>.from((fixture('addresses') as List).single as Map));
      expect([a.title, a.houseFlatNumber, a.area, a.city, a.pincode, a.latitude, a.isDefault],
          ['WORK', '12-B', 'Phool Bagh', 'Gwalior', '474002', null, true]);
      final body = a.toJson();
      expect(body['label'], 'WORK');
      expect([body['houseFlat'], body['state']], ['12-B', 'Madhya Pradesh']);
      expect(body['streetArea'], contains('Phool Bagh'));
    });
  });

  group('support (customer-support.controller.ts)', () {
    final support = CustomerSupportRepository.instance;

    test('list and empty list', () async {
      await sending(fixture('support_tickets'), () async {
        final ticket = (await support.fetchMyTickets()).single;
        expect([ticket.subject, ticket.category, ticket.status, ticket.bookingId],
            ['Tap still leaks', 'QUALITY', 'IN_PROGRESS', null]);
        expect(ticket.createdAt.toUtc(), DateTime.utc(2026, 12, 30, 7));
      });
      await sending(fixture('support_tickets_empty'), () async => expect(await support.fetchMyTickets(), isEmpty));
    });

    test('a new ticket sends what the server validates', () async {
      final sent = await sending(fixture('support_ticket_created'), () async {
        await support.createTicket(category: 'TECHNICAL', subject: 's', description: 'd', idempotencyKey: 'k1');
      });
      expect(bodyOf(sent.single), {'category': 'TECHNICAL', 'subject': 's', 'description': 'd', 'idempotencyKey': 'k1'});
    });
  });

  group('notifications (customer-notifications.controller.ts)', () {
    Future<List<FixKaroNotification>> sync(Object data) async {
      final notifications = NotificationRepository.instance;
      notifications.notificationsNotifier.value = [];
      ProfileRepository.instance.isLoggedInNotifier.value = true;
      addTearDown(() => ProfileRepository.instance.isLoggedInNotifier.value = false);
      await withServer({'/customer/notifications': data}, notifications.syncFromServer);
      return notifications.notificationsNotifier.value;
    }

    test('refund shows its amount', () async {
      final list = await sync(fixture('notifications_refund') as Object);
      expect(list, hasLength(2));
      expect(list.first.body, contains('1413.64'));
      expect(list.first.title, isNot(startsWith('notif_')));
    });

    test('an unknown kind or a refund without an amount is left out', () async {
      final refund = Map<String, dynamic>.from((fixture('notifications_refund') as List).first as Map);
      expect(
          await sync([
            {...refund, 'id': 'a', 'amountPaise': null},
            {...refund, 'id': 'b', 'kind': 'SOMETHING_NEW'},
          ]),
          isEmpty);
    });
  });
}
