import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/notification_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/notifications_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FixKaro Feature Upgrades Tests', () {
    testWidgets('BookingsListView tab filters filter bookings correctly', (WidgetTester tester) async {
      final repo = BookingRepository.instance;
      final sampleAddress = repo.getAddresses().first;
      final service = const HomeRepository().getPopularServices().first;

      final now = DateTime.now();

      final activeBooking = BookingModel(
        id: 'FK-ACTIVE-1',
        service: service,
        address: sampleAddress,
        date: now,
        timeSlot: '09:00 AM - 11:00 AM',
        basePrice: 299,
        serviceFee: 49,
        tax: 15,
        totalPrice: 363,
        status: BookingStatus.confirmed.displayName,
        createdAt: now,
      );

      final completedBooking = BookingModel(
        id: 'FK-COMPLETED-1',
        service: service,
        address: sampleAddress,
        date: now,
        timeSlot: '11:00 AM - 01:00 PM',
        basePrice: 299,
        serviceFee: 49,
        tax: 15,
        totalPrice: 363,
        status: BookingStatus.serviceCompleted.displayName,
        createdAt: now,
      );

      final cancelledBooking = BookingModel(
        id: 'FK-CANCELLED-1',
        service: service,
        address: sampleAddress,
        date: now,
        timeSlot: '02:00 PM - 04:00 PM',
        basePrice: 299,
        serviceFee: 49,
        tax: 15,
        totalPrice: 363,
        status: BookingStatus.cancelled.displayName,
        createdAt: now,
      );

      repo.bookingsNotifier.value = [activeBooking, completedBooking, cancelledBooking];

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Inter'),
          home: const Scaffold(body: BookingsListView()),
        ),
      );
      await tester.pumpAndSettle();

      // All tab selected by default (index 0)
      expect(find.textContaining('All (3)'), findsOneWidget);
      expect(find.text(activeBooking.id), findsOneWidget);
      expect(find.text(completedBooking.id), findsOneWidget);
      expect(find.text(cancelledBooking.id), findsOneWidget);

      // Tap 'Upcoming / Active' ChoiceChip (index 1)
      final upcomingChip = find.byType(ChoiceChip).at(1);
      await tester.ensureVisible(upcomingChip);
      await tester.tap(upcomingChip);
      await tester.pumpAndSettle();

      expect(find.text(activeBooking.id), findsOneWidget);
      expect(find.text(completedBooking.id), findsNothing);
      expect(find.text(cancelledBooking.id), findsNothing);

      // Tap 'Completed' ChoiceChip (index 2)
      final completedChip = find.byType(ChoiceChip).at(2);
      await tester.ensureVisible(completedChip);
      await tester.tap(completedChip);
      await tester.pumpAndSettle();

      expect(find.text(activeBooking.id), findsNothing);
      expect(find.text(completedBooking.id), findsOneWidget);
      expect(find.text(cancelledBooking.id), findsNothing);

      // Tap 'Cancelled' ChoiceChip (index 3)
      final cancelledChip = find.byType(ChoiceChip).at(3);
      await tester.ensureVisible(cancelledChip);
      await tester.tap(cancelledChip);
      await tester.pumpAndSettle();

      expect(find.text(activeBooking.id), findsNothing);
      expect(find.text(completedBooking.id), findsNothing);
      expect(find.text(cancelledBooking.id), findsOneWidget);
    });

    testWidgets('NotificationScreen renders booking update events and icons', (WidgetTester tester) async {
      final notifRepo = NotificationRepository.instance;
      notifRepo.clearAll();

      notifRepo.emitEvent(const BookingCreatedEvent('FK-999', 'Tap & Pipe Repair'));
      notifRepo.emitEvent(const BookingCancelledEvent('FK-888', 'Deep Cleaning', reason: 'Customer requested'));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Inter'),
          home: const NotificationsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Booking Confirmed'), findsOneWidget);
      expect(find.text('Booking Cancelled'), findsOneWidget);
    });
  });
}
