import 'dart:io';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_tracking_view.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_catalog.dart';

/// What package:http really throws for a socket failure: both types at once.
class _SocketFailure implements http.ClientException, SocketException {
  _SocketFailure(this.message);
  @override
  final String message;
  @override
  Uri? get uri => null;
  @override
  InternetAddress? get address => null;
  @override
  int? get port => null;
  @override
  OSError? get osError => null;
}

const _url = 'http://x/api/v1/bookings';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  Future<ApiException> failure(Future<Object?> future) async {
    try {
      await future;
    } on ApiException catch (e) {
      return e;
    }
    throw StateError('expected a failure');
  }

  MockClient throwing(Object error) => MockClient((_) async => throw error);
  MockClient answering(int status, [String body = '<html>bad gateway</html>']) =>
      MockClient((_) async => http.Response(body, status));

  Future<ApiException> customerPost(MockClient c) => failure(ApiClient(httpClient: c).post(_url));
  Future<ApiException> workerPost(MockClient c) =>
      failure(WorkerApiClient(httpClient: c).requestPayout(amountPaise: 100, idempotencyKey: 'k'));

  test('a connection reset after a change was sent is unknown in both apps', () async {
    for (final post in [customerPost, workerPost]) {
      final error = await post(throwing(_SocketFailure('Connection reset by peer')));
      expect(error.outcomeUnknown, isTrue);
      expect(error.statusCode, 0);
    }
  });

  test('a failed DNS lookup or refused connection was never sent', () async {
    for (final message in ["Failed host lookup: 'x'", 'Connection refused']) {
      for (final post in [customerPost, workerPost]) {
        final error = await post(throwing(_SocketFailure(message)));
        expect(error.outcomeUnknown, isFalse, reason: message);
        expect(error.code, 'NO_INTERNET');
      }
    }
  });

  test('502 and 504 on a change are unknown; a named gateway refusal and a read are not', () async {
    for (final status in [502, 504]) {
      for (final post in [customerPost, workerPost]) {
        expect((await post(answering(status))).outcomeUnknown, isTrue, reason: '$status');
      }
      expect((await failure(ApiClient(httpClient: answering(status)).get(_url))).outcomeUnknown, isFalse);
    }
    const refused = '{"success":false,"error":{"code":"GATEWAY_ERROR","message":"refused"}}';
    expect((await customerPost(answering(502, refused))).outcomeUnknown, isFalse);
  });

  test('a booking with no clear answer says check, never "try again"', () {
    for (final status in [0, 408, 502]) {
      final message = bookingFailureMessage(ApiException(code: 'x', message: 'x', statusCode: status, outcomeUnknown: true));
      expect(message, tr('err_result_unknown'), reason: '$status');
    }
    expect(bookingFailureMessage(const ApiException(code: 'NO_INTERNET', message: 'x', statusCode: 0)),
        tr('booking_summary.no_connection'));
  });

  group('web cash settlement', () {
    BookingModel makeBooking() => BookingModel(
      id: 'bk-web-cash',
      service: testServices.first,
      address: BookingRepository.instance.addressesNotifier.value.isEmpty
          ? const UserAddress(id: 'a', title: 'Home', houseFlatNumber: '1', street: 's', area: 'a', city: 'c', state: 's', pincode: '110070')
          : BookingRepository.instance.addressesNotifier.value.first,
      date: DateTime(2030, 1, 1),
      timeSlot: '02:00 PM - 04:00 PM',
      basePrice: 399,
      serviceFee: 0,
      tax: 0,
      totalPrice: 399,
      status: BookingStatus.serviceCompleted.displayName,
      createdAt: DateTime(2030, 1, 1),
    );

    Future<void> settle(WidgetTester tester, Future<http.Response> Function() answer, String expectedKey) async {
      final booking = makeBooking();
      BookingRepository.instance.bookingsNotifier.value = [booking];
      addTearDown(() => BookingRepository.instance.bookingsNotifier.value = []);
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomerWebTrackingView(initialBooking: booking))));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.ensureVisible(find.text(tr('web.tracking.settle_with_cash')));
        await tester.tap(find.text(tr('web.tracking.settle_with_cash')));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(tr('web.tracking.confirm')));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
      }, () => MockClient((req) async => req.method == 'POST' ? answer() : http.Response('{"success":true,"data":[]}', 200)));
      expect(find.text(tr(expectedKey)), findsOneWidget);
      expect(BookingRepository.instance.bookingsNotifier.value.where((b) => b.paymentStatus == 'Settled in Cash'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    }

    testWidgets('a refusal is shown and nothing is marked settled', (tester) async {
      await settle(tester, () async => http.Response('{"success":false,"error":{"code":"X","message":"no"}}', 400),
          'active_booking_tracking.cash_payment_not_recorded');
    });

    testWidgets('no answer says check first', (tester) async {
      await settle(tester, () async => throw _SocketFailure('Connection reset by peer'), 'err_result_unknown');
    });
  });

  testWidgets('the alert setup tile is shown only where the phone has those settings', (tester) async {
    tester.view.physicalSize = const Size(800, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    WorkerRepository.instance.profileNotifier.value = WorkerRepository.instance.profileNotifier.value;
    for (final (platform, shown) in [(TargetPlatform.android, findsOneWidget), (TargetPlatform.iOS, findsNothing)]) {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: WorkerProfileView(key: ValueKey(platform), onLogout: () {}))));
      await tester.pump();
      expect(find.text(tr('worker.reliability.title')), shown, reason: '$platform');
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
