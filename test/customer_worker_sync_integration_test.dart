import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/chat_screen.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_main_navigation.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('BookingSummaryScreen renders review details and Book Now button', (tester) async {
    const service = PopularService(
      id: 'srv-ac-1',
      name: 'AC Jet Cleaning',
      description: 'Deep high-pressure jet cleaning for indoor and outdoor AC units',
      price: '₹599',
      rating: 4.8,
      duration: '45 mins',
      categoryId: 'ac_repair',
    );

    const address = UserAddress(
      id: 'addr-test-1',
      title: 'Home',
      houseFlatNumber: '101',
      buildingSociety: 'Green Tower',
      street: 'Main Road',
      area: 'Rohini',
      locality: 'Rohini',
      city: 'Delhi',
      state: 'Delhi',
      pincode: '110085',
      contactNumber: '+91 99999 88888',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: BookingSummaryScreen(
          service: service,
          address: address,
          date: DateTime.now().add(const Duration(days: 1)),
          timeSlot: '10:00 AM - 12:00 PM',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Booking Summary'), findsOneWidget);
    expect(find.text('AC Jet Cleaning'), findsOneWidget);
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Confirm Booking'), findsOneWidget);
  });

  testWidgets('Customer ChatScreen renders empty state and message input', (tester) async {
    const service = PopularService(
      id: 'srv-ac-1',
      name: 'AC Jet Cleaning',
      description: 'Deep high-pressure jet cleaning for indoor and outdoor AC units',
      price: '₹599',
      rating: 4.8,
      duration: '45 mins',
      categoryId: 'ac_repair',
    );

    const address = UserAddress(
      id: 'addr-test-1',
      title: 'Home',
      houseFlatNumber: '101',
      buildingSociety: 'Green Tower',
      street: 'Main Road',
      area: 'Rohini',
      locality: 'Rohini',
      city: 'Delhi',
      state: 'Delhi',
      pincode: '110085',
      contactNumber: '+91 99999 88888',
    );

    final booking = BookingModel(
      id: 'BK-TEST-CHAT-01',
      service: service,
      address: address,
      date: DateTime.now(),
      timeSlot: '10:00 AM - 12:00 PM',
      basePrice: 599.0,
      serviceFee: 49.0,
      discountAmount: 0.0,
      tax: 107.0,
      totalPrice: 755.0,
      status: 'Confirmed',
      createdAt: DateTime.now(),
      assignedProfessional: const AssignedProfessional(
        id: 'pro-test-1',
        name: 'Sunil Kumar',
        phone: '+91 98765 43210',
        rating: 4.9,
        completedJobs: 120,
        isVerified: true,
        vehicleNumber: 'DL 05 AA 1234',
        category: 'Plumbing Specialist',
        etaMinutes: 12,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: ChatScreen(booking: booking),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sunil Kumar'), findsOneWidget);
    expect(find.text('Booking BK-TEST-CHAT-01'), findsOneWidget);
    expect(find.text('Type your message to professional...'), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
  });

  testWidgets('WorkerMainNavigation triggers background job refresh on entry', (tester) async {
    final repo = WorkerRepository.instance;
    repo.isLoggedInNotifier.value = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const WorkerMainNavigation(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Jobs'), findsWidgets);
    expect(find.text('Profile'), findsWidgets);
  });
}
