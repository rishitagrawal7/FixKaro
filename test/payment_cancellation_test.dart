import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/payment_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PaymentRepository processes simulated payment and handles failure state', () async {
    const sampleService = PopularService(
      id: 'tap-pipe',
      name: 'Tap & Pipe Repair',
      description: 'Leak fixes',
      price: 'Starting ₹299',
      rating: 4.8,
      duration: '45 min',
      categoryId: 'plumbing',
    );

    final address = BookingRepository.instance.getAddresses().first;
    final booking = BookingRepository.instance.createBooking(
      service: sampleService,
      address: address,
      date: DateTime.now(),
      timeSlot: '09:00 AM - 11:00 AM',
      paymentMethod: PaymentMethodType.upi.displayName,
      paymentStatus: 'Paid Online',
    );

    final successResult = await PaymentRepository.instance.processPayment(
      bookingId: booking.id,
      method: PaymentMethodType.payOnCompletion,
      amount: booking.totalPrice,
    );

    expect(successResult.isSuccess, isTrue);
    expect(successResult.transaction.status, PaymentStatus.pending);


    final failResult = await PaymentRepository.instance.processPayment(
      bookingId: booking.id,
      method: PaymentMethodType.creditDebitCard,
      amount: booking.totalPrice,
      forceSimulatedFailure: true,
    );

    expect(failResult.isSuccess, isFalse);
    expect(failResult.transaction.status, PaymentStatus.failed);
  });

  test('BookingRepository cancels booking and transitions payment state', () {
    const sampleService = PopularService(
      id: 'fan-wiring',
      name: 'Fan & Wiring Care',
      description: 'Electrical',
      price: 'Starting ₹349',
      rating: 4.7,
      duration: '30 min',
      categoryId: 'electrical',
    );

    final address = BookingRepository.instance.getAddresses().first;
    final booking = BookingRepository.instance.createBooking(
      service: sampleService,
      address: address,
      date: DateTime.now(),
      timeSlot: '11:00 AM - 01:00 PM',
      paymentStatus: 'Paid Online',
    );

    final cancelled = BookingRepository.instance.cancelBooking(
      booking.id,
      reason: 'Schedule change',
    );

    expect(cancelled, isTrue);
    final current = BookingRepository.instance.bookingsNotifier.value
        .firstWhere((b) => b.id == booking.id);

    expect(current.status, 'Cancelled');
    expect(current.paymentStatus, 'Refund Processing');
    expect(current.cancellationReason, 'Schedule change');
  });
}
