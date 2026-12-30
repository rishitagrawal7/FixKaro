import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_rating_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

void main() {
  final testBooking = BookingModel(
    id: 'BK-RATE-TEST-001',
    service: const PopularService(
      id: 'pipe-fix-1',
      name: 'Bathroom Leakage & Pipe Fix',
      categoryId: 'plumbing',
      price: '₹399',
      rating: 4.9,
      duration: '45 mins',
      description: 'Complete pipe joint leak fix and pressure test.',
    ),
    address: const UserAddress(
      id: 'addr-rate-1',
      title: 'Home',
      street: '42 Orchid Park',
      area: 'HSR Layout',
      city: 'Bengaluru',
      pincode: '560102',
    ),
    date: DateTime.now().subtract(const Duration(days: 1)),
    timeSlot: '02:00 PM - 04:00 PM',
    basePrice: 399.0,
    discountAmount: 0.0,
    serviceFee: 49.0,
    tax: 44.82,
    totalPrice: 492.82,
    status: 'Completed',
    paymentStatus: 'Paid Online',
    createdAt: DateTime.now().subtract(const Duration(days: 1)),
    assignedProfessional: const AssignedProfessional(
      id: 'pro-99',
      name: 'Ramesh Sharma',
      phone: '+91 98765 43210',
      rating: 4.9,
      completedJobs: 142,
    ),
  );

  testWidgets('CustomerWebRatingView renders at 1280px desktop without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebRatingView(booking: testBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rate Your Service'), findsOneWidget);
    expect(find.text('Bathroom Leakage & Pipe Fix'), findsOneWidget);
    expect(find.text('Professional: Ramesh Sharma'), findsOneWidget);
    expect(find.text('Submit Rating & Review'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebRatingView renders at 768px tablet without overflow', (tester) async {
    tester.view.physicalSize = const Size(768, 1024);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebRatingView(booking: testBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rate Your Service'), findsOneWidget);
    expect(find.text('What went well?'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebRatingView renders at 320px ultra-narrow mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebRatingView(booking: testBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rate Your Service'), findsOneWidget);
    expect(find.text('Submit Rating & Review'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
