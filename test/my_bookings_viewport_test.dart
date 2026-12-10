import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_my_bookings_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';

void main() {
  setUp(() {
    ProfileRepository.instance.isLoggedInNotifier.value = true;
    final testService = const PopularService(
      id: 'plumbing-tap-fix',
      name: 'Tap & Mixer Repair',
      categoryId: 'plumber',
      price: '₹199',
      rating: 4.8,
      duration: '30 mins',
      description: 'Fix leaking taps and washbasin mixers.',
    );
    final testAddress = const UserAddress(
      id: 'addr-viewport-test',
      title: 'Home',
      street: '10 Downing St, Suite 400',
      area: 'Westminster',
      city: 'Delhi',
      pincode: '110070',
    );

    final booking1 = BookingRepository.instance.createBooking(
      service: testService,
      address: testAddress,
      date: DateTime.now().add(const Duration(days: 1)),
      timeSlot: '10:00 AM - 12:00 PM',
    );

    final booking2 = BookingRepository.instance.createBooking(
      service: testService,
      address: testAddress,
      date: DateTime.now().subtract(const Duration(days: 2)),
      timeSlot: '02:00 PM - 04:00 PM',
    ).copyWith(
      status: BookingStatus.serviceCompleted.displayName,
      paymentStatus: 'Paid Online',
    );

    BookingRepository.instance.bookingsNotifier.value = [booking1, booking2];
  });

  testWidgets('CustomerWebMyBookingsView renders at 1280px desktop without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerWebMyBookingsView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My Service Bookings'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Active'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Completed'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebMyBookingsView renders at 768px tablet without overflow', (tester) async {
    tester.view.physicalSize = const Size(768, 1024);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerWebMyBookingsView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My Service Bookings'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebMyBookingsView renders at 320px ultra-narrow mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerWebMyBookingsView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My Service Bookings'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
