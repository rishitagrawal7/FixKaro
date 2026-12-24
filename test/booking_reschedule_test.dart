import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/reschedule_booking_modal.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final repository = BookingRepository.instance;

  const testService = PopularService(
    id: 's1',
    name: 'AC General Service',
    description: 'Complete inspection & cleaning',
    price: '₹899',
    rating: 4.8,
    duration: '60 mins',
    categoryId: 'appliance-repair',
  );

  const testAddress = UserAddress(
    id: 'a1',
    title: 'Home',
    street: 'Sector 62',
    area: 'Sector 62',
    city: 'Noida',
    pincode: '201301',
  );

  const assignedTech1 = AssignedProfessional(
    id: 'tech-amit-1',
    name: 'Amit Sharma',
    phone: '+91 98111 22334',
    rating: 4.9,
    completedJobs: 110,
    etaMinutes: 15,
  );

  setUp(() {
    repository.bookingsNotifier.value = [];
  });

  group('P0: In-Session Reschedule Conflict Detection & Availability Check', () {
    // ------------------------------------------------------------------
    // A. Reschedule to available slot -> succeeds
    // ------------------------------------------------------------------
    test('A. Reschedule to available slot succeeds without conflict', () => withServer({'/reschedule': <String, Object>{'status': 'CONFIRMED'}}, () async {
      final bookingToReschedule = BookingModel(
        id: 'BK-AVAIL-A',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 5),
        timeSlot: '09:00 AM - 11:00 AM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      repository.bookingsNotifier.value = [bookingToReschedule];

      final availCheck = await repository.checkBookingAvailability(
        date: '2026-10-06',
        slot: '02:00 PM - 04:00 PM',
        bookingId: 'BK-AVAIL-A',
        technicianId: 'tech-amit-1',
      );

      expect(availCheck['isAvailable'], isTrue);
      expect(availCheck['hasConflict'], isFalse);

      final success = await repository.rescheduleBooking(
        'BK-AVAIL-A',
        newScheduledDate: '2026-10-06',
        newScheduledSlot: '02:00 PM - 04:00 PM',
      );

      expect(success, isTrue);
      final updated = repository.bookingsNotifier.value.firstWhere((b) => b.id == 'BK-AVAIL-A');
      expect(updated.timeSlot, '02:00 PM - 04:00 PM');
    }));

    // ------------------------------------------------------------------
    // B. Reschedule to overlapping technician booking -> blocked
    // ------------------------------------------------------------------
    test('B. Reschedule to overlapping technician booking is blocked', () async {
      final existingActiveBooking = BookingModel(
        id: 'BK-EXISTING-OCCUPIED',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 10),
        timeSlot: '11:00 AM - 01:00 PM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      final bookingToReschedule = BookingModel(
        id: 'BK-RESCHEDULE-B',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 5),
        timeSlot: '09:00 AM - 11:00 AM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      repository.bookingsNotifier.value = [existingActiveBooking, bookingToReschedule];

      final availCheck = await repository.checkBookingAvailability(
        date: '2026-10-10',
        slot: '11:00 AM - 01:00 PM', // Overlaps with BK-EXISTING-OCCUPIED
        bookingId: 'BK-RESCHEDULE-B',
        technicianId: 'tech-amit-1',
      );

      expect(availCheck['isAvailable'], isFalse);
      expect(availCheck['hasConflict'], isTrue);
      expect(availCheck['conflictReason'], contains('BK-EXISTING-OCCUPIED'));
      expect((availCheck['suggestedSlots'] as List).contains('02:00 PM - 04:00 PM'), isTrue);

      final success = await repository.rescheduleBooking(
        'BK-RESCHEDULE-B',
        newScheduledDate: '2026-10-10',
        newScheduledSlot: '11:00 AM - 01:00 PM',
      );

      expect(success, isFalse);
      // Booking remained on original slot
      final current = repository.bookingsNotifier.value.firstWhere((b) => b.id == 'BK-RESCHEDULE-B');
      expect(current.timeSlot, '09:00 AM - 11:00 AM');
    });

    // ------------------------------------------------------------------
    // C. Reschedule to adjacent non-overlapping slot -> succeeds
    // ------------------------------------------------------------------
    test('C. Reschedule to adjacent non-overlapping slot succeeds', () => withServer({'/reschedule': <String, Object>{'status': 'CONFIRMED'}}, () async {
      final existingBooking = BookingModel(
        id: 'BK-OCCUPIED-C',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 10),
        timeSlot: '11:00 AM - 01:00 PM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      final bookingToReschedule = BookingModel(
        id: 'BK-RESCHEDULE-C',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 5),
        timeSlot: '09:00 AM - 11:00 AM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      repository.bookingsNotifier.value = [existingBooking, bookingToReschedule];

      // Same technician, same day, but adjacent slot ('02:00 PM - 04:00 PM')
      final availCheck = await repository.checkBookingAvailability(
        date: '2026-10-10',
        slot: '02:00 PM - 04:00 PM',
        bookingId: 'BK-RESCHEDULE-C',
        technicianId: 'tech-amit-1',
      );

      expect(availCheck['isAvailable'], isTrue);
      expect(availCheck['hasConflict'], isFalse);

      final success = await repository.rescheduleBooking(
        'BK-RESCHEDULE-C',
        newScheduledDate: '2026-10-10',
        newScheduledSlot: '02:00 PM - 04:00 PM',
      );

      expect(success, isTrue);
      final updated = repository.bookingsNotifier.value.firstWhere((b) => b.id == 'BK-RESCHEDULE-C');
      expect(updated.timeSlot, '02:00 PM - 04:00 PM');
    }));

    // ------------------------------------------------------------------
    // D. Current booking does not conflict with itself
    // ------------------------------------------------------------------
    test('D. Current booking does not conflict with itself when checking availability', () async {
      final currentBooking = BookingModel(
        id: 'BK-SELF-CHECK',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 15),
        timeSlot: '11:00 AM - 01:00 PM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      repository.bookingsNotifier.value = [currentBooking];

      // Check current booking against its own exact date and slot
      final availCheck = await repository.checkBookingAvailability(
        date: '2026-10-15',
        slot: '11:00 AM - 01:00 PM',
        bookingId: 'BK-SELF-CHECK', // Excluded from conflict detection
        technicianId: 'tech-amit-1',
      );

      expect(availCheck['isAvailable'], isTrue);
      expect(availCheck['hasConflict'], isFalse);
    });

    // ------------------------------------------------------------------
    // E. Slot becomes unavailable after pre-check -> final backend request rejected gracefully
    // ------------------------------------------------------------------
    test('E. Race condition safety: Newly booked conflict before final submit rejects reschedule', () async {
      final bookingToReschedule = BookingModel(
        id: 'BK-RACE-ORIGINAL',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 20),
        timeSlot: '09:00 AM - 11:00 AM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      repository.bookingsNotifier.value = [bookingToReschedule];

      // Pre-check passed because slot was free
      final initialCheck = await repository.checkBookingAvailability(
        date: '2026-10-21',
        slot: '02:00 PM - 04:00 PM',
        bookingId: 'BK-RACE-ORIGINAL',
        technicianId: 'tech-amit-1',
      );
      expect(initialCheck['isAvailable'], isTrue);

      // Meanwhile, another customer confirmed a booking for Amit at that exact slot!
      final competingBooking = BookingModel(
        id: 'BK-COMPETING-WINNER',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 21),
        timeSlot: '02:00 PM - 04:00 PM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );
      repository.bookingsNotifier.value = [bookingToReschedule, competingBooking];

      // Now customer attempts final submission for that slot
      final success = await repository.rescheduleBooking(
        'BK-RACE-ORIGINAL',
        newScheduledDate: '2026-10-21',
        newScheduledSlot: '02:00 PM - 04:00 PM',
      );

      expect(success, isFalse);
      // Original booking remained intact
      final untouched = repository.bookingsNotifier.value.firstWhere((b) => b.id == 'BK-RACE-ORIGINAL');
      expect(untouched.timeSlot, '09:00 AM - 11:00 AM');
    });

    // ------------------------------------------------------------------
    // F. Cancelled technician booking does not incorrectly block slot
    // ------------------------------------------------------------------
    test('F. Cancelled technician booking does not block slot', () => withServer({'/reschedule': <String, Object>{'status': 'CONFIRMED'}}, () async {
      final cancelledBooking = BookingModel(
        id: 'BK-CANCELLED-TECH',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 25),
        timeSlot: '04:00 PM - 06:00 PM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.cancelled.displayName,
        createdAt: DateTime.now(),
      );

      final bookingToReschedule = BookingModel(
        id: 'BK-RESCHEDULE-F',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 20),
        timeSlot: '09:00 AM - 11:00 AM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      repository.bookingsNotifier.value = [cancelledBooking, bookingToReschedule];

      final availCheck = await repository.checkBookingAvailability(
        date: '2026-10-25',
        slot: '04:00 PM - 06:00 PM',
        bookingId: 'BK-RESCHEDULE-F',
        technicianId: 'tech-amit-1',
      );

      // Cancelled bookings do NOT block availability
      expect(availCheck['isAvailable'], isTrue);
      expect(availCheck['hasConflict'], isFalse);

      final success = await repository.rescheduleBooking(
        'BK-RESCHEDULE-F',
        newScheduledDate: '2026-10-25',
        newScheduledSlot: '04:00 PM - 06:00 PM',
      );
      expect(success, isTrue);
    }));

    // ------------------------------------------------------------------
    // G. Network/API availability failure handled correctly
    // ------------------------------------------------------------------
    test('G. Network failure during availability check completes gracefully', () async {
      final result = await repository.checkBookingAvailability(
        date: '2026-10-30',
        slot: '11:00 AM - 01:00 PM',
        bookingId: 'BK-NONEXISTENT',
      );

      // Gracefully returns parsed result map without throwing unhandled exception
      expect(result, isA<Map<String, dynamic>>());
      expect(result.containsKey('isAvailable'), isTrue);
      expect(result.containsKey('hasConflict'), isTrue);
    });

    // ------------------------------------------------------------------
    // UI Widget Test: RescheduleBookingModal handles validation and submission
    // ------------------------------------------------------------------
    testWidgets('RescheduleBookingModal renders comparison, checks slot availability and submits', (tester) => withServer({'/reschedule': <String, Object>{'status': 'CONFIRMED'}, '/reschedule-availability': <String, Object>{'available': true}}, () async {
      final sampleBooking = BookingModel(
        id: 'BK-MODAL-TEST',
        service: testService,
        address: testAddress,
        assignedProfessional: assignedTech1,
        date: DateTime(2026, 10, 3),
        timeSlot: '10:00 AM - 12:00 PM',
        basePrice: 899,
        serviceFee: 49,
        tax: 50,
        totalPrice: 998,
        status: BookingStatus.confirmed.displayName,
        createdAt: DateTime.now(),
      );

      repository.bookingsNotifier.value = [sampleBooking];

      bool rescheduled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RescheduleBookingModal(
              booking: sampleBooking,
              onRescheduled: () => rescheduled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reschedule Appointment'), findsOneWidget);
      expect(find.text('Confirm Appointment Reschedule'), findsOneWidget);

      // The button can sit below the slot notice: scroll to it before tapping
      await tester.ensureVisible(find.text('Confirm Appointment Reschedule'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm Appointment Reschedule'));
      await tester.pumpAndSettle();

      expect(rescheduled, isTrue);
    }));
  });
}
