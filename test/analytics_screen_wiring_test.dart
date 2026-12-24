import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_server.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/analytics_service.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/payment_model.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/rating_review_dialog.dart';
import 'package:fixkaro_app/features/booking/presentation/service_details_screen.dart';
import 'package:fixkaro_app/features/cart/domain/cart_item.dart';
import 'package:fixkaro_app/features/cart/presentation/review_order_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';

class RecordingAnalyticsService extends AnalyticsService {
  final List<Map<String, dynamic>> events = [];

  @override
  void logEvent(String name, {Map<String, Object>? params}) {
    events.add({'name': name, 'params': params ?? <String, Object>{}});
  }

  List<Map<String, dynamic>> byName(String name) =>
      events.where((e) => e['name'] == name).toList();
}

void _assertNoPii(Map<String, Object> params) {
  const forbiddenKeys = {
    'phone',
    'email',
    'name',
    'fullName',
    'address',
    'token',
    'password',
    'otp',
    'customerName',
    'customerPhone',
  };
  for (final key in params.keys) {
    expect(forbiddenKeys.contains(key), isFalse,
        reason: 'PII key "$key" must not be sent in analytics');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RecordingAnalyticsService recorder;

  const sampleService = PopularService(
    id: 'srv-ac-repair',
    name: 'AC Service & Repair',
    description: 'Deep clean and gas check',
    price: 'Starting ₹499',
    rating: 4.8,
    duration: '60 min',
    categoryId: 'appliances',
  );

  setUpAll(() async {
    await FixKaroStorageService.instance.init();
  });

  setUp(() {
    recorder = RecordingAnalyticsService();
    AnalyticsService.configure(recorder);
    AuthRepository.instance.currentUserNotifier.value = const AuthUser(
      id: 'usr-101',
      phone: '+91 98765 43210',
      role: 'CUSTOMER',
    );
    ProfileRepository.instance.login(
      profile: UserProfile(
        id: 'usr-101',
        name: 'Test Customer',
        email: 'customer@fixkaro.com',
        phone: '+91 98765 43210',
        memberSince: DateTime(2025, 1, 15),
      ),
    );
  });

  testWidgets('HomeScreen logs search event on submit without PII', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    final searchField = find.byType(TextField).first;
    await tester.enterText(searchField, 'plumber');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final hits = recorder.byName('search');
    expect(hits, isNotEmpty);
    expect(hits.last['params'], equals({'query': 'plumber'}));
    _assertNoPii(hits.last['params'] as Map<String, Object>);
  });

  testWidgets('ServiceDetailsScreen logs service_view and add_to_cart without PII',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ServiceDetailsScreen(service: sampleService),
      ),
    );
    await tester.pumpAndSettle();

    final viewHits = recorder.byName('service_view');
    expect(viewHits, hasLength(1));
    expect(viewHits.first['params'], equals({'service_id': 'srv-ac-repair'}));
    _assertNoPii(viewHits.first['params'] as Map<String, Object>);

    await tester.tap(find.text('Add to Cart'));
    await tester.pumpAndSettle();

    final cartHits = recorder.byName('add_to_cart');
    expect(cartHits, hasLength(1));
    expect(cartHits.first['params'], equals({'service_id': 'srv-ac-repair'}));
    _assertNoPii(cartHits.first['params'] as Map<String, Object>);
  });

  testWidgets(
      'ReviewOrderScreen logs checkout_start, booking_created, payment_success without PII',
      (tester) => withServer({'/bookings/quote': <String, Object>{'subtotalPaise': 50000, 'taxPaise': 9000, 'totalPaise': 59000}, '/payments/create-order': <String, Object>{'gatewayOrderId': 'order_t', 'amountPaise': 59000, 'keyId': 'rzp_test_x'}, '/payments/verify': <String, Object>{'status': 'CAPTURED'}, '/api/v1/bookings': <String, Object>{'id': 'bk-t-1', 'bookingReference': 'FK-T-1', 'status': 'CREATED', 'totalPaise': 59000, 'totalRupees': 590}}, () async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final addr = BookingRepository.instance.getAddresses().first;
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewOrderScreen(
          cartItems: [
            CartItem(
              id: 'ci-1',
              service: sampleService,
              selectedOption: 'Standard Service',
              quantity: 1,
              unitPrice: 499,
              addedAt: DateTime(2026, 1, 1),
            ),
          ],
          address: addr,
          date: DateTime.now().add(const Duration(days: 1)),
          timeSlot: '09:00 AM - 11:00 AM',
          recipient: const BookingRecipient(isForSelf: true),
          instructions: const SpecialInstructions(),
          paymentMethod: PaymentMethodType.payOnCompletion,
          initialIsServiceable: true,
          initialQuote: const BookingQuote(
            subtotalPaise: 49900,
            subtotalRupees: 499,
            taxPaise: 0,
            taxRupees: 0,
            discountPaise: 0,
            discountRupees: 0,
            totalPaise: 49900,
            totalRupees: 499,
            items: [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(recorder.byName('checkout_start'), hasLength(1));
    _assertNoPii(recorder.byName('checkout_start').first['params'] as Map<String, Object>);

    final confirmBtn = find.textContaining('Confirm & Book').last;
    await tester.ensureVisible(confirmBtn);
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();

    final createdHits = recorder.byName('booking_created');
    expect(createdHits, hasLength(1));
    final createdParams = createdHits.first['params'] as Map<String, Object>;
    expect((createdParams['booking_id'] as String).isNotEmpty, isTrue);
    _assertNoPii(createdParams);

    final paySuccessHits = recorder.byName('payment_success');
    expect(paySuccessHits, hasLength(1));
    _assertNoPii(paySuccessHits.first['params'] as Map<String, Object>);
  }));

  test('PaymentRepository logs payment_failed on failure without PII', () async {
    final res = await PaymentRepository.instance.processPayment(
      bookingId: 'bk-fail-1',
      method: PaymentMethodType.upi,
      amount: 499,
      forceSimulatedFailure: true,
    );
    expect(res.isSuccess, isFalse);

    final failHits = recorder.byName('payment_failed');
    expect(failHits, hasLength(1));
    expect(failHits.first['params'], equals({'booking_id': 'bk-fail-1'}));
    _assertNoPii(failHits.first['params'] as Map<String, Object>);
  });

  testWidgets('BookingsListView logs booking_cancelled on cancel without PII',
      (tester) => withServer({'/cancel': <String, Object>{'status': 'CANCELLED'}}, () async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final addr = BookingRepository.instance.getAddresses().first;
    final booking = BookingRepository.instance.createBooking(
      service: sampleService,
      address: addr,
      date: DateTime.now().add(const Duration(days: 1)),
      timeSlot: '11:00 AM - 01:00 PM',
      paymentStatus: 'Pending',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BookingsListView()),
      ),
    );
    await tester.pumpAndSettle();

    final cancelBtn = find.text('Cancel').first;
    await tester.ensureVisible(cancelBtn);
    await tester.tap(cancelBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();

    final cancelHits = recorder.byName('booking_cancelled');
    expect(cancelHits, isNotEmpty);
    _assertNoPii(cancelHits.last['params'] as Map<String, Object>);
    expect(
      BookingRepository.instance.bookingsNotifier.value
          .firstWhere((b) => b.id == booking.id)
          .status,
      'Cancelled',
    );
  }));

  testWidgets('RatingReviewDialog logs review_submitted on submit without PII',
      (tester) async {
    final addr = BookingRepository.instance.getAddresses().first;
    final booking = BookingRepository.instance.createBooking(
      service: sampleService,
      address: addr,
      date: DateTime.now().subtract(const Duration(days: 1)),
      timeSlot: '09:00 AM - 11:00 AM',
      paymentStatus: 'Paid Online',
    );

    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = _OkJsonHttpOverrides();
    addTearDown(() => HttpOverrides.global = prevOverrides);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RatingReviewDialog(booking: booking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap 5th star
    final stars = find.byIcon(Icons.star_outline_rounded);
    await tester.tap(stars.last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Submit Review'));
    await tester.pumpAndSettle();

    final reviewHits = recorder.byName('review_submitted');
    expect(reviewHits, hasLength(1));
    expect(reviewHits.first['params'], equals({'booking_id': booking.id}));
    _assertNoPii(reviewHits.first['params'] as Map<String, Object>);
  });
}

class _OkJsonHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _OkJsonHttpClient();
}

class _OkJsonHttpClient implements HttpClient {
  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _OkJsonRequest();

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _OkJsonRequest();

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _OkJsonRequest();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _OkJsonRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _NoOpHeaders();

  @override
  Encoding encoding = utf8;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = false;

  @override
  int contentLength = -1;

  @override
  bool bufferOutput = true;

  @override
  void add(List<int> data) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
  }

  @override
  void write(Object? object) {}

  @override
  Future<HttpClientResponse> close() async => _OkJsonResponse();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NoOpHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _OkJsonResponse extends Stream<List<int>> implements HttpClientResponse {
  final List<int> _bytes = utf8.encode('{"success":true,"data":{}}');

  @override
  int get statusCode => 200;

  @override
  int get contentLength => _bytes.length;

  @override
  HttpHeaders get headers => _NoOpHeaders();

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => 'OK';

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  List<Cookie> get cookies => const [];

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_bytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
