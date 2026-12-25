import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/data/saved_services_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/features/profile/presentation/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ProfileRepository.instance.login(
      profile: UserProfile(
        id: 'cust-1',
        name: 'Aarav Mehta',
        email: 'aarav@fixkaro.com',
        phone: '+919876543210',
        memberSince: DateTime(2025, 1, 1),
      ),
    );
    BookingRepository.instance.clearAll();
    SavedServicesRepository.instance.clearSaved();
  });

  testWidgets('BookingsListView shows Book Again for completed or cancelled bookings', (tester) async {
    final service = const HomeRepository().getPopularServices().first;
    final address = UserAddress(
      id: 'addr-1',
      title: 'Home',
      houseFlatNumber: '101',
      buildingSociety: 'Tower A',
      street: '100 Feet Road',
      area: 'Indiranagar',
      city: 'Bengaluru',
      state: 'Karnataka',
      pincode: '560038',
      isDefault: true,
    );

    // Add one completed booking and one active booking
    BookingRepository.instance.bookingsNotifier.value = [
      BookingModel(
        id: 'BK-COMPLETED',
        service: service,
        address: address,
        date: DateTime.now().subtract(const Duration(days: 2)),
        timeSlot: '10:00 AM - 12:00 PM',
        basePrice: 400.0,
        serviceFee: 50.0,
        tax: 49.0,
        totalPrice: 499.0,
        status: 'serviceCompleted',
        paymentStatus: 'Paid Online',
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
      BookingModel(
        id: 'BK-ACTIVE',
        service: service,
        address: address,
        date: DateTime.now().add(const Duration(days: 1)),
        timeSlot: '02:00 PM - 04:00 PM',
        basePrice: 400.0,
        serviceFee: 50.0,
        tax: 49.0,
        totalPrice: 499.0,
        status: 'confirmed',
        paymentStatus: 'Paid Online',
        createdAt: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BookingsListView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify "Book Again" is present for the completed booking
    expect(find.text('Book Again'), findsOneWidget);
    // Verify "Track Booking" is present for the active booking
    expect(find.text('Track Booking'), findsOneWidget);
  });

  testWidgets('BookingsListView shows Retry Payment when payment is failed', (tester) async {
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
    addTearDown(() => FeatureFlagService.instance.setForTesting({}));
    final service = const HomeRepository().getPopularServices().first;
    final address = UserAddress(
      id: 'addr-1',
      title: 'Home',
      houseFlatNumber: '101',
      buildingSociety: 'Tower A',
      street: '100 Feet Road',
      area: 'Indiranagar',
      city: 'Bengaluru',
      state: 'Karnataka',
      pincode: '560038',
      isDefault: true,
    );

    BookingRepository.instance.bookingsNotifier.value = [
      BookingModel(
        id: 'BK-FAILED-PAY',
        service: service,
        address: address,
        date: DateTime.now().add(const Duration(days: 1)),
        timeSlot: '10:00 AM - 12:00 PM',
        basePrice: 600.0,
        serviceFee: 50.0,
        tax: 49.0,
        totalPrice: 699.0,
        status: 'confirmed',
        paymentStatus: 'Payment Failed',
        createdAt: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BookingsListView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retry Payment'), findsOneWidget);
  });

  testWidgets('ProfileScreen Saved Services tile opens modal with saved items', (tester) async {
    final service = const HomeRepository().getPopularServices().first;
    SavedServicesRepository.instance.saveService(service);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll to Saved Services tile and tap
    final savedTile = find.text('Saved Services');
    await tester.ensureVisible(savedTile);
    await tester.tap(savedTile);
    await tester.pumpAndSettle();

    // Verify modal appeared with the saved service
    expect(find.text('Saved Services (1)'), findsOneWidget);
    expect(find.text(service.name), findsOneWidget);
  });
}
