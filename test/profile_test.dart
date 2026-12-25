import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/features/home/data/saved_services_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';

void main() {
  setUp(() {
    // Reset to default logged-in state with test fixture before each test
    ProfileRepository.instance.login(
      profile: UserProfile(
        id: 'usr-101',
        name: 'Rishi Kumar',
        email: 'rishi.kumar@fixkaro.com',
        phone: '+91 98765 43210',
        memberSince: DateTime(2025, 1, 15),
      ),
    );
    SavedServicesRepository.instance.clearSaved();
  });


  test('ProfileRepository updates profile and preferences correctly', () {
    final repository = ProfileRepository.instance;

    expect(repository.currentProfile.name, 'Rishi Kumar');

    repository.updateProfile(
      name: 'Rishi V. Kumar',
      email: 'rishi.new@fixkaro.com',
      phone: '+91 99999 88888',
    );

    expect(repository.currentProfile.name, 'Rishi V. Kumar');
    expect(repository.currentProfile.email, 'rishi.new@fixkaro.com');
    expect(repository.currentProfile.phone, '+91 99999 88888');

    repository.updatePreferences(
      notificationsEnabled: false,
      preferredLanguage: 'Hindi',
      preferredLocation: 'Bengaluru',
    );

    expect(repository.currentProfile.notificationsEnabled, isFalse);
    expect(repository.currentProfile.preferredLanguage, 'Hindi');
    expect(repository.currentProfile.preferredLocation, 'Bengaluru');
  });

  testWidgets('Profile tab displays user header, account options, support, legal, and logout',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const FixKaroApp());
    await tester.pumpAndSettle();

    // Switch to Profile tab (tab 3)
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();

    // Verify Profile header details
    expect(find.text('Rishi Kumar'), findsOneWidget);
    expect(find.text('+91 98765 43210'), findsOneWidget);

    // Verify sections exist
    expect(find.text('Account'), findsWidgets);
    expect(find.text('Preferences'), findsWidgets);
    expect(find.text('Support'), findsWidgets);
    expect(find.text('Legal'), findsWidgets);
    expect(find.text('Logout'), findsOneWidget);

    // Verify saved addresses tile
    expect(find.text('Saved Addresses'), findsOneWidget);

    // Tap Saved Addresses to open bottom sheet
    await tester.tap(find.text('Saved Addresses'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Vasant Kunj'), findsOneWidget);

    // Close address sheet by tapping Add New Address or dragging down/tapping backdrop
    await tester.tap(find.text('Add New Address'));
    await tester.pumpAndSettle();

    expect(find.text('House / Flat / Block No. *'), findsOneWidget);
  });

  testWidgets('Edit Profile sheet updates user name on submit',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const FixKaroApp());
    await tester.pumpAndSettle();

    // Switch to Profile tab
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();

    // Tap Edit button
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Profile'), findsOneWidget);

    // Change name
    final nameField = find.widgetWithText(TextField, 'Rishi Kumar');
    await tester.enterText(nameField, 'Rishi Verma');
    await tester.pump();

    // Tap Save Changes
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(find.text('Rishi Verma'), findsOneWidget);
  });

  testWidgets('Logout confirmation logs user out and allows logging back in',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const FixKaroApp());
    await tester.pumpAndSettle();

    // Switch to Profile tab
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();

    // Scroll to Logout button if needed and tap it
    final logoutTile = find.text('Logout');
    await tester.ensureVisible(logoutTile);
    await tester.tap(logoutTile);
    await tester.pumpAndSettle();

    // Verify Logout dialog
    expect(find.text('Are you sure you want to log out of FixKaro?'), findsOneWidget);

    // Confirm logout
    final logoutConfirmButton = find.widgetWithText(ElevatedButton, 'Log Out');
    await tester.tap(logoutConfirmButton);
    await tester.pumpAndSettle();

    // Verify logged-out empty state
    expect(find.text('You are Logged Out'), findsOneWidget);
    expect(find.text('Log In'), findsOneWidget);

    // Tap Log In button
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();

    // Verify Customer Login Dialog appeared
    expect(find.text('Customer Login'), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget);
  });


  testWidgets('Opening Notifications screen from Profile opens preferences and empty state',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const FixKaroApp());
    await tester.pumpAndSettle();

    // Switch to Profile tab
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();

    // Tap Notifications tile under Preferences
    final notificationsTile = find.text('Notifications');
    await tester.ensureVisible(notificationsTile.first);
    await tester.tap(notificationsTile.first);
    await tester.pumpAndSettle();

    // Verify Notifications screen opened
    expect(find.text('Notification Preferences'), findsOneWidget);
    // The test binding answers every request with 400: a failed read, not "no notifications"
    expect(find.byKey(const Key('notifications_load_failed')), findsOneWidget);
    expect(find.text('No Notifications Yet'), findsNothing);
  });

  testWidgets('Saving, unsaving a service, and viewing in Saved tab',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const FixKaroApp());
    await tester.pumpAndSettle();

    // 1. Verify Saved sheet empty state initially
    final savedAppBarBtn = find.descendant(
      of: find.byType(AppBar),
      matching: find.widgetWithIcon(IconButton, Icons.favorite_border_rounded),
    );
    await tester.tap(savedAppBarBtn);
    await tester.pumpAndSettle();

    expect(find.text('No saved services'), findsOneWidget);

    // 2. Close sheet and save the first service
    Navigator.of(tester.element(find.text('No saved services'))).pop();
    await tester.pumpAndSettle();

    // Save service directly or via repo to test the saved sheet workflow
    SavedServicesRepository.instance.saveService(
      const HomeRepository().getPopularServices().first,
    );
    await tester.pumpAndSettle();

    // 3. Open Saved Services sheet and verify saved service is listed
    await tester.tap(savedAppBarBtn);
    await tester.pumpAndSettle();

    expect(find.text('Tap & Pipe Repair'), findsWidgets);

    // 4. Unsave service from the Saved sheet
    final filledHeartButton = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byIcon(Icons.favorite_rounded),
    ).first;
    await tester.tap(filledHeartButton);
    await tester.pumpAndSettle();

    // 5. Verify empty state returns
    expect(find.text('No saved services'), findsOneWidget);
  });
}
