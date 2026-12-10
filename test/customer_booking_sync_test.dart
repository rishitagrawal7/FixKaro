import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('BookingsListView renders pull-to-refresh and filter tabs', (tester) async {
    final repo = BookingRepository.instance;
    const service = PopularService(
      id: 'srv-ac-1',
      name: 'AC Jet Cleaning',
      description: 'Deep cleaning service',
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

    repo.bookingsNotifier.value = [
      BookingModel(
        id: 'BK-SYNC-TEST-01',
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
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(
          body: BookingsListView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BK-SYNC-TEST-01'), findsOneWidget);
    expect(find.text('All (1)'), findsOneWidget);
    expect(find.text('Upcoming / Active (1)'), findsOneWidget);
    expect(find.text('Completed (0)'), findsOneWidget);
    expect(find.text('Cancelled (0)'), findsOneWidget);
  });

  testWidgets('ActiveBookingTrackingScreen renders live tracking session', (tester) async {
    final repo = BookingRepository.instance;
    const service = PopularService(
      id: 'srv-ac-1',
      name: 'AC Jet Cleaning',
      description: 'Deep cleaning service',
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

    repo.bookingsNotifier.value = [
      BookingModel(
        id: 'BK-TRACK-TEST-01',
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
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: ActiveBookingTrackingScreen(bookingId: 'BK-TRACK-TEST-01'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sunil Kumar'), findsWidgets);
    expect(find.text('Calling Sunil Kumar at +91 98765 43210...'), findsNothing);
  });
}
