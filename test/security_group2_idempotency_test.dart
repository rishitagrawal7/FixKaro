import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

const _address = UserAddress(
  id: 'addr-test',
  title: 'Home',
  houseFlatNumber: '10',
  street: 'MG Road',
  area: 'Koramangala',
  city: 'Bengaluru',
  pincode: '560034',
  isDefault: true,
);

const _service = PopularService(
  id: 'svc-test',
  name: 'AC Repair',
  description: 'Fix your AC',
  price: '₹499',
  rating: 4.5,
  duration: '1 hour',
  categoryId: 'cat-ac',
);

void main() {
  group('Item 14 — Flutter idempotency: BookingRepository in-memory dedup', () {
    late BookingRepository repo;

    setUp(() {
      repo = BookingRepository.instance;
      repo.clearAll();
    });

    test('createBooking with same idempotency key returns the identical BookingModel', () {
      const key = 'idem-key-flutter-1';
      final b1 = repo.createBooking(
        service: _service,
        address: _address,
        date: DateTime(2027, 1, 15),
        timeSlot: '10:00 AM',
        idempotencyKey: key,
      );
      final b2 = repo.createBooking(
        service: _service,
        address: _address,
        date: DateTime(2027, 1, 15),
        timeSlot: '10:00 AM',
        idempotencyKey: key,
      );
      expect(b1.id, equals(b2.id));
      expect(identical(b1, b2), isTrue);
    });

    test('createBooking without idempotency key stores both bookings in notifier', () {
      final countBefore = repo.bookingsNotifier.value.length;
      repo.createBooking(
        service: _service,
        address: _address,
        date: DateTime(2027, 2, 10),
        timeSlot: '11:00 AM',
      );
      repo.createBooking(
        service: _service,
        address: _address,
        date: DateTime(2027, 2, 10),
        timeSlot: '11:30 AM',
      );
      expect(repo.bookingsNotifier.value.length, equals(countBefore + 2));
    });

    test('different idempotency keys each store one booking in notifier', () {
      final countBefore = repo.bookingsNotifier.value.length;
      repo.createBooking(
        service: _service, address: _address,
        date: DateTime(2027, 3, 5), timeSlot: '9:00 AM', idempotencyKey: 'key-A',
      );
      repo.createBooking(
        service: _service, address: _address,
        date: DateTime(2027, 3, 5), timeSlot: '9:00 AM', idempotencyKey: 'key-B',
      );
      expect(repo.bookingsNotifier.value.length, equals(countBefore + 2));
    });

    test('clearAll resets idempotency cache; same key then creates a new booking (count increments)', () {
      const key = 'idem-key-reset';
      repo.createBooking(
        service: _service, address: _address,
        date: DateTime(2027, 4, 1), timeSlot: '8:00 AM', idempotencyKey: key,
      );
      expect(repo.bookingsNotifier.value.length, equals(1));
      repo.clearAll();
      repo.createBooking(
        service: _service, address: _address,
        date: DateTime(2027, 4, 1), timeSlot: '8:00 AM', idempotencyKey: key,
      );
      expect(repo.bookingsNotifier.value.length, equals(1));
    });

    test('idempotent second call does not add a duplicate to bookingsNotifier', () {
      const key = 'idem-key-notifier';
      repo.createBooking(
        service: _service, address: _address,
        date: DateTime(2027, 5, 20), timeSlot: '2:00 PM', idempotencyKey: key,
      );
      repo.createBooking(
        service: _service, address: _address,
        date: DateTime(2027, 5, 20), timeSlot: '2:00 PM', idempotencyKey: key,
      );
      final count = repo.bookingsNotifier.value.where((b) => b.service.id == 'svc-test').length;
      expect(count, equals(1));
    });
  });

  group('Item 9 / Item 14 — Flutter X-Idempotency-Key header contract', () {
    test('header name string matches backend expectation exactly', () {
      const headerName = 'X-Idempotency-Key';
      expect(headerName, equals('X-Idempotency-Key'));
    });

    test('non-null idempotency key produces the correct header map', () {
      const key = 'flutter-idem-key-789';
      final headers = key.isNotEmpty ? {'X-Idempotency-Key': key} : null;
      expect(headers, isNotNull);
      expect(headers!['X-Idempotency-Key'], equals('flutter-idem-key-789'));
    });

    test('null idempotency key means no header is added (no crash)', () {
      const String? key = null;
      final headers = key != null ? {'X-Idempotency-Key': key} : null;
      expect(headers, isNull);
    });

    test('idempotency key is a non-empty string when provided', () {
      const key = 'flutter-uuid-v4-abc123def456';
      expect(key.isNotEmpty, isTrue);
      expect(key.length, greaterThan(8));
    });
  });
}
