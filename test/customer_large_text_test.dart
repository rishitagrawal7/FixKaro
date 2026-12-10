import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_confirmation_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/safety_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/service_details_screen.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/cart/presentation/cart_screen.dart';
import 'package:fixkaro_app/features/cart/presentation/checkout_screen.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_catalog.dart';

/// The main customer screens on a small phone, with the system font enlarged.
void main() {
  final list = (jsonDecode(File('test/fixtures/customer/bookings.json').readAsStringSync()) as Map)['data'] as List;
  final booking = BookingModel.fromJson(Map<String, dynamic>.from(list.first as Map));

  // The test font draws every letter as a wide square; measure with the real one
  setUpAll(() async {
    final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final loader = FontLoader('Roboto');
    for (final file in Directory(fonts).listSync().whereType<File>()) {
      if (RegExp(r'roboto-(regular|medium|bold)\.ttf$').hasMatch(file.path.toLowerCase())) {
        loader.addFont(file.readAsBytes().then(ByteData.sublistView));
      }
    }
    await loader.load();
  });

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'service details': () => ServiceDetailsScreen(service: testServices.first),
    'cart': () => const CartScreen(),
    'checkout': () => const CheckoutScreen(),
    'summary': () => BookingSummaryScreen(
          service: testServices.first,
          address: booking.address,
          date: DateTime(2030, 1, 15),
          timeSlot: '09:00 AM - 11:00 AM',
        ),
    'confirmation': () => BookingConfirmationScreen(booking: booking),
    'bookings': () => const Scaffold(body: BookingsListView()),
    'tracking': () => ActiveBookingTrackingScreen(bookingId: booking.id),
    'safety': () => Scaffold(body: SafetySheet(bookingId: booking.id)),
  };

  for (final scale in [1.0, 1.3]) {
    for (final MapEntry(key: name, value: build) in screens.entries) {
      testWidgets('$name fits 360px at ${scale}x text', (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        ProfileRepository.instance.isLoggedInNotifier.value = true;
        BookingRepository.instance.bookingsNotifier.value = [booking];
        CartRepository.instance.clearCart();
        CartRepository.instance.addToCart(testServices.first);

        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: build(),
        ));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
