import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_payment_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

void main() {
  // The gateway page exists only while online payments are on
  setUp(() => FeatureFlagService.instance.setForTesting({'online_payments_enabled': true}));
  tearDown(() => FeatureFlagService.instance.setForTesting({}));
  final unpaidBooking = BookingModel(
    id: 'BK-TEST-PAY-001',
    service: const PopularService(
      id: 'fan-motor-fix',
      name: 'Ceiling Fan Motor Fix',
      categoryId: 'electrician',
      price: '₹349',
      rating: 4.8,
      duration: '45 mins',
      description: 'Repair and motor coil replacement.',
    ),
    address: const UserAddress(
      id: 'addr-pay-1',
      title: 'Home',
      street: '124, Lotus Tower, Outer Ring Rd',
      area: 'Bellandur',
      city: 'Bengaluru',
      pincode: '560103',
    ),
    date: DateTime.now().add(const Duration(days: 1)),
    timeSlot: '11:00 AM - 01:00 PM',
    basePrice: 349.0,
    discountAmount: 50.0,
    serviceFee: 49.0,
    tax: 44.82,
    totalPrice: 392.82,
    status: 'Confirmed',
    paymentStatus: 'Pending',
    createdAt: DateTime.now(),
  );

  final paidBooking = unpaidBooking.copyWith(
    paymentStatus: 'Paid Online',
  );

  testWidgets('CustomerWebPaymentView renders unpaid checkout at 1280px desktop without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebPaymentView(booking: unpaidBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Review and pay'), findsOneWidget);
    expect(find.text('Cost Breakdown'), findsOneWidget);
    expect(find.text('Select Payment Method'), findsOneWidget);
    expect(find.text('Scan & Pay with UPI QR (Desktop)'), findsNothing);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebPaymentView renders unpaid checkout at 768px tablet without overflow', (tester) async {
    tester.view.physicalSize = const Size(768, 1024);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebPaymentView(booking: unpaidBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Review and pay'), findsOneWidget);
    expect(find.text('Cost Breakdown'), findsOneWidget);
    final error = tester.takeException();
    if (error is FlutterError) {
      debugPrint('OVERFLOW ERROR (unpaid): ${error.toStringDeep()}');
    }
    expect(error, isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebPaymentView renders unpaid checkout at 320px mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebPaymentView(booking: unpaidBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Review and pay'), findsOneWidget);
    expect(find.text('Cost Breakdown'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebPaymentView renders paid receipt at 320px mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebPaymentView(booking: paidBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payment Receipt'), findsOneWidget);
    expect(find.text('PAID'), findsOneWidget);
    expect(find.text('Back to My Bookings'), findsOneWidget);
    expect(find.text('View receipt'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
