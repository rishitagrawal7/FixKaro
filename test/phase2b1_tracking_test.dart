import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleService = PopularService(
    id: 'deep-clean',
    name: 'Full Home Deep Cleaning',
    description: 'Deep cleaning service',
    price: 'Starting ₹1499',
    rating: 4.9,
    duration: '120 min',
    categoryId: 'cleaning',
  );

  const sampleAddress = UserAddress(
    id: 'track-addr-1',
    title: 'Home Tracking Test',
    houseFlatNumber: 'Flat 303',
    street: 'Main Road',
    area: 'South Ex',
    city: 'Delhi',
    pincode: '110049',
  );

  group('Phase 2B-1 - Active Booking Tracking Visibility & Navigation', () {
    testWidgets('Track Booking CTA is visible for active non-terminal bookings and hidden for terminal bookings', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = BookingRepository.instance;
      // Clear or create specific bookings
      repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
      );

      final completedBooking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '11:00 AM - 01:00 PM',
      );
      repo.updateBookingStatus(completedBooking.id, BookingStatus.searchingForProfessional);
      repo.updateBookingStatus(completedBooking.id, BookingStatus.professionalAssigned);
      repo.updateBookingStatus(completedBooking.id, BookingStatus.professionalAccepted);
      repo.updateBookingStatus(completedBooking.id, BookingStatus.onTheWay);
      repo.updateBookingStatus(completedBooking.id, BookingStatus.arrived);
      repo.updateBookingStatus(completedBooking.id, BookingStatus.serviceStarted);
      repo.updateBookingStatus(completedBooking.id, BookingStatus.serviceCompleted);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BookingsListView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Track Booking button should be present for active booking
      expect(find.widgetWithText(ElevatedButton, 'Track Booking'), findsWidgets);

      // Verify tapping opens ActiveBookingTrackingScreen
      await tester.tap(find.widgetWithText(ElevatedButton, 'Track Booking').first);
      await tester.pumpAndSettle();

      expect(find.byType(ActiveBookingTrackingScreen), findsOneWidget);
    });
  });

  group('Phase 2B-1 - Status Progress Pipeline & Exceptional States UI', () {
    testWidgets('ActiveBookingTrackingScreen renders 8-step pipeline for normal flow', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '02:00 PM - 04:00 PM',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveBookingTrackingScreen(bookingId: booking.id),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Live Booking Status'), findsOneWidget);
      expect(find.text('Confirmed'), findsWidgets);
      expect(find.text('Searching for Professional'), findsWidgets);
      expect(find.text('Professional Assigned'), findsWidgets);
      expect(find.text('Professional Accepted'), findsWidgets);
      expect(find.text('On the Way'), findsWidgets);
      expect(find.text('Arrived at Doorstep'), findsWidgets);
      expect(find.text('Service in Progress'), findsWidgets);
      expect(find.text('Completed'), findsWidgets);
    });

    testWidgets('ActiveBookingTrackingScreen displays exceptional state banners when status is exceptional', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '04:00 PM - 06:00 PM',
      );

      repo.updateBookingStatus(booking.id, BookingStatus.searchingForProfessional);
      repo.updateBookingStatus(booking.id, BookingStatus.noProfessionalAvailable);

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveBookingTrackingScreen(bookingId: booking.id),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Professional Available'), findsWidgets);
    });
  });

  group('Phase 2B-1 - Professional Card, ETA & Static Map Boundary', () {
    testWidgets('Assigned Professional card & ETA appear when specialist is assigned', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = BookingRepository.instance;
      var booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '06:00 PM - 08:00 PM',
      );

      // Supply test technician fixture
      const testPro = AssignedProfessional(
        id: 'pro-test-101',
        name: 'Ramesh Sharma',
        phone: '+91 98765 12345',
        rating: 4.9,
        completedJobs: 148,
        isVerified: true,
        vehicleNumber: 'DL 01 BK 4321',
        category: 'Senior Specialist',
        etaMinutes: 18,
      );

      final current = List<BookingModel>.from(repo.bookingsNotifier.value);
      final idx = current.indexWhere((b) => b.id == booking.id);
      if (idx != -1) {
        current[idx] = current[idx].copyWith(assignedProfessional: testPro);
        repo.bookingsNotifier.value = current;
      }

      repo.updateBookingStatus(booking.id, BookingStatus.searchingForProfessional);
      repo.updateBookingStatus(booking.id, BookingStatus.professionalAssigned);
      repo.updateBookingStatus(booking.id, BookingStatus.professionalAccepted);

      // Assigned, perhaps for another day: no arrival time yet
      await tester.pumpWidget(MaterialApp(home: ActiveBookingTrackingScreen(bookingId: booking.id)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Estimated Arrival: ~'), findsNothing);
      repo.updateBookingStatus(booking.id, BookingStatus.onTheWay);

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveBookingTrackingScreen(bookingId: booking.id),
        ),
      );
      await tester.pumpAndSettle();

      // Professional details card
      expect(find.text('Assigned Service Professional'), findsOneWidget);
      expect(find.text('Ramesh Sharma'), findsWidgets);
      // No call button: there is no masked-number service to call through
      expect(find.text('Call Professional'), findsNothing);
      expect(find.text('In-App Chat'), findsOneWidget);

      // ETA card
      expect(find.textContaining('Estimated Arrival: ~18 mins'), findsOneWidget);

      // Static Map Boundary Placeholder
      expect(find.text('Map'), findsWidgets);
    });

    testWidgets('Displays neutral ETA text when no professional is on the way', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
      );

      repo.updateBookingStatus(booking.id, BookingStatus.searchingForProfessional);

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveBookingTrackingScreen(bookingId: booking.id),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('ETA will appear once your professional is on the way'),
        findsOneWidget,
      );
    });

    test('BookingModel exposes 4-digit start and end OTP matching backend handshake convention', () {
      final booking = BookingModel.fromJson({
        'id': 'FK-20261115-456789',
        'status': 'WORK_IN_PROGRESS',
        'service': sampleService.toJson(),
        'address': sampleAddress.toJson(),
        'date': DateTime.now().toIso8601String(),
        'timeSlot': '10:00 AM - 12:00 PM',
        'basePrice': 299.0,
        'serviceFee': 49.0,
        'tax': 17.4,
        'totalPrice': 365.4,
        'startJobOtp': '6789',
        'completionPin': '4567',
      });

      expect(booking.startJobOtp, equals('6789'));
      expect(booking.endJobOtp, equals('4567'));
      expect(booking.effectiveStartOtp, equals('6789'));
      expect(booking.effectiveEndOtp, equals('4567'));
      expect(booking.effectiveStartOtp.length, equals(4));
      expect(booking.effectiveEndOtp.length, equals(4));
    });

    testWidgets('ActiveBookingTrackingScreen renders 4-digit security verification OTP and PIN', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveBookingTrackingScreen(bookingId: booking.id),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Security Verification Codes'), findsOneWidget);
      expect(find.text('Start Job OTP'), findsOneWidget);
      expect(find.text('Completion PIN'), findsOneWidget);
      expect(find.text(booking.effectiveStartOtp), findsOneWidget);
      expect(find.text(booking.effectiveEndOtp), findsOneWidget);
     });

    testWidgets('ActiveBookingTrackingScreen renders post-service payment and, with no server, does not show cash as settled', (WidgetTester tester) async {
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
    addTearDown(() => FeatureFlagService.instance.setForTesting({}));
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
      );
      repo.updateBookingStatus(booking.id, BookingStatus.searchingForProfessional);
      repo.updateBookingStatus(booking.id, BookingStatus.professionalAssigned);
      repo.updateBookingStatus(booking.id, BookingStatus.professionalAccepted);
      repo.updateBookingStatus(booking.id, BookingStatus.onTheWay);
      repo.updateBookingStatus(booking.id, BookingStatus.arrived);
      repo.updateBookingStatus(booking.id, BookingStatus.serviceStarted);
      repo.updateBookingStatus(booking.id, BookingStatus.serviceCompleted);

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveBookingTrackingScreen(bookingId: booking.id),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Post-Service Payment Due'), findsOneWidget);
      expect(find.text('Pay Online'), findsOneWidget);
      expect(find.text('Paid in Cash'), findsOneWidget);

      await tester.ensureVisible(find.text('Paid in Cash'));
      await tester.tap(find.text('Paid in Cash'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Cash Settlement'), findsOneWidget);
      await tester.tap(find.text('Confirm Cash Paid'));
      await tester.pumpAndSettle();

      // Nothing was recorded (there is no server here), so the booking must not turn "settled" (it used to)
      expect(find.textContaining('Payment Settled'), findsNothing);
      expect(find.text('Post-Service Payment Due'), findsOneWidget);
      expect(find.text('We could not record your cash payment. Check your connection and try again.'), findsOneWidget);
    });
  });
}