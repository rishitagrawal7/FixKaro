import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/user_message.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// PR #63 fix-forward: a checkout retried with the same booking key can get back the booking the first
/// attempt made, even after it was cancelled (the server replays its stored answer, which still says CREATED).
/// The app must never show that as a successful booking.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  http.Response ok(Object data) =>
      http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json'});

  late List<String> calls;

  /// A fake server: POST /bookings answers [postStatus] for booking b-1; GET /bookings/b-1 answers [currentStatus].
  ApiClient server({required String postStatus, required String currentStatus}) => ApiClient(
        httpClient: MockClient((req) async {
          calls.add('${req.method} ${req.url.path}');
          if (req.method == 'POST') return ok({'id': 'b-1', 'bookingReference': 'FK-1', 'status': postStatus, 'totalPaise': 50000});
          return ok({'id': 'b-1', 'bookingReference': 'FK-1', 'status': currentStatus, 'totalPaise': 50000});
        }),
      );

  Future<Map<String, dynamic>> book(ApiClient client, {String key = 'key-1'}) => BookingRepository.instance.createBookingFromApi(
        items: const [
          {'serviceId': 's-1', 'quantity': 1},
        ],
        addressId: 'a-1',
        scheduledStartTime: DateTime.utc(2030, 1, 15, 4, 30),
        idempotencyKey: key,
        apiClient: client,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    BookingRepository.instance.bookingsNotifier.value = [];
    calls = [];
  });

  test('a retry whose replayed booking is now CANCELLED is refused, not shown as booked', () async {
    // First attempt: the booking was made (the phone may not have seen the answer on 2G)
    await book(server(postStatus: 'CREATED', currentStatus: 'CREATED'));
    BookingRepository.instance.bookingsNotifier.value = [];
    calls.clear();
    // The booking is cancelled meanwhile; the retry replays the stored CREATED answer
    await expectLater(
      book(server(postStatus: 'CREATED', currentStatus: 'CANCELLED')),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', BookingRepository.replayClosedCode)),
    );
    expect(calls, ['POST /api/v1/bookings', 'GET /api/v1/bookings/b-1'], reason: 'the current status is checked on a retry');
    expect(BookingRepository.instance.bookingsNotifier.value, isEmpty, reason: 'no booking is added as if it succeeded');
  });

  test('a replay that itself says CANCELLED is refused at once', () async {
    await expectLater(
      book(server(postStatus: 'CANCELLED', currentStatus: 'CANCELLED'), key: 'k-cancelled'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', BookingRepository.replayClosedCode)),
    );
    expect(BookingRepository.instance.bookingsNotifier.value, isEmpty);
  });

  test('PAYMENT_FAILED is not closed: the same booking comes back so payment is retried on it (no second booking)', () async {
    await book(server(postStatus: 'CREATED', currentStatus: 'CREATED'), key: 'k-pf');
    final res = await book(server(postStatus: 'CREATED', currentStatus: 'PAYMENT_FAILED'), key: 'k-pf');
    expect(res['id'], 'b-1');
  });

  test('a booking kept from a failed payment is refused when it was cancelled since; offline it carries on', () async {
    await expectLater(
      BookingRepository.instance.ensureNotCancelled('b-1', apiClient: server(postStatus: 'x', currentStatus: 'CANCELLED')),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', BookingRepository.replayClosedCode)),
    );
    await BookingRepository.instance.ensureNotCancelled('b-1', apiClient: server(postStatus: 'x', currentStatus: 'PAYMENT_FAILED'));
    final offline = ApiClient(httpClient: MockClient((_) async => throw const SocketException('offline')));
    await BookingRepository.instance.ensureNotCancelled('b-1', apiClient: offline);
    expect(File('lib/features/booking/presentation/booking_summary_screen.dart').readAsStringSync(), contains('await _repository.ensureNotCancelled('));
    expect(File('lib/features/customer_web/presentation/views/customer_web_booking_view.dart').readAsStringSync(), contains('await _bookingRepository.ensureNotCancelled(_unpaidBooking!.id);'));
  });

  test('a retry whose booking is still open succeeds normally', () async {
    await book(server(postStatus: 'CREATED', currentStatus: 'CREATED'));
    calls.clear();
    final res = await book(server(postStatus: 'CREATED', currentStatus: 'CONFIRMED'));
    expect(res['id'], 'b-1');
    expect(calls.last, 'GET /api/v1/bookings/b-1');
  });

  test('a first attempt makes no extra request', () async {
    await book(server(postStatus: 'CREATED', currentStatus: 'CANCELLED'), key: 'fresh-key');
    expect(calls, ['POST /api/v1/bookings']);
  });

  test('the customer is told plainly, and every booking screen drops the old key', () {
    final message = userMessage(const ApiException(code: BookingRepository.replayClosedCode, message: 'x', statusCode: 409));
    expect(message, contains('cancelled'));
    expect(File('lib/features/cart/presentation/review_order_screen.dart').readAsStringSync(),
        contains('_cartRepository.clearCheckoutKey();'));
    expect(File('lib/features/booking/presentation/booking_summary_screen.dart').readAsStringSync(),
        contains("key: const Key('booking_replay_closed')"));
    final web = File('lib/features/customer_web/presentation/views/customer_web_booking_view.dart').readAsStringSync();
    expect(web, contains('err.code == BookingRepository.replayClosedCode'));
  });
}
