import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await AuthRepository.instance.init();
    ProfileRepository.instance.logout();
    BookingRepository.instance.clearAll();
  });

  tearDown(() async {
    ProfileRepository.instance.logout();
    BookingRepository.instance.clearAll();
  });

  testWidgets('Logged-out user on Profile screen can tap Log In to open CustomerLoginScreen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const FixKaroApp());
    await tester.pumpAndSettle();

    // 1. Navigate to Profile tab (tab 3)
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();

    // 2. Verify logged-out empty state is displayed
    expect(find.text('You are Logged Out'), findsOneWidget);
    final profileLogInBtn = find.widgetWithText(ElevatedButton, 'Log In');
    expect(profileLogInBtn, findsOneWidget);

    // 3. Tap 'Log In' button
    await tester.tap(profileLogInBtn);
    await tester.pumpAndSettle();

    // 4. Verify CustomerLoginScreen is opened
    expect(find.byType(CustomerLoginScreen), findsOneWidget);
    expect(find.text('Customer Login'), findsOneWidget);
    expect(find.text('Verify & Log In'), findsOneWidget);

    // 5. Back navigation pops login screen cleanly
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerLoginScreen), findsNothing);
    expect(find.text('You are Logged Out'), findsOneWidget);
  });

  testWidgets('Logged-out user on Bookings screen can tap Log In to open CustomerLoginScreen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const FixKaroApp());
    await tester.pumpAndSettle();

    // 1. Navigate to Bookings tab (tab 1)
    await tester.tap(find.byIcon(Icons.receipt_long_rounded));
    await tester.pumpAndSettle();

    // 2. Verify logged-out Bookings empty state is displayed
    expect(find.text('Log In to See Bookings'), findsOneWidget);
    final bookingsLogInBtn = find.widgetWithText(ElevatedButton, 'Log In');
    expect(bookingsLogInBtn, findsOneWidget);

    // 3. Tap 'Log In' button
    await tester.tap(bookingsLogInBtn);
    await tester.pumpAndSettle();

    // 4. Verify CustomerLoginScreen is opened
    expect(find.byType(CustomerLoginScreen), findsOneWidget);
    expect(find.text('Customer Login'), findsOneWidget);
    expect(find.text('Verify & Log In'), findsOneWidget);

    // 5. Back navigation pops login screen cleanly
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerLoginScreen), findsNothing);
    expect(find.text('Log In to See Bookings'), findsOneWidget);
  });
}
