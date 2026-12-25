import 'dart:convert';

import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_backend.dart';

void main() {
  final repository = BookingRepository.instance;

  setUp(() {
    AuthRepository.instance.currentUserNotifier.value = const AuthUser(
      id: 'usr-101',
      phone: '+91 98765 43210',
      role: 'CUSTOMER',
    );
    ProfileRepository.instance.login(
      profile: UserProfile(
        id: 'usr-101',
        name: 'Rishi Kumar',
        email: 'rishi.kumar@fixkaro.com',
        phone: '+91 98765 43210',
        memberSince: DateTime(2025, 1, 15),
      ),
    );
  });

  test('BookingRepository returns addresses, service details and creates bookings', () {
    final addresses = repository.getAddresses();
    expect(addresses.isNotEmpty, isTrue);

    const sampleService = PopularService(
      id: 'tap-pipe',
      name: 'Tap & Pipe Repair',
      description: 'Leak fixes',
      price: 'Starting ₹299',
      rating: 4.8,
      duration: '45 min',
      categoryId: 'plumbing',
    );

    final details = repository.getServiceDetails(sampleService);
    expect(details.includedItems, sampleService.inclusions);
    expect(details.warranty.isNotEmpty, isTrue);

    final initialCount = repository.bookingsNotifier.value.length;

    final booking = repository.createBooking(
      service: sampleService,
      address: addresses.first,
      date: DateTime.now(),
      timeSlot: '09:00 AM - 11:00 AM',
    );

    expect(booking.id.startsWith('FK-'), isTrue);
    expect(booking.service.name, 'Tap & Pipe Repair');
    expect(repository.bookingsNotifier.value.length, initialCount + 1);
  });

  testWidgets('Full Service Booking Flow: Home -> Details -> Address -> Schedule -> Summary -> Confirmation -> Bookings Tab', (WidgetTester tester) async {
    // The address screen only continues for an address confirmed as served: answer that check, and fail
    // every other call the way the test environment always has (400)
    await http.runWithClient(() async {
    // Set a realistic mobile device screen size for testing
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const FixKaroApp());
    await tester.pumpAndSettle();

    // 1. Verify Home Screen loaded & tap Book on the first service
    expect(find.text('Tap & Pipe Repair'), findsOneWidget);
    final bookButton = find.widgetWithText(ElevatedButton, 'Book Now').first;
    await tester.ensureVisible(bookButton);
    await tester.pumpAndSettle();

    await tester.tap(bookButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // 2. Service Details Screen
    expect(find.text('Book Now'), findsAtLeastNWidgets(1));

    await tester.tap(find.widgetWithText(ElevatedButton, 'Book Now').last);
    await tester.pumpAndSettle();

    // 3. Select Address Screen
    expect(find.text('Select Service Address'), findsOneWidget);
    expect(find.text('Your Saved Addresses'), findsOneWidget);
    expect(find.text('Continue to Schedule'), findsOneWidget);

    await tester.tap(find.text('Continue to Schedule'));
    await tester.pumpAndSettle();

    // 4. Select Schedule Screen
    expect(find.text('Select Date & Time'), findsOneWidget);
    expect(find.text('Choose Date'), findsOneWidget);
    expect(find.text('Choose Time Slot'), findsOneWidget);
    expect(find.text('Proceed to Summary'), findsOneWidget);

    await tester.tap(find.text('Proceed to Summary'));
    await tester.pumpAndSettle();

    // 5. Booking Summary Screen
    expect(find.text('Booking Summary'), findsOneWidget);
    expect(find.text('Price Breakdown'), findsOneWidget);
    expect(find.text('Confirm Booking'), findsOneWidget);

    await tester.tap(find.text('Confirm Booking'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    // 6. Booking Confirmation Screen
    expect(find.text('Booking Confirmed!'), findsOneWidget);
    expect(find.text('Back to Home'), findsOneWidget);

    await tester.tap(find.text('Back to Home'));
    await tester.pumpAndSettle();

    // 7. Verify back on Home screen and check Bookings tab
    expect(find.text('FixKaro'), findsOneWidget);

    // Switch to Bookings tab
    await tester.tap(find.byIcon(Icons.receipt_long_rounded));
    await tester.pumpAndSettle();

    // Check that the booked service appears in the Bookings tab
    expect(find.text('Tap & Pipe Repair'), findsWidgets);
    expect(find.text('Confirmed'), findsWidgets);
    }, () => MockClient((req) async => req.url.path.endsWith('/service-areas/check-eligibility')
        ? http.Response(jsonEncode({'success': true, 'data': {'serviceAvailable': true}}), 200, headers: {'content-type': 'application/json'})
        // The server prices the job, then accepts the booking (pay after the job); a failed create never shows 'Booking Confirmed!'
        : req.url.path.endsWith('/bookings/quote')
            ? http.Response(jsonEncode({'success': true, 'data': FakeBackend.quoteFor(29900)}), 200, headers: {'content-type': 'application/json'})
        : req.method == 'POST' && req.url.path == '/api/v1/bookings'
            ? http.Response(jsonEncode({'success': true, 'data': {'id': 'bk-flow-1', 'bookingReference': 'FK-FLOW-1', 'status': 'CONFIRMED', 'totalPaise': 59900, 'totalRupees': 599}}), 201, headers: {'content-type': 'application/json'})
            : http.Response('{"success":false}', 400, headers: {'content-type': 'application/json'})));
  });
}
