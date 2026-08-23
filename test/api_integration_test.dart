import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/payment_repository.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FixKaroStorageService storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = FixKaroStorageService.instance;
    await storage.init();
    await storage.clearAuthSession();
  });

  group('Step 4 - Centralized API Client & Network Configuration Tests', () {
    test('ApiClient generates x-request-id and attaches Bearer token when available', () async {
      await storage.saveAuthTokens(
        accessToken: 'test-access-jwt-token',
        refreshToken: 'test-refresh-token',
      );

      String? capturedRequestId;
      String? capturedAuthHeader;

      final mockHttp = MockClient((request) async {
        capturedRequestId = request.headers['x-request-id'];
        capturedAuthHeader = request.headers['Authorization'];
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'status': 'ok'}
          }),
          200,
        );
      });

      final client = ApiClient(httpClient: mockHttp, storage: storage);
      final result = await client.get('http://localhost:3000/api/v1/categories');

      expect(result, equals({'status': 'ok'}));
      expect(capturedRequestId, startsWith('req-flt-'));
      expect(capturedAuthHeader, equals('Bearer test-access-jwt-token'));
    });

    test('ApiClient correctly maps HTTP 400/404/500 structured backend errors to ApiException', () async {
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'error': {
              'code': 'INVALID_INPUT',
              'message': 'Service ID is required',
              'requestId': 'req-backend-123'
            }
          }),
          400,
        );
      });

      final client = ApiClient(httpClient: mockHttp, storage: storage);

      expect(
        () => client.get('http://localhost:3000/api/v1/services/invalid-id'),
        throwsA(predicate((e) =>
            e is ApiException &&
            e.code == 'INVALID_INPUT' &&
            e.statusCode == 400 &&
            e.message == 'Service ID is required' &&
            e.requestId == 'req-backend-123')),
      );
    });

    test('ApiClient handles automatic token refresh on 401 response', () async {
      await storage.saveAuthTokens(
        accessToken: 'expired-access-token',
        refreshToken: 'valid-refresh-token',
      );

      int requestCount = 0;
      final mockHttp = MockClient((request) async {
        requestCount++;
        if (request.url.path.contains('/auth/refresh')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'accessToken': 'new-fresh-access-token',
                'refreshToken': 'new-fresh-refresh-token',
              }
            }),
            200,
          );
        }
        if (requestCount == 1) {
          return http.Response(
            jsonEncode({
              'success': false,
              'error': {'code': 'UNAUTHORIZED', 'message': 'Token expired'}
            }),
            401,
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'data': 'protected-data'}
          }),
          200,
        );
      });

      final client = ApiClient(httpClient: mockHttp, storage: storage);
      final result = await client.get('http://localhost:3000/api/v1/bookings');

      expect(result, equals({'data': 'protected-data'}));
      expect(storage.getAccessToken(), equals('new-fresh-access-token'));
      expect(storage.getRefreshToken(), equals('new-fresh-refresh-token'));
    });
  });

  group('Step 4 - Authentication Integration Tests', () {
    test('AuthRepository requestOtp and verifyOtp flow persists session', () async {
      final mockHttp = MockClient((request) async {
        if (request.url.path.contains('/auth/request-otp')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'message': 'OTP sent successfully', 'expiresInSeconds': 600}
            }),
            200,
          );
        }
        if (request.url.path.contains('/auth/verify-otp')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'user': {'id': 'usr-101', 'phone': '+919876543210', 'role': 'CUSTOMER'},
                'tokens': {
                  'accessToken': 'jwt-access-abc',
                  'refreshToken': 'refresh-token-xyz',
                  'tokenType': 'Bearer',
                  'expiresInSeconds': 900
                }
              }
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final authRepo = AuthRepository(apiClient: apiClient, storage: storage);

      final reqResult = await authRepo.requestOtp('+919876543210');
      expect(reqResult['message'], equals('OTP sent successfully'));

      final user = await authRepo.verifyOtp('+919876543210', '123456');
      expect(user.id, equals('usr-101'));
      expect(user.phone, equals('+919876543210'));
      expect(storage.getAccessToken(), equals('jwt-access-abc'));
      expect(storage.getRefreshToken(), equals('refresh-token-xyz'));
      expect(authRepo.isAuthenticated, isTrue);

      await authRepo.logout();
      expect(storage.getAccessToken(), isNull);
      expect(authRepo.isAuthenticated, isFalse);
    });
  });

  group('Step 4 - Catalog & Service Area Integration Tests', () {
    test('HomeRepository fetches categories and services from backend', () async {
      final mockHttp = MockClient((request) async {
        if (request.url.path.contains('/categories')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {'id': 'cat-plumbing', 'name': 'Plumbing Services', 'iconUrl': '💧', 'slug': 'plumbing'}
              ]
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path.contains('/services')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 'srv-tap-1',
                  'categoryId': 'cat-plumbing',
                  'title': 'Tap Leaking Fix',
                  'description': 'Quick fix for tap leaks',
                  'basePricePaise': 29900,
                  'basePriceRupees': 299.00,
                  'taxRatePercent': 18.0,
                  'durationMinutes': 45
                }
              ]
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final homeRepo = const HomeRepository();

      final categories = await homeRepo.fetchCategoriesFromApi(apiClient: apiClient);
      expect(categories.length, equals(1));
      expect(categories.first.name, equals('Plumbing Services'));

      final services = await homeRepo.fetchServicesFromApi(categoryId: 'cat-plumbing', apiClient: apiClient);
      expect(services.length, equals(1));
      expect(services.first.name, equals('Tap Leaking Fix'));
      expect(services.first.price, equals('Starting ₹299.0'));
    });

    test('HomeRepository checks service area pincode availability', () async {
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'pincode': '110001', 'cityName': 'Delhi', 'isServiceable': true}
          }),
          200,
        );
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final homeRepo = const HomeRepository();
      final result = await homeRepo.checkServiceArea('110001', apiClient: apiClient);

      expect(result['isServiceable'], isTrue);
      expect(result['cityName'], equals('Delhi'));
    });
  });

  group('Step 4 - Authoritative Pricing Quote & Booking Flow Tests', () {
    test('BookingQuote parses backend authoritative pricing breakdown', () async {
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'subtotalPaise': 59900,
              'subtotalRupees': 599.00,
              'taxPaise': 10782,
              'taxRupees': 107.82,
              'discountPaise': 0,
              'discountRupees': 0.0,
              'totalPaise': 70682,
              'totalRupees': 706.82,
              'items': [
                {'serviceId': 'srv-ac-1', 'quantity': 1, 'unitPricePaise': 59900}
              ]
            }
          }),
          200,
        );
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final quote = await BookingRepository.instance.fetchBookingQuoteFromApi(
        items: [
          {'serviceId': '550e8400-e29b-41d4-a716-446655440020', 'quantity': 1}
        ],
        addressId: '550e8400-e29b-41d4-a716-446655440010',
        apiClient: apiClient,
      );

      expect(quote.subtotalPaise, equals(59900));
      expect(quote.taxPaise, equals(10782));
      expect(quote.totalPaise, equals(70682));
      expect(quote.totalRupees, equals(706.82));
    });

    test('BookingQuote throws ApiException when backend quote is unavailable (No local price fallback)', () async {
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'error': {
              'code': 'SERVICE_NOT_FOUND',
              'message': 'Service not available for quote',
              'requestId': 'req-err-999'
            }
          }),
          400,
        );
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);

      expect(
        () => BookingRepository.instance.fetchBookingQuoteFromApi(
          items: [
            {'serviceId': 'invalid-uuid', 'quantity': 1}
          ],
          addressId: 'valid-addr-id',
          apiClient: apiClient,
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('createBookingFromApi sends allowed fields and returns created booking state', () async {
      final mockHttp = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body.containsKey('totalPrice'), isFalse);
        expect(body.containsKey('subtotal'), isFalse);
        expect(body['items'], isNotNull);

        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 'bkg-created-101',
              'bookingReference': 'FXK-2026-987654',
              'status': 'CREATED',
              'totalPaise': 70682,
              'totalRupees': 706.82
            }
          }),
          201,
        );
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final booking = await BookingRepository.instance.createBookingFromApi(
        items: [
          {'serviceId': '550e8400-e29b-41d4-a716-446655440020', 'quantity': 1}
        ],
        addressId: '550e8400-e29b-41d4-a716-446655440010',
        scheduledStartTime: DateTime(2026, 8, 20, 10, 0),
        apiClient: apiClient,
      );

      expect(booking['id'], equals('bkg-created-101'));
      expect(booking['bookingReference'], equals('FXK-2026-987654'));
      expect(booking['status'], equals('CREATED'));
      expect(booking['totalRupees'], equals(706.82));
    });
  });

  group('Step 4 - Razorpay Order & Payment Flow Security Tests', () {
    test('createRazorpayOrder calls backend order API and returns client-safe fields without secrets', () async {
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'bookingId': 'bkg-created-101',
              'gatewayOrderId': 'order_rzp_888',
              'keyId': 'rzp_test_public_key',
              'amountPaise': 70682,
              'currency': 'INR'
            }
          }),
          200,
        );
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final orderData = await PaymentRepository.instance.createRazorpayOrder(
        bookingId: 'bkg-created-101',
        apiClient: apiClient,
      );

      expect(orderData['gatewayOrderId'], equals('order_rzp_888'));
      expect(orderData['keyId'], equals('rzp_test_public_key'));
      expect(orderData['amountPaise'], equals(70682));
      expect(orderData.containsKey('keySecret'), isFalse);
      expect(orderData.containsKey('webhookSecret'), isFalse);
    });

    test('AuthRepository handles invalid or expired OTP error from backend', () async {
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'error': {
              'code': 'OTP_EXPIRED_OR_INVALID',
              'message': 'OTP has expired or is invalid. Please request a new OTP.',
              'requestId': 'req-otp-fail'
            }
          }),
          400,
        );
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final authRepo = AuthRepository(apiClient: apiClient, storage: storage);

      expect(
        () => authRepo.verifyOtp('+919876543210', '000000'),
        throwsA(predicate((e) =>
            e is ApiException &&
            e.code == 'OTP_EXPIRED_OR_INVALID' &&
            e.statusCode == 400)),
      );
    });

    test('HomeRepository handles empty catalog response and null optional fields safely', () async {
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {
                'id': 'srv-partial-1',
                'title': 'Minimal Service',
                'description': null,
                'basePriceRupees': null
              }
            ]
          }),
          200,
        );
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final homeRepo = const HomeRepository();
      final services = await homeRepo.fetchServicesFromApi(apiClient: apiClient);

      expect(services.length, equals(1));
      expect(services.first.name, equals('Minimal Service'));
      expect(services.first.description, equals(''));
      expect(services.first.price, equals('Starting ₹0'));
    });

    test('PaymentRepository refreshes authoritative booking status from backend after payment flow', () async {
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 'bkg-created-101',
              'bookingReference': 'FXK-2026-987654',
              'status': 'CONFIRMED',
              'totalPaise': 70682,
              'totalRupees': 706.82
            }
          }),
          200,
        );
      });

      final apiClient = ApiClient(httpClient: mockHttp, storage: storage);
      final bookingData = await PaymentRepository.instance.refreshBookingStatus(
        bookingId: 'bkg-created-101',
        apiClient: apiClient,
      );

      expect(bookingData['id'], equals('bkg-created-101'));
      expect(bookingData['status'], equals('CONFIRMED'));
    });
  });
}
