import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/data/pin_code_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('PIN Code Lookup & Stale Request Tests', () {
    test('Valid 6-digit PIN triggers lookup and returns city and state', () async {
      final mockClient = MockClient((request) async {
        if (request.url.toString().contains('600001')) {
          return http.Response(
            '[{"Status":"Success","PostOffice":[{"Name":"Chennai GPO","District":"Chennai","State":"Tamil Nadu","Pincode":"600001"}]}]',
            200,
          );
        }
        return http.Response('[{"Status":"Error"}]', 404);
      });

      final service = PinCodeLookupService(httpClient: mockClient);
      final result = await service.lookupPinCode('600001');

      expect(result.status, equals(PinCodeStatus.success));
      expect(result.city, equals('Chennai'));
      expect(result.state, equals('Tamil Nadu'));
      expect(result.localities.first.name, equals('Chennai GPO'));
    });

    test('Invalid or incomplete PIN rejects immediately without network call', () async {
      expect(PinCodeLookupService.isValidPinCode('6000'), isFalse);
      expect(PinCodeLookupService.isValidPinCode('ABC123'), isFalse);
      expect(PinCodeLookupService.isValidPinCode('600001'), isTrue);

      final service = const PinCodeLookupService();
      final result = await service.lookupPinCode('123');
      expect(result.status, equals(PinCodeStatus.invalidFormat));
    });

    test('Normalizes Indian city names cleanly', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          '[{"Status":"Success","PostOffice":[{"Name":"Connaught Place","District":"New Delhi","State":"Delhi","Pincode":"110001"}]}]',
          200,
        );
      });

      final service = PinCodeLookupService(httpClient: mockClient);
      final result = await service.lookupPinCode('110001');

      expect(result.status, equals(PinCodeStatus.success));
      expect(result.city, equals('Delhi'));
    });
  });

  group('Booking Address Snapshot Isolation Tests', () {
    test('Editing saved address does NOT mutate existing booking address snapshot', () {
      final repository = BookingRepository.instance;
      final originalAddress = const UserAddress(
        id: 'addr-snapshot-test',
        title: 'Home',
        street: '100 Beach Road',
        area: 'Mylapore',
        city: 'Chennai',
        state: 'Tamil Nadu',
        pincode: '600004',
      );

      final service = const PopularService(
        id: 'plumbing-test',
        name: 'Plumbing Service',
        description: 'Test plumbing',
        price: '₹299',
        rating: 4.8,
        duration: '30 min',
        categoryId: 'plumbing',
      );

      // Create booking with original address
      final booking = repository.createBooking(
        service: service,
        address: originalAddress,
        date: DateTime.now().add(const Duration(days: 1)),
        timeSlot: '10:00 AM - 12:00 PM',
      );

      expect(booking.address.city, equals('Chennai'));
      expect(booking.address.street, equals('100 Beach Road'));

      // Now edit the saved address in repository
      final modifiedAddress = originalAddress.copyWith(
        street: '200 Mountain Way',
        city: 'Bengaluru',
      );
      repository.updateAddress(modifiedAddress);

      // Verify that booking address snapshot remains untouched!
      final retrievedBooking = repository.bookingsNotifier.value
          .firstWhere((b) => b.id == booking.id);
      expect(retrievedBooking.address.city, equals('Chennai'));
      expect(retrievedBooking.address.street, equals('100 Beach Road'));
    });
  });

  group('Search Keyword & Alias Matching Tests', () {
    test('Matches plumbing keywords and aliases', () {
      const repository = HomeRepository();
      final services = repository.getPopularServices();

      final plumbingMatches = services.where((s) {
        final q = 'pipe';
        return s.name.toLowerCase().contains(q) ||
            s.description.toLowerCase().contains(q) ||
            s.keywords.any((kw) => kw.toLowerCase().contains(q));
      }).toList();

      expect(plumbingMatches.any((s) => s.id == 'tap-pipe'), isTrue);
    });

    test('Matches AC services case-insensitively', () {
      const repository = HomeRepository();
      final services = repository.getPopularServices();

      final acMatches = services.where((s) {
        final q = 'air conditioner';
        return s.name.toLowerCase().contains(q) ||
            s.description.toLowerCase().contains(q) ||
            s.keywords.any((kw) => kw.toLowerCase().contains(q));
      }).toList();

      expect(acMatches.any((s) => s.id == 'ac-service'), isTrue);
    });
  });
}
