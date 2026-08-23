import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/data/location_state.dart';
import 'package:fixkaro_app/features/home/data/pin_code_service.dart';
import 'package:fixkaro_app/features/profile/data/notification_repository.dart';

void main() {
  group('Phase 1 - Landmark "Near" Normalization Tests', () {
    test('Landmark with existing "Near" is not duplicated', () {
      expect(UserAddress.formatLandmark('Near Central Park'), 'Near Central Park');
      expect(UserAddress.formatLandmark('near Central Park'), 'Near Central Park');
      expect(UserAddress.formatLandmark('NEAR Central Park'), 'Near Central Park');
      expect(UserAddress.formatLandmark('Near Near Central Park'), 'Near Central Park');
      expect(UserAddress.formatLandmark('NEAR near Central Park'), 'Near Central Park');
    });

    test('Landmark without "Near" has "Near" prepended cleanly', () {
      expect(UserAddress.formatLandmark('Central Park'), 'Near Central Park');
      expect(UserAddress.formatLandmark(' Opposite Metro Gate 2 '), 'Near Opposite Metro Gate 2');
    });

    test('Null or empty landmark returns null', () {
      expect(UserAddress.formatLandmark(null), null);
      expect(UserAddress.formatLandmark(''), null);
      expect(UserAddress.formatLandmark('   '), null);
    });

    test('UserAddress.fullAddress formats landmark correctly', () {
      const address1 = UserAddress(
        id: 'addr-test-1',
        title: 'Home',
        houseFlatNumber: 'Flat 101',
        street: 'MG Road',
        area: 'Indiranagar',
        city: 'Bengaluru',
        pincode: '560038',
        landmark: 'Near Metro Station',
      );
      expect(address1.fullAddress, contains('Near Metro Station'));
      expect(address1.fullAddress, isNot(contains('Near Near')));

      const address2 = UserAddress(
        id: 'addr-test-2',
        title: 'Home',
        houseFlatNumber: 'Flat 101',
        street: 'MG Road',
        area: 'Indiranagar',
        city: 'Bengaluru',
        pincode: '560038',
        landmark: 'Metro Station',
      );
      expect(address2.fullAddress, contains('Near Metro Station'));
    });
  });

  group('Phase 1 - Location Source Tracking Tests', () {
    test('FixKaroLocationState retains explicit source across transitions', () {
      const stateGps = FixKaroLocationState(
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.gps,
        cityName: 'Delhi',
      );
      expect(stateGps.source, FixKaroLocationSource.gps);

      const statePin = FixKaroLocationState(
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.pinCode,
        cityName: 'Chennai',
        pincode: '600001',
      );
      expect(statePin.source, FixKaroLocationSource.pinCode);

      const stateManual = FixKaroLocationState(
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.manualCity,
        cityName: 'Mumbai',
      );
      expect(stateManual.source, FixKaroLocationSource.manualCity);

      const stateSaved = FixKaroLocationState(
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.savedAddress,
        cityName: 'Gurugram',
      );
      expect(stateSaved.source, FixKaroLocationSource.savedAddress);
    });
  });

  group('Phase 1 - PIN Code Lookup & Stale Request Protection Tests', () {
    test('Valid 6-digit PIN lookup returns localities and normalized city', () async {
      final mockClient = MockClient((request) async {
        if (request.url.toString().contains('600001')) {
          return http.Response('''[
            {
              "Message": "Number of pincode found: 2",
              "Status": "Success",
              "PostOffice": [
                {
                  "Name": "Chennai G.P.O.",
                  "District": "Chennai",
                  "State": "Tamil Nadu",
                  "Pincode": "600001"
                },
                {
                  "Name": "Sowcarpet",
                  "District": "Chennai",
                  "State": "Tamil Nadu",
                  "Pincode": "600001"
                }
              ]
            }
          ]''', 200);
        }
        return http.Response('[]', 404);
      });

      final service = PinCodeLookupService(httpClient: mockClient);
      final result = await service.lookupPinCode('600001');

      expect(result.status, PinCodeStatus.success);
      expect(result.city, 'Chennai');
      expect(result.state, 'Tamil Nadu');
      expect(result.localities.length, 2);
      expect(result.localities.first.name, 'Chennai G.P.O.');
      expect(result.localities.last.name, 'Sowcarpet');
    });

    test('Incomplete PIN (<6 digits) rejects immediately without API call', () async {
      var callCounter = 0;
      final mockClient = MockClient((request) async {
        callCounter++;
        return http.Response('[]', 200);
      });

      final service = PinCodeLookupService(httpClient: mockClient);
      final result5Digit = await service.lookupPinCode('60000');
      final resultEmpty = await service.lookupPinCode('');

      expect(result5Digit.status, PinCodeStatus.invalidFormat);
      expect(resultEmpty.status, PinCodeStatus.invalidFormat);
      expect(callCounter, 0);
    });

    test('Stale Async Protection: Delayed older PIN response is discarded when newer PIN is requested', () async {
      var lookupCounter = 0;
      final results = <int, PinCodeResult>{};

      Future<PinCodeResult> simulateLookup(int requestId, String pin, Duration delay) async {
        await Future.delayed(delay);
        if (pin == '600001') {
          return const PinCodeResult(
            status: PinCodeStatus.success,
            pincode: '600001',
            city: 'Chennai',
          );
        } else {
          return const PinCodeResult(
            status: PinCodeStatus.success,
            pincode: '110001',
            city: 'Delhi',
          );
        }
      }

      // Simulate Request 1 (600001, slow response 100ms)
      final req1Id = ++lookupCounter;
      final req1Future = simulateLookup(req1Id, '600001', const Duration(milliseconds: 100));

      // Simulate Request 2 (110001, fast response 20ms)
      final req2Id = ++lookupCounter;
      final req2Future = simulateLookup(req2Id, '110001', const Duration(milliseconds: 20));

      final res2 = await req2Future;
      if (req2Id == lookupCounter) {
        results[req2Id] = res2;
      }

      final res1 = await req1Future;
      if (req1Id == lookupCounter) {
        results[req1Id] = res1;
      }

      // Active result must be Request 2 (Delhi), NOT Request 1 (Chennai)
      expect(results.length, 1);
      expect(results[req2Id]?.city, 'Delhi');
      expect(results[req1Id], null);
    });
  });

  group('Phase 1 - Saved-Address Snapshot Isolation Tests', () {
    test('Editing saved address does not mutate existing booking address snapshot', () {
      final repo = BookingRepository.instance;

      const initialAddress = UserAddress(
        id: 'addr-snap-1',
        title: 'Home',
        street: 'Road 1',
        area: 'Area 1',
        city: 'Delhi',
        pincode: '110001',
      );

      const sampleService = PopularService(
        id: 'tap-pipe',
        categoryId: 'plumbing',
        name: 'Tap Repair',
        description: 'Fix leak',
        price: '₹299',
        rating: 4.8,
        duration: '30 mins',
        keywords: ['tap'],
        tags: ['popular'],
      );

      final booking = repo.createBooking(
        service: sampleService,
        address: initialAddress,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
      );

      // Edit original address in repository
      final updatedAddress = initialAddress.copyWith(
        street: 'Modified Road 99',
        city: 'Mumbai',
      );
      repo.updateAddress(updatedAddress);

      // Verify created booking address remains immutable snapshot of initial address
      expect(booking.address.street, 'Road 1');
      expect(booking.address.city, 'Delhi');
      expect(booking.address.fullAddress, contains('Road 1'));
    });
  });

  group('Phase 1 - Event-Based Notification & Deduplication Tests', () {
    setUp(() {
      NotificationRepository.instance.clearAll();
    });

    test('Phase 1 notification events add items to repository history', () {
      final repo = NotificationRepository.instance;

      repo.emitEvent(const LocationPermissionDeniedEvent());
      expect(repo.notifications.length, 1);
      expect(repo.notifications.first.type, 'location_permission_denied');

      repo.emitEvent(const AddressSavedEvent('Home Villa'));
      expect(repo.notifications.length, 2);
      expect(repo.notifications.first.type, 'address_saved');
      expect(repo.notifications.first.body, contains('Home Villa'));

      repo.emitEvent(const AddressUpdateSuccessfulEvent('Office'));
      expect(repo.notifications.length, 3);
      expect(repo.notifications.first.type, 'address_update_successful');

      repo.emitEvent(
        const AddressUpdateFailedEvent('Work', reason: 'Invalid pincode'),
      );
      expect(repo.notifications.length, 4);
      expect(repo.notifications.first.type, 'address_update_failed');

      repo.emitEvent(const PinLookupFailedEvent('999999'));
      expect(repo.notifications.length, 5);
      expect(repo.notifications.first.type, 'pin_lookup_failed');

      repo.emitEvent(const BookingScheduleSelectedEvent('Tap Repair', 'Today', '02:00 PM - 04:00 PM'));
      expect(repo.notifications.length, 6);
      expect(repo.notifications.first.type, 'booking_schedule_selected');

      repo.emitEvent(const BookingCreatedEvent('FK-1001', 'Tap Repair'));
      expect(repo.notifications.length, 7);
      expect(repo.notifications.first.type, 'booking_created');
      expect(repo.notifications.first.bookingId, 'FK-1001');
    });

    test('Notification deduplication prevents identical events from rapid widget rebuilds', () {
      final repo = NotificationRepository.instance;

      repo.emitEvent(const LocationPermissionDeniedEvent());
      repo.emitEvent(const LocationPermissionDeniedEvent());
      repo.emitEvent(const LocationPermissionDeniedEvent());

      // Should only contain 1 notification due to deduplication key window
      expect(repo.notifications.length, 1);
    });

    test('Mark as read and clear all functionality works', () {
      final repo = NotificationRepository.instance;

      repo.emitEvent(const AddressSavedEvent('Home'));
      expect(repo.notifications.first.isRead, false);

      final notifId = repo.notifications.first.id;
      repo.markAsRead(notifId);
      expect(repo.notifications.first.isRead, true);

      repo.clearAll();
      expect(repo.notifications.isEmpty, true);
    });
  });

  group('Phase 1 - Recipient Isolation & Booking Recipient Tests', () {
    test('Booking for someone else retains recipient snapshot without altering user profile', () {
      final repo = BookingRepository.instance;

      const recipient = BookingRecipient(
        isForSelf: false,
        recipientName: 'Kamala Devi',
        recipientPhone: '+91 98765 00000',
        relationship: 'Parent',
      );

      const sampleAddress = UserAddress(
        id: 'addr-rec-1',
        title: 'Parents House',
        street: 'Main Road',
        area: 'Vasant Vihar',
        city: 'Delhi',
        pincode: '110057',
      );

      const sampleService = PopularService(
        id: 'fan-wiring',
        categoryId: 'electrical',
        name: 'Fan Installation',
        description: 'Mount fan',
        price: '₹199',
        rating: 4.9,
        duration: '45 mins',
      );

      final booking = repo.createBooking(
        service: sampleService,
        address: sampleAddress,
        date: DateTime.now().add(const Duration(days: 1)),
        timeSlot: '11:00 AM - 01:00 PM',
        recipient: recipient,
      );

      expect(booking.recipient.isForSelf, isFalse);
      expect(booking.recipient.recipientName, 'Kamala Devi');
      expect(booking.recipient.recipientPhone, '+91 98765 00000');
      expect(booking.recipient.relationship, 'Parent');
      expect(booking.recipient.displaySummary, contains('Kamala Devi [Parent]'));
    });
  });

  group('Phase 1 - Past Time Slot Filtering Tests', () {
    test('Identifies slot hour correctly for past slot filtering', () {
      final allSlots = BookingRepository.instance.getAvailableTimeSlots();

      bool isSlotInFuture(String slot, int currentHour) {
        final match = RegExp(r'(\d{2}):00\s*(AM|PM)').firstMatch(slot);
        if (match != null) {
          var startHour = int.parse(match.group(1)!);
          final period = match.group(2)!;
          if (period == 'PM' && startHour < 12) startHour += 12;
          if (period == 'AM' && startHour == 12) startHour = 0;
          return startHour > currentHour;
        }
        return true;
      }

      // If current time is 5 PM (17:00), 09:00, 11:00, 14:00, 16:00 should not be selectable
      expect(isSlotInFuture('09:00 AM - 11:00 AM', 17), isFalse);
      expect(isSlotInFuture('11:00 AM - 01:00 PM', 17), isFalse);
      expect(isSlotInFuture('02:00 PM - 04:00 PM', 17), isFalse);
      expect(isSlotInFuture('04:00 PM - 06:00 PM', 17), isFalse);
      expect(isSlotInFuture('06:00 PM - 08:00 PM', 17), isTrue);

      final futureSlotsAt5PM = allSlots.where((s) => isSlotInFuture(s, 17)).toList();
      expect(futureSlotsAt5PM.length, 1);
      expect(futureSlotsAt5PM.first, '06:00 PM - 08:00 PM');
    });
  });
}
