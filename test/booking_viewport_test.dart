import 'package:flutter/material.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/fake_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_booking_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';

void main() {
  final backend = FakeBackend();

  setUp(() async {
    backend.reset();
    // The web app books only for a signed-in customer
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'test-token', refreshToken: 'test-refresh');
    AuthRepository.instance.currentUserNotifier.value = const AuthUser(
      id: 'usr-test-900',
      phone: '+919825084623',
      role: 'CUSTOMER',
    );
    ProfileRepository.instance.login(
      profile: UserProfile(
        id: 'usr-test-900',
        name: 'Test Customer',
        email: 'test@fixkaro.com',
        phone: '+91 98250 84623',
        memberSince: DateTime(2025, 1, 1),
      ),
    );
  });

  const testService = PopularService(
    id: 'fan-repair',
    name: 'Ceiling Fan Repair & Motor Fix',
    categoryId: 'electrician',
    price: '₹299',
    rating: 4.8,
    duration: '45 mins',
    description: 'Complete ceiling fan inspection, capacitor replacement and motor repair.',
  );

  testWidgets('CustomerWebBookingView renders at 900px viewport without overflow', (WidgetTester tester) => backend.run(() async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerWebBookingView(service: testService),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Book a Repair'), findsOneWidget);
    expect(find.text('1. Select Service Tier'), findsOneWidget);

    // Advance to Step 1: Address
    await tester.ensureVisible(find.text('Next: Choose Address'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next: Choose Address'));
    await tester.pumpAndSettle();
    expect(find.text('2. Service Address'), findsOneWidget);

    // Enter address details
    await tester.enterText(
      find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('Flat 402')),
      '12A Green Avenue',
    );
    await tester.enterText(
      find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('474001')),
      '110001',
    );
    await tester.enterText(
      find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('City')),
      'Delhi',
    );
    await tester.pumpAndSettle();

    // Advance to Step 2: Schedule
    await tester.ensureVisible(find.text('Next: Choose Date & Time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next: Choose Date & Time'));
    await tester.pumpAndSettle();
    expect(find.text('3. Select Date & Time Slot'), findsOneWidget);

    // Advance to Step 3: Summary
    await tester.ensureVisible(find.text('Next: Review Summary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next: Review Summary'));
    await tester.pumpAndSettle();
    expect(find.text('4. Booking Review & Quote'), findsOneWidget);

    // Confirm booking
    await tester.ensureVisible(find.text('Confirm & Request Professional'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm & Request Professional'));
    await tester.pumpAndSettle();
    expect(find.text('Booking Confirmed!'), findsOneWidget);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }));

  testWidgets('CustomerWebBookingView renders at 320px mobile viewport without overflow', (WidgetTester tester) => backend.run(() async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerWebBookingView(service: testService),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Book a Repair'), findsOneWidget);
    expect(find.text('1. Select Service Tier'), findsOneWidget);

    // Advance to Step 1: Address
    await tester.ensureVisible(find.text('Next: Choose Address'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next: Choose Address'));
    await tester.pumpAndSettle();
    expect(find.text('2. Service Address'), findsOneWidget);

    // Enter address details
    await tester.enterText(
      find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('Flat 402')),
      'Flat 101',
    );
    await tester.enterText(
      find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('474001')),
      '110001',
    );
    await tester.enterText(
      find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('City')),
      'Delhi',
    );
    await tester.pumpAndSettle();

    // Advance to Step 2: Schedule
    await tester.ensureVisible(find.text('Next: Choose Date & Time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next: Choose Date & Time'));
    await tester.pumpAndSettle();
    expect(find.text('3. Select Date & Time Slot'), findsOneWidget);

    // Advance to Step 3: Summary
    await tester.ensureVisible(find.text('Next: Review Summary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next: Review Summary'));
    await tester.pumpAndSettle();
    expect(find.text('4. Booking Review & Quote'), findsOneWidget);

    // Confirm booking
    await tester.ensureVisible(find.text('Confirm & Request Professional'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm & Request Professional'));
    await tester.pumpAndSettle();
    expect(find.text('Booking Confirmed!'), findsOneWidget);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }));
}
