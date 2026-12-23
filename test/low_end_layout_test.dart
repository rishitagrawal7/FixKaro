import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/service_details_screen.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/cart/presentation/cart_screen.dart';
import 'package:fixkaro_app/features/cart/presentation/checkout_screen.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_notifications_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_catalog.dart';

/// The ten busiest screens on a 360x640 phone (a common low-end size) with the system font enlarged.
/// A layout overflow shows as an exception, so the test fails on any clipped text or button.
void main() {
  FixKaroLocalization.addStrings(workerStrings);
  final list = (jsonDecode(File('test/fixtures/customer/bookings.json').readAsStringSync()) as Map)['data'] as List;
  final booking = BookingModel.fromJson(Map<String, dynamic>.from(list.first as Map));
  final job = WorkerTask.fromBackendJson({
    'id': 'job-low-end',
    'bookingReference': 'FK-2026-000123',
    'status': 'WORKER_EN_ROUTE',
    'scheduledStartTime': '2030-01-15T04:30:00Z',
    'clientName': 'Ramesh',
    'estimatedEarningsPaise': 45000,
    'address': {'houseFlat': 'Flat 12, Shanti Apartments', 'streetArea': 'Sector 21, Dwarka', 'city': 'New Delhi', 'pincode': '110075'},
    'items': [
      {'title': 'AC servicing (split, deep clean with jet pump)', 'category': 'Appliance repair', 'quantity': 1, 'unitPricePaise': 59900},
    ],
  });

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
    'customer home': () => const HomeScreen(),
    'service details': () => ServiceDetailsScreen(service: testServices.first),
    'cart': () => const CartScreen(),
    'checkout': () => const CheckoutScreen(),
    'bookings': () => const Scaffold(body: BookingsListView()),
    'tracking': () => ActiveBookingTrackingScreen(bookingId: booking.id),
    'worker job feed': () => const Scaffold(body: WorkerTasksView()),
    'worker job details': () => WorkerTaskDetailsScreen(taskId: job.id),
    'worker earnings': () => const Scaffold(body: WorkerEarningsView()),
    'worker notifications': () => const Scaffold(body: WorkerNotificationsView()),
  };

  for (final scale in [1.3, 1.5]) {
    for (final MapEntry(key: name, value: build) in screens.entries) {
      testWidgets('$name fits 360x640 at ${scale}x text', (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        ProfileRepository.instance.isLoggedInNotifier.value = true;
        BookingRepository.instance.bookingsNotifier.value = [booking];
        CartRepository.instance.clearCart();
        CartRepository.instance.addToCart(testServices.first);
        WorkerRepository.instance.tasksNotifier.value = [job];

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
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
