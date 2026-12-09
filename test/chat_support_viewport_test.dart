import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_chat_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_support_modal.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

void main() {
  final testBooking = BookingModel(
    id: 'BK-CHAT-TEST-001',
    service: const PopularService(
      id: 'pipe-fix-1',
      name: 'Bathroom Leakage & Pipe Fix',
      categoryId: 'plumbing',
      price: '₹399',
      rating: 4.9,
      duration: '45 mins',
      description: 'Complete pipe joint leak fix.',
    ),
    address: const UserAddress(
      id: 'addr-chat-1',
      title: 'Home',
      street: '42 Orchid Park',
      area: 'HSR Layout',
      city: 'Bengaluru',
      pincode: '560102',
    ),
    date: DateTime.now(),
    timeSlot: '02:00 PM - 04:00 PM',
    basePrice: 399.0,
    serviceFee: 49.0,
    tax: 44.82,
    totalPrice: 492.82,
    status: 'In Progress',
    paymentStatus: 'Paid Online',
    createdAt: DateTime.now(),
    assignedProfessional: const AssignedProfessional(
      id: 'pro-99',
      name: 'Ramesh Sharma',
      phone: '+91 98765 43210',
      rating: 4.9,
      completedJobs: 142,
    ),
  );

  testWidgets('CustomerWebChatView renders at 1280px desktop without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebChatView(booking: testBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ramesh Sharma'), findsOneWidget);
    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.text('Please message when you arrive'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebChatView renders at 320px ultra-narrow mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerWebChatView(booking: testBooking),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ramesh Sharma'), findsOneWidget);
    expect(find.text('No messages yet'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebSupportModal renders at 1280px desktop without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 580,
              height: 700,
              child: CustomerWebSupportModal(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Help & Customer Support'), findsOneWidget);
    expect(find.text('Help FAQs'), findsOneWidget);
    expect(find.text('Raise Ticket'), findsOneWidget);
    expect(find.text('My Tickets'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('CustomerWebSupportModal renders at 320px mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerWebSupportModal(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Help & Customer Support'), findsOneWidget);
    expect(find.text('Help FAQs'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
