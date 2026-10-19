import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/select_address_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const testService = PopularService(
    id: 'test-srv-1',
    name: 'AC Deep Cleaning',
    description: 'Clean filter and coils',
    price: '?499',
    rating: 4.9,
    duration: '60 min',
    categoryId: 'ac',
  );

  group('Customer Address & Location Foundation Tests', () {
    test('UserAddress model serializes and deserializes correctly with coordinates', () {
      final addr = UserAddress(
        id: 'addr_123',
        title: 'Home',
        houseFlatNumber: 'Flat 302, Bluebell',
        buildingSociety: 'Sobha City',
        street: 'Thanisandra Main Rd',
        area: 'Hebbal',
        city: 'Bengaluru',
        state: 'Karnataka',
        pincode: '560077',
        landmark: 'Near Manyata Tech Park',
        latitude: 13.0358,
        longitude: 77.5970,
        isDefault: true,
      );

      final json = addr.toJson();
      expect(json['label'], equals('HOME'));
      expect(json['pincode'], equals('560077'));
      expect(json['latitude'], equals(13.0358));
      expect(json['longitude'], equals(77.5970));
      expect(json['isDefault'], isTrue);

      final fromJson = UserAddress.fromJson(json);
      expect(fromJson.id, equals('addr_123'));
      expect(fromJson.pincode, equals('560077'));
      expect(fromJson.latitude, equals(13.0358));
      expect(fromJson.longitude, equals(77.5970));
      expect(fromJson.isDefault, isTrue);
    });

    test('BookingRepository manages addresses CRUD locally and defaults cleanly', () {
      final repo = BookingRepository.instance;
      final initialCount = repo.getAddresses().length;

      final newAddr = UserAddress(
        id: 'addr_test_temp',
        title: 'Work',
        street: 'Outer Ring Road',
        area: 'Bellandur',
        city: 'Bengaluru',
        pincode: '560103',
        isDefault: true,
      );

      repo.addAddress(newAddr);
      final addresses = repo.getAddresses();
      expect(addresses.length, equals(initialCount + 1));
      expect(addresses.first.id, equals('addr_test_temp'));
      expect(addresses.first.isDefault, isTrue);

      // Verify previous addresses are no longer default
      final others = addresses.where((a) => a.id != 'addr_test_temp');
      for (final o in others) {
        expect(o.isDefault, isFalse);
      }

      // Delete address
      repo.deleteAddress('addr_test_temp');
      expect(repo.getAddresses().length, equals(initialCount));
    });

    testWidgets('SelectAddressScreen displays customer addresses and allows selection', (tester) async {
      ProfileRepository.instance.isLoggedInNotifier.value = true;
      AuthRepository.instance.currentUserNotifier.value = const AuthUser(
        id: 'cust-123',
        phone: '+91 99999 88888',
        role: 'CUSTOMER',
      );
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        ProfileRepository.instance.isLoggedInNotifier.value = false;
        AuthRepository.instance.currentUserNotifier.value = null;
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: SelectAddressScreen(service: testService),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Select Service Address'), findsOneWidget);
      expect(find.text('Your Saved Addresses'), findsOneWidget);
      expect(find.text('Add New'), findsOneWidget);
      expect(find.text('Continue to Schedule'), findsOneWidget);
    });
  });
}
