import 'dart:convert';

import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/network/change_guard.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/widgets/session_ended.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';
import 'support/test_catalog.dart';

String jwt(String sub) => 'h.${base64Url.encode(utf8.encode('{"sub":"$sub"}'))}.s';

/// An ended session is not a logout: the cart and the booking key wait for the same person.
void main() {
  final backend = FakeBackend();
  final storage = FixKaroStorageService.instance;
  final cart = CartRepository.instance;
  final profile = ProfileRepository.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // Without this the keystore plugin never answers inside testWidgets
    FlutterSecureStorage.setMockInitialValues({});
    await storage.init();
    backend.reset();
    ChangeGuard.reset();
    AuthRepository.instance.currentUserNotifier.value = null;
    profile.logout();
    cart.clearCart();
    FixKaroStorageService.debugSharedTabs = null;
  });

  /// Awaiting a request inside testWidgets needs the clock pumped, or it never answers.
  Future<T> pumped<T>(WidgetTester tester, Future<T> work) async {
    var done = false;
    final watched = work.whenComplete(() => done = true);
    for (var i = 0; i < 50 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(done, isTrue, reason: 'the call finishes');
    return watched;
  }

  Future<void> signIn(WidgetTester tester, String user) async {
    await storage.saveAuthTokens(accessToken: jwt(user), refreshToken: 'r-$user');
    AuthRepository.instance.currentUserNotifier.value = AuthUser(id: user, phone: '+91 90000 00001', role: 'CUSTOMER');
    await pumped(tester, profile.onLoginSuccess('+91 90000 00001'));
  }

  Future<void> endSession(WidgetTester tester) async {
    ApiClient.sessionExpired.value++;
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('expiry then re-login keeps the cart and the checkout key', (tester) => backend.run(() async {
        await signIn(tester, 'u1');
        expect(cart.addToCart(testServices.first), isTrue);
        final key = cart.checkoutKeyFor('same checkout');

        await endSession(tester);
        expect(profile.isLoggedInNotifier.value, isFalse);
        await signIn(tester, 'u1');

        expect(cart.items, hasLength(1));
        expect(cart.checkoutKeyFor('same checkout'), key);
      }));

  testWidgets('another person signing in starts with an empty cart and a new key', (tester) => backend.run(() async {
        await signIn(tester, 'u1');
        cart.addToCart(testServices.first);
        final key = cart.checkoutKeyFor('same checkout');

        await endSession(tester);
        await signIn(tester, 'u2');

        expect(cart.items, isEmpty);
        expect(cart.checkoutKeyFor('same checkout'), isNot(key));
      }));

  testWidgets('logging out clears the cart and the key', (tester) => backend.run(() async {
        await signIn(tester, 'u1');
        cart.addToCart(testServices.first);
        final key = cart.checkoutKeyFor('same checkout');

        await pumped(tester, AuthRepository.instance.logout());

        expect(cart.items, isEmpty);
        expect(cart.checkoutKeyFor('same checkout'), isNot(key));
      }));

  testWidgets('a second web tab keeps its cart when this tab is put out', (tester) => backend.run(() async {
        FixKaroStorageService.debugSharedTabs = true;
        addTearDown(() => FixKaroStorageService.debugSharedTabs = null);
        await signIn(tester, 'u1');
        cart.addToCart(testServices.first);
        final stored = storage.getJsonList('fixkaro_customer_cart');

        // The other tab signs someone else in: the shared storage now holds their token
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(FixKaroStorageService.keyAccessToken, jwt('u2'));
        expect(await storage.reloadAuthTokens(), isFalse);
        await endSession(tester);

        expect(storage.getJsonList('fixkaro_customer_cart'), hasLength(stored!.length));
      }));

  testWidgets('a booking whose answer was lost keeps its key after the screen is closed', (tester) => backend.run(() async {
        tester.view.physicalSize = const Size(1200, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await signIn(tester, 'u1');
        BookingRepository.instance.bookingsNotifier.value = [];
        const address = UserAddress(id: addressId, title: 'Home', street: '1 Main Road', area: 'Lashkar', city: 'Gwalior', pincode: '474001');
        final when = DateTime.now().add(const Duration(days: 2));

        Future<void> confirm() async {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(MaterialApp(
            key: UniqueKey(),
            home: BookingSummaryScreen(
              service: testServices.first,
              address: address,
              date: DateTime(when.year, when.month, when.day),
              timeSlot: '09:00 AM - 11:00 AM',
            ),
          ));
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 150));
          }
          await tester.ensureVisible(find.text('Confirm Booking'));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(find.text('Confirm Booking'));
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 150));
          }
        }

        backend.lost.add('/bookings');
        await confirm();
        await endSession(tester);
        backend.lost.clear();
        await signIn(tester, 'u1');
        await confirm();

        final keys = backend.keys['POST /bookings']!;
        expect(keys, hasLength(2));
        expect(keys[1], keys[0]);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle(const Duration(seconds: 1));
      }));

  testWidgets('after an unanswered booking, a changed one asks to check My Bookings first', (tester) => backend.run(() async {
        await signIn(tester, 'u1');
        Future<Object?> book(String key, {String? notes}) async {
          Object? error;
          await pumped(tester, BookingRepository.instance.createBookingFromApi(
            items: [
              {'serviceId': testServices.first.id, 'quantity': 1},
            ],
            addressId: addressId,
            scheduledStartTime: DateTime.now().add(const Duration(days: 2)),
            idempotencyKey: key,
            notes: notes,
          ).then((_) {}, onError: (Object e) {
            error = e;
          }));
          return error;
        }

        int posts() => backend.calls.where((c) => c == 'POST /bookings').length;

        backend.lost.add('/bookings');
        expect(await book('first'), isA<ApiException>());
        backend.lost.clear();
        cart.clearCart(); // emptying the cart must not forget it

        final asked = await book('second', notes: 'other gate');
        expect((asked as ApiException).code, BookingRepository.bookingMayExistCode);
        expect(posts(), 1);
        expect(await book('second', notes: 'other gate'), isNull);
        expect(posts(), 2);

        // A retry that is refused says nothing about the lost send
        backend.lost.add('/bookings');
        await book('fourth');
        backend.lost.clear();
        backend.sessionRefused = null;
        final refused = ApiClient(httpClient: MockClient((request) async =>
            http.Response('{"success":false,"error":{"code":"RATE_LIMITED","message":"x"}}', 429, headers: {'content-type': 'application/json'})));
        await pumped(tester, BookingRepository.instance.createBookingFromApi(
          items: [
            {'serviceId': testServices.first.id, 'quantity': 1},
          ],
          addressId: addressId,
          scheduledStartTime: DateTime.now().add(const Duration(days: 2)),
          idempotencyKey: 'fourth',
          apiClient: refused,
        ).then((_) {}, onError: (Object e) {}));
        expect((await book('fifth') as ApiException).code, BookingRepository.bookingMayExistCode);

        // A retry with the same key is never held back
        backend.lost.add('/bookings');
        await book('third');
        backend.lost.clear();
        expect(await book('third'), isNull);
      }));

  testWidgets('the first-run intro and the session-ended screen both work', (tester) => backend.run(() async {
        await signIn(tester, 'u1');
        SessionEnded.watch(FixKaroApp.navigatorKey);
        await tester.pumpWidget(const FixKaroApp(showIntro: true));
        await tester.pump();
        await tester.tap(find.byKey(const Key('intro_skip')));
        await tester.pump(const Duration(milliseconds: 500));

        await endSession(tester);
        expect(find.byKey(const Key('session_ended_dialog')), findsOneWidget);
        await tester.tap(find.byKey(const Key('session_ended_ok')));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle(const Duration(seconds: 1));
      }));

  testWidgets('a network blip on a 401 does not sign the admin out', (tester) => backend.run(() async {
        tester.view.physicalSize = const Size(1400, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final report = FlutterError.onError!;
        FlutterError.onError = (d) => d.exceptionAsString().contains('overflowed') ? null : report(d);
        addTearDown(() => FlutterError.onError = report);
        final admin = AdminRepository.instance;
        await storage.saveAuthTokens(accessToken: jwt('a1'), refreshToken: 'r-a1');
        admin.currentAdminNotifier.value = AdminUser.fromJson({'id': 'a1', 'name': 'A', 'role': 'ADMIN', 'token': jwt('a1')});
        admin.isAuthenticatedNotifier.value = true;
        await tester.pumpWidget(const MaterialApp(home: AdminShell()));
        await tester.pump(const Duration(milliseconds: 500));

        // The token is refused and the refresh call gets no answer
        final api = ApiClient(httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/auth/refresh')) throw http.ClientException('Connection reset by peer');
          return http.Response('{"success":false,"error":{"code":"UNAUTHORIZED","message":"x"}}', 401, headers: {'content-type': 'application/json'});
        }));
        Object? error;
        await pumped(tester, api.get('${ApiConfig.baseUrl}/api/v1/admin/payments').then((_) {}, onError: (Object e) {
          error = e;
        }));
        expect(error, isA<ApiException>());
        AdminMoneyHubRepository.instance.checkSessionExpiry(error!); // what every admin screen repository does
        await tester.pump(const Duration(milliseconds: 500));

        expect(admin.isAuthenticatedNotifier.value, isTrue);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle(const Duration(seconds: 1));
      }));
}
