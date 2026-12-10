import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/services/app_config_service.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/warranty_claim_sheet.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/presentation/service_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_server.dart';

/// Real server responses, saved by backend/tests/customer_contract.test.ts.
Object fixture(String name) =>
    (jsonDecode(File('test/fixtures/customer/$name.json').readAsStringSync()) as Map)['data'] as Object;

void main() {
  final repo = BookingRepository.instance;
  final raw = (fixture('bookings') as List).first as Map;
  final id = raw['id'] as String;

  setUp(() => repo.bookingsNotifier.value = []);

  test('booking history shows what the server sent', () => withServer({'/bookings': fixture('bookings')}, () async {
        await repo.syncBookingsFromBackend();
        final booking = repo.bookingsNotifier.value.single;
        expect(booking.displayReference, raw['bookingReference']);
        expect(booking.service.name, startsWith('Contract Tap Repair'));
        expect(booking.statusEnum, BookingStatus.professionalAssigned);
        expect(booking.address.fullAddress, contains('Phool Bagh'));
        expect(booking.address.city, 'Gwalior');
        expect(booking.basePrice, 1198);
        expect(booking.tax, 215.64);
        expect(booking.totalPrice, (raw['totalPaise'] as num) / 100);
        expect(booking.basePrice + booking.tax + booking.expressFee - booking.discountAmount, closeTo(booking.totalPrice, 0.01));
        expect(booking.assignedProfessional!.name, 'Ramesh Contract');
        expect(booking.assignedProfessional!.rating, 4.6);
        expect(booking.timeSlot, matches(r'^\d\d:\d\d [AP]M - \d\d:\d\d [AP]M$'));
      }));

  test('a live job refreshes its codes and professional', () => withServer({
        '/bookings/$id': fixture('booking'),
        '/bookings/$id/tracking': fixture('tracking'),
      }, () async {
        expect(await repo.refreshLiveBooking(id), isNotNull);
        final booking = repo.bookingsNotifier.value.single;
        expect(booking.effectiveStartOtp, matches(r'^\d{4}$'));
        expect(booking.assignedProfessional!.completedJobs, 12);
      }));

  test('the price shown is the price charged', () => withServer({
        '/bookings/quote': fixture('quote'),
        '/bookings': fixture('booking_created'),
      }, () async {
        final quote = await repo.fetchBookingQuoteFromApi(items: const [], addressId: 'a');
        final created = BookingModel.fromJson(await repo.createBookingFromApi(
          items: const [],
          addressId: 'a',
          scheduledStartTime: DateTime.now(),
        ));
        expect(quote.toBreakdown().totalAmount, created.totalPrice);
        expect(quote.isExpressSupported, isTrue);
        expect(quote.toBreakdown().expressFee, created.expressFee);
      }));

  test('services carry their own content and no made-up rating', () => withServer({'/services': fixture('services')}, () async {
        final service = (await const HomeRepository().fetchServicesFromApi(categoryId: 'x')).single;
        expect(service.price, '₹599');
        expect(service.rating, 0);
        expect(service.inclusions, ['Labour', 'Leak test']);
        expect(service.exclusions, ['Spare parts']);
        expect(service.faqs.single['question'], 'Is it covered?');
      }));

  testWidgets('a service page shows that content', (tester) => withServer({'/services': fixture('services')}, () async {
        final service = (await const HomeRepository().fetchServicesFromApi(categoryId: 'x')).single;
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: ServiceContent(service: service))));
        expect(find.text('Leak test'), findsOneWidget);
        expect(find.text('Spare parts'), findsOneWidget);
        expect(find.textContaining('For 30 days.', findRichText: true), findsOneWidget);
      }));

  test('admin settings and feature flags reach the app', () => withServer({
        '/app-config/customer_app': {
          'app': 'CUSTOMER_APP',
          'version': 1,
          'config': {'maintenanceMode': true, 'maintenanceMessage': 'Back soon', 'support': {'phone': '+910000000000'}},
        },
        '/config/flags': [
          {'key': 'new_bookings_enabled', 'label': 'New Bookings', 'category': 'BOOKING', 'enabled': false, 'metadata': {}},
        ],
      }, () async {
        final config = AppConfigService.instance;
        addTearDown(() => config.isMaintenanceActiveNotifier.value = false);
        await config.initialize();
        expect(config.isMaintenanceActiveNotifier.value, isTrue);
        expect(config.currentConfig!['maintenanceMessage'], 'Back soon');
        await FeatureFlagService.instance.refresh();
        expect(FeatureFlagService.instance.initialized, isTrue);
      }));

  testWidgets('a warranty claim goes to the server', (tester) => withServer({
        '/warranty-eligibility': fixture('warranty_eligibility'),
        '/warranty-claims': fixture('warranty_claim'),
      }, () async {
        final booking = BookingModel.fromJson(Map<String, dynamic>.from(raw));
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: WarrantyClaimSheet(booking: booking))));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'The tap is leaking again.');
        await tester.tap(find.text('Submit Warranty Claim'));
        await tester.pumpAndSettle();
        expect(find.textContaining((fixture('warranty_claim') as Map)['id'] as String), findsOneWidget);
      }));
}
