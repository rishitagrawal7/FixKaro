import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/presentation/service_maintenance_calendar_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/service_passport_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/saved_service_bundles_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/customer_preference_profile_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/trust_worker_verification_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Customer 5 New Features Unit & Widget Tests', () {
    test('BookingRepository maintenance calendar fetch and toggle', () async {
      final repo = BookingRepository.instance;
      final cal = await repo.fetchMaintenanceCalendar();

      expect(cal['items'], isA<List>());
      final items = cal['items'] as List;
      expect(items.isNotEmpty, isTrue);

      final first = items.first as Map<String, dynamic>;
      expect(first['serviceTitle'], isNotNull);
      expect(first['recommendedNextServiceDate'], isNotNull);
      expect(first['canBookAgain'], isTrue);

      await repo.toggleMaintenanceReminder('srv-ac-deep', false);
    });

    test('BookingRepository service passport retrieval with verified warranty and stamp', () async {
      final repo = BookingRepository.instance;
      final passport = await repo.fetchServicePassport();

      expect(passport['records'], isA<List>());
      final recs = passport['records'] as List;
      expect(recs.isNotEmpty, isTrue);

      final record = recs.first as Map<String, dynamic>;
      expect(record['passportRecordId'], contains('PASS'));
      expect(record['propertyAddress'], isNotEmpty);
      expect(record['warrantyStatus'], isNotNull);
      expect(record['verifiedStamp'], contains('FIXKARO'));
    });

    test('BookingRepository saved bundles fetch and delete', () async {
      final repo = BookingRepository.instance;
      final bundles = await repo.fetchSavedBundles();

      expect(bundles, isA<List>());
      expect(bundles.isNotEmpty, isTrue);

      final b = bundles.first as Map<String, dynamic>;
      expect(b['catalogEstimatedTotalRupees'], isNotNull);
      expect(b['items'], isA<List>());

      await repo.deleteSavedBundle('BNDL-SEASON-01');
    });

    test('BookingRepository preference profile get and update', () async {
      final repo = BookingRepository.instance;
      final prefs = await repo.fetchPreferenceProfile();

      expect(prefs['appointmentTimePreference'], isNotNull);
      expect(prefs['communicationPreference'], isNotNull);

      await repo.updatePreferenceProfile({
        'petsAtHome': true,
        'petNotes': 'Friendly retriever',
      });
    });

    test('BookingRepository worker verification safe public data and reporting', () async {
      final repo = BookingRepository.instance;
      final v = await repo.verifyAssignedWorker('worker-test-1');

      expect(v['isIdentityVerified'], isTrue);
      expect(v['reliabilityScore'], equals(94));
      expect(v['verificationTier'], isNotNull);

      await repo.reportSuspiciousWorker(
        'worker-test-1',
        reason: 'UNPROFESSIONAL',
        description: 'Demanded cash payment outside app',
      );
    });

    testWidgets('ServiceMaintenanceCalendarScreen renders cycles and book again', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ServiceMaintenanceCalendarScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Maintenance Calendar'), findsOneWidget);
      expect(find.text('Preventive Home Health'), findsOneWidget);
      expect(find.textContaining('Last Serviced'), findsWidgets);
      expect(find.text('Book Again'), findsWidgets);
    });

    testWidgets('ServicePassportScreen renders property maintenance header', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ServicePassportScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Digital Property Service Passport'), findsOneWidget);
      expect(find.text('FIXKARO PASSPORT'), findsOneWidget);
      expect(find.text('Certified Service Records'), findsOneWidget);
    });

    testWidgets('SavedServiceBundlesScreen renders live catalog estimate and booking action', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: SavedServiceBundlesScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saved Service Bundles'), findsOneWidget);
      expect(find.textContaining('Catalog Total (Live)'), findsOneWidget);
      expect(find.text('Book Bundle'), findsOneWidget);
    });

    testWidgets('CustomerPreferenceProfileScreen renders preference fields and save button', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(home: CustomerPreferenceProfileScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Service Preference Profile'), findsOneWidget);
      expect(find.text('Preferred Arrival Window'), findsOneWidget);
      expect(find.text('Save Service Preferences'), findsOneWidget);
    });

    testWidgets('TrustWorkerVerificationScreen displays safe badges and report button', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: TrustWorkerVerificationScreen(workerId: 'worker-pro-99'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Professional Verification'), findsOneWidget);
      expect(find.text('Customer Rating'), findsOneWidget);
      expect(find.text('Reliability Score'), findsOneWidget);
      expect(find.textContaining('FixKaro Privacy Guarantee'), findsOneWidget);
    });
  });
}
