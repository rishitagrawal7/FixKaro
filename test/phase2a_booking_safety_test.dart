import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/notification_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleService = PopularService(
    id: 'ac-service',
    name: 'AC Jet Service',
    description: 'Deep cleaning AC',
    price: 'Starting ₹599',
    rating: 4.9,
    duration: '60 min',
    categoryId: 'ac-repair',
  );

  const sampleAddress = UserAddress(
    id: 'test-addr-1',
    title: 'Home Test',
    houseFlatNumber: 'Flat 101',
    street: 'Test Street',
    area: 'Test Area',
    city: 'Delhi',
    pincode: '110001',
  );

  group('Phase 2A - Booking Status State Machine', () {
    test('Valid status transitions proceed as expected', () {
      expect(BookingStatus.pending.canTransitionTo(BookingStatus.confirmed), isTrue);
      expect(BookingStatus.confirmed.canTransitionTo(BookingStatus.searchingForProfessional), isTrue);
      expect(BookingStatus.searchingForProfessional.canTransitionTo(BookingStatus.professionalAssigned), isTrue);
      expect(BookingStatus.professionalAssigned.canTransitionTo(BookingStatus.professionalAccepted), isTrue);
      expect(BookingStatus.professionalAccepted.canTransitionTo(BookingStatus.onTheWay), isTrue);
      expect(BookingStatus.onTheWay.canTransitionTo(BookingStatus.arrived), isTrue);
      expect(BookingStatus.arrived.canTransitionTo(BookingStatus.serviceStarted), isTrue);
      expect(BookingStatus.serviceStarted.canTransitionTo(BookingStatus.serviceCompleted), isTrue);
    });

    test('Invalid status transitions are rejected', () {
      // cancelled -> serviceStarted
      expect(BookingStatus.cancelled.canTransitionTo(BookingStatus.serviceStarted), isFalse);
      // cancelled -> confirmed
      expect(BookingStatus.cancelled.canTransitionTo(BookingStatus.confirmed), isFalse);
      // serviceCompleted -> onTheWay
      expect(BookingStatus.serviceCompleted.canTransitionTo(BookingStatus.onTheWay), isFalse);
      // serviceCompleted -> cancelled
      expect(BookingStatus.serviceCompleted.canTransitionTo(BookingStatus.cancelled), isFalse);
      // pending -> serviceCompleted
      expect(BookingStatus.pending.canTransitionTo(BookingStatus.serviceCompleted), isFalse);
    });

    test('Terminal statuses cannot transition to any status including themselves', () {
      for (final terminal in [
        BookingStatus.serviceCompleted,
        BookingStatus.cancelled,
        BookingStatus.failed,
        BookingStatus.noProfessionalAvailable,
      ]) {
        expect(terminal.isTerminal, isTrue);
        for (final target in BookingStatus.values) {
          expect(terminal.canTransitionTo(target), isFalse);
        }
      }
    });
  });

  group('Phase 2A - Cancellation Restrictions', () {
    test('Completed booking cannot be cancelled', () {
      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
      );

      // Transition to serviceStarted -> serviceCompleted
      repo.updateBookingStatus(booking.id, BookingStatus.searchingForProfessional);
      repo.updateBookingStatus(booking.id, BookingStatus.professionalAssigned);
      repo.updateBookingStatus(booking.id, BookingStatus.professionalAccepted);
      repo.updateBookingStatus(booking.id, BookingStatus.onTheWay);
      repo.updateBookingStatus(booking.id, BookingStatus.arrived);
      repo.updateBookingStatus(booking.id, BookingStatus.serviceStarted);
      repo.updateBookingStatus(booking.id, BookingStatus.serviceCompleted);

      expect(BookingStatus.serviceCompleted.canBeCancelled, isFalse);
      final cancelResult = repo.cancelBooking(booking.id, reason: 'Test cancel');
      expect(cancelResult, isFalse);
    });

    test('Cancelled booking cannot be cancelled again', () {
      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '11:00 AM - 01:00 PM',
      );

      final firstCancel = repo.cancelBooking(booking.id, reason: 'First cancel');
      expect(firstCancel, isTrue);

      final secondCancel = repo.cancelBooking(booking.id, reason: 'Second cancel');
      expect(secondCancel, isFalse);
    });

    test('In-progress (serviceStarted) status cannot be cancelled', () {
      final repo = BookingRepository.instance;
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '02:00 PM - 04:00 PM',
      );

      repo.updateBookingStatus(booking.id, BookingStatus.searchingForProfessional);
      repo.updateBookingStatus(booking.id, BookingStatus.professionalAssigned);
      repo.updateBookingStatus(booking.id, BookingStatus.professionalAccepted);
      repo.updateBookingStatus(booking.id, BookingStatus.onTheWay);
      repo.updateBookingStatus(booking.id, BookingStatus.arrived);
      repo.updateBookingStatus(booking.id, BookingStatus.serviceStarted);

      expect(BookingStatus.serviceStarted.canBeCancelled, isFalse);
      final result = repo.cancelBooking(booking.id, reason: 'Mid-service cancel');
      expect(result, isFalse);
    });
  });

  group('Phase 2A - Duplicate Booking Protection (Client-side Idempotency)', () {
    test('Repeated submit with same idempotency key returns cached booking without duplication', () {
      final repo = BookingRepository.instance;
      final initialCount = repo.bookingsNotifier.value.length;
      final key = 'idemp-test-unique-12345';

      final booking1 = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
        idempotencyKey: key,
      );

      final countAfterFirst = repo.bookingsNotifier.value.length;
      expect(countAfterFirst, initialCount + 1);

      final booking2 = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
        idempotencyKey: key,
      );

      expect(booking2.id, booking1.id);
      expect(repo.bookingsNotifier.value.length, countAfterFirst);
    });
  });

  group('Phase 2A - Data Snapshot & Recipient Isolation', () {
    test('Address snapshot isolation ensures editing/deleting saved address does not modify booking', () {
      final repo = BookingRepository.instance;
      final originalAddr = sampleAddress.copyWith(id: 'addr-iso-1', title: 'Original Title');
      repo.addAddress(originalAddr);

      final booking = repo.createBooking(
        service: sampleService,
        address: originalAddr,
        date: DateTime.now(),
        timeSlot: '04:00 PM - 06:00 PM',
      );

      // Update address in repository
      final updatedAddr = originalAddr.copyWith(title: 'Modified Title', houseFlatNumber: 'Flat 999');
      repo.updateAddress(updatedAddr);

      // Verify created booking still retains original address snapshot
      final storedBooking = repo.bookingsNotifier.value.firstWhere((b) => b.id == booking.id);
      expect(storedBooking.address.title, 'Original Title');
      expect(storedBooking.address.houseFlatNumber, 'Flat 101');

      // Delete address in repository
      repo.deleteAddress('addr-iso-1');
      final afterDeleteBooking = repo.bookingsNotifier.value.firstWhere((b) => b.id == booking.id);
      expect(afterDeleteBooking.address.title, 'Original Title');
    });

    test('Recipient information isolation is preserved on booking model', () {
      final repo = BookingRepository.instance;
      const customRecipient = BookingRecipient(
        isForSelf: false,
        recipientName: 'Rahul Sharma',
        recipientPhone: '+91 99999 88888',
        relationship: 'Parent',
      );

      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '06:00 PM - 08:00 PM',
        recipient: customRecipient,
      );

      final stored = repo.bookingsNotifier.value.firstWhere((b) => b.id == booking.id);
      expect(stored.recipient.isForSelf, isFalse);
      expect(stored.recipient.recipientName, 'Rahul Sharma');
      expect(stored.recipient.recipientPhone, '+91 99999 88888');
      expect(stored.recipient.relationship, 'Parent');
    });
  });

  group('Phase 2A - Booking Notification Events', () {
    test('Emits strongly-typed notification events on booking creation, status change, and cancellation', () {
      NotificationRepository.instance.clearAll();
      final repo = BookingRepository.instance;

      // 1. Booking created notification
      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
      );

      final notifsAfterCreate = NotificationRepository.instance.notifications;
      expect(notifsAfterCreate.any((n) => n.type == 'booking_created' && n.bookingId == booking.id), isTrue);

      // 2. Booking status changed notification
      repo.updateBookingStatus(booking.id, BookingStatus.searchingForProfessional);
      final notifsAfterStatus = NotificationRepository.instance.notifications;
      expect(notifsAfterStatus.any((n) => n.type == 'booking_status_changed' && n.bookingId == booking.id), isTrue);

      // 3. Booking cancelled notification
      repo.cancelBooking(booking.id, reason: 'Notification test cancel');
      final notifsAfterCancel = NotificationRepository.instance.notifications;
      expect(notifsAfterCancel.any((n) => n.type == 'booking_cancelled' && n.bookingId == booking.id), isTrue);
    });
  });
}
