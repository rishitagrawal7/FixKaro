import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/job_photos_card.dart';
import 'package:fixkaro_app/features/booking/presentation/payment_history_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/safety_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';

BookingModel booking({String status = 'CONFIRMED', String payment = 'Paid Online'}) => BookingModel.fromJson({
      'id': 'b1',
      'status': status,
      'paymentStatus': payment,
      'totalPaise': 70682,
      'cancellationFeePaise': 9900,
      'photos': {'before': ['https://x.test/1.jpg'], 'after': <String>[]},
    });

void main() {
  group('Cancellation costs are stated up front', () {
    test('free, with a full refund, before the professional sets off', () {
      expect(booking().cancellationNotice, contains('free'));
      expect(booking().cancellationNotice, contains('₹706.82'));
      expect(booking(payment: 'Pending').cancellationNotice, 'Cancelling now is free.');
    });

    test('less the fee once they are on the way', () {
      final notice = booking(status: 'WORKER_EN_ROUTE').cancellationNotice;
      expect(notice, contains('fee of ₹99.00'));
      expect(notice, contains('₹607.82 will be refunded'));
    });

    test('counting only what was paid, when extra work is still unpaid', () {
      final notice = BookingModel.fromJson({
        'id': 'b1', 'status': 'WORKER_EN_ROUTE', 'paymentStatus': 'Partially Paid',
        'totalPaise': 100682, 'amountDuePaise': 30000, 'cancellationFeePaise': 9900,
      }).cancellationNotice;
      expect(notice, contains('fee of ₹99.00'));
      expect(notice, contains('₹607.82 will be refunded'));
    });
  });

  testWidgets('payment history shows real payments and refunds', (tester) {
    final answer = jsonDecode(File('test/fixtures/customer/payment_history.json').readAsStringSync()) as Map;
    return withServer({'/payments/history': answer['data'] as Object}, () async {
      await tester.pumpWidget(const MaterialApp(home: PaymentHistoryScreen()));
      await tester.pumpAndSettle();
      expect(find.text('₹600.00'), findsOneWidget);
      expect(find.text('Refunded: ₹500.00 (1 refund)'), findsOneWidget);
    });
  });

  test('a bill with extra work adds up', () {
    final bill = BookingModel.fromJson({'id': 'b', 'subtotalPaise': 59900, 'taxPaise': 10782, 'discountPaise': 0, 'totalPaise': 100682});
    expect(bill.extraWork, 300);
    expect(bill.basePrice + bill.tax + bill.extraWork, closeTo(bill.totalPrice, 0.001));
  });

  test('notes for the professional', () {
    expect(bookingNotes(const BookingRecipient(), const SpecialInstructions()), '');
    expect(
      bookingNotes(
        const BookingRecipient(isForSelf: false, recipientName: 'Asha', recipientPhone: '9876543210', relationship: 'Parent'),
        const SpecialInstructions(callBeforeArriving: true, gateInstructions: 'Side gate'),
      ),
      'For: Asha [Parent]\nPlease message before arriving\nGate: Side gate',
    );
  });

  testWidgets('SOS alerts the safety team', (tester) => withServer({
        '/customer/sos': {'incidentId': 'SOS-ABC', 'status': 'ACTIVE'},
      }, () async {
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SafetySheet(bookingId: 'b1'))));
        await tester.tap(find.text('Alert the FixKaro safety team'));
        await tester.pumpAndSettle();
        expect(find.textContaining('SOS-ABC'), findsOneWidget);
      }));

  testWidgets('a failed SOS says so', (tester) => withServer({}, () async {
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SafetySheet(bookingId: 'b1'))));
        await tester.tap(find.text('Alert the FixKaro safety team'));
        await tester.pumpAndSettle();
        // Never silent: the alert was not sent, with Retry and Call 112
        expect(find.byKey(const Key('sos_not_sent')), findsOneWidget);
        expect(find.byKey(const Key('sos_retry')), findsOneWidget);
      }));

  testWidgets('shows the photos there are', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: JobPhotosCard(booking: booking()))));
    expect(find.text('Before'), findsOneWidget);
    expect(find.text('After'), findsNothing);
  });

  group('Sessions', () {
    late int refreshes;

    ApiClient client(http.Response Function() onRefresh) => ApiClient(
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('/auth/refresh')) {
              refreshes++;
              await Future<void>.delayed(const Duration(milliseconds: 10));
              return onRefresh();
            }
            return request.headers['Authorization'] == 'Bearer new'
                ? http.Response('{"success":true,"data":"ok"}', 200)
                : http.Response('{"success":false,"error":{"code":"UNAUTHORIZED","message":"Expired"}}', 401);
          }),
        );

    setUp(() async {
      refreshes = 0;
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'old', refreshToken: 'r1');
    });

    test('parallel requests share one refresh', () async {
      final api = client(() => http.Response(
            jsonEncode({'success': true, 'data': {'accessToken': 'new', 'refreshToken': 'r2'}}),
            200,
          ));
      expect(await Future.wait([for (var i = 0; i < 4; i++) api.get('https://x.test/a')]), everyElement('ok'));
      expect(refreshes, 1);
    });

    test('a network failure does not log anyone out', () async {
      final before = ApiClient.sessionExpired.value;
      final api = client(() => throw http.ClientException('offline'));
      await expectLater(api.get('https://x.test/a'), throwsA(isA<ApiException>()));
      expect(FixKaroStorageService.instance.getRefreshToken(), 'r1');
      expect(ApiClient.sessionExpired.value, before);
    });

    test('a session the server has ended asks for a new login', () async {
      final before = ApiClient.sessionExpired.value;
      final api = client(() => http.Response('{"success":false}', 401));
      await expectLater(api.get('https://x.test/a'), throwsA(isA<ApiException>()));
      expect(FixKaroStorageService.instance.getRefreshToken() ?? '', isEmpty);
      expect(ApiClient.sessionExpired.value, before + 1);
    });
  });
}
