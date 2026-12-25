import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_confirmation_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/select_address_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/select_schedule_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/service_details_screen.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/cart/presentation/cart_screen.dart';
import 'package:fixkaro_app/features/cart/presentation/checkout_screen.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_login_screen.dart';
import 'package:fixkaro_app/features/profile/presentation/profile_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_login_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_main_navigation.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_notifications_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_reliability_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_reliability_service.dart';
import 'package:fixkaro_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/real_font.dart';
import 'support/test_catalog.dart';

/// The busiest screens on 320 and 360 dp wide phones with the system font at 1.3x, in English and Hindi.
/// Each screen is scrolled to the end, and every layout overflow is reported with its source line.
/// The app theme, with the font a phone would use filled into the styles that name none (buttons,
/// app bar). Without it those are measured in the test font, whose letters are wide squares.
ThemeData deviceTheme() {
  final theme = FixKaroTheme.lightTheme;
  TextStyle real(TextStyle? style) => (style ?? const TextStyle())
      .copyWith(fontFamily: 'Roboto', fontFamilyFallback: FixKaroTheme.indicFontFamilyFallback);
  ButtonStyle button(ButtonStyle? style) {
    final text = style?.textStyle?.resolve(const {});
    return (style ?? const ButtonStyle()).copyWith(textStyle: WidgetStatePropertyAll(real(text)));
  }

  return theme.copyWith(
    elevatedButtonTheme: ElevatedButtonThemeData(style: button(theme.elevatedButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button(theme.outlinedButtonTheme.style)),
    textButtonTheme: TextButtonThemeData(style: button(theme.textButtonTheme.style)),
    appBarTheme: theme.appBarTheme.copyWith(
      titleTextStyle: theme.appBarTheme.titleTextStyle == null ? null : real(theme.appBarTheme.titleTextStyle),
    ),
  );
}

void main() {
  final list = (jsonDecode(File('test/fixtures/customer/bookings.json').readAsStringSync()) as Map)['data'] as List;
  final booking = BookingModel.fromJson(Map<String, dynamic>.from(list.first as Map));
  final jobJson = <String, dynamic>{
    'id': 'job-small',
    'bookingReference': 'FK-2026-000123',
    'status': 'WORKER_EN_ROUTE',
    'scheduledStartTime': '2030-01-15T04:30:00Z',
    'clientName': 'Ramesh Kumar Chaturvedi',
    'clientPhone': '+919876543210',
    'estimatedEarningsPaise': 1245000,
    'address': {'houseFlat': 'Flat 12, Shanti Apartments', 'streetArea': 'Sector 21, Dwarka', 'city': 'New Delhi', 'pincode': '110075'},
    'items': [
      {'title': 'AC servicing (split, deep clean with jet pump)', 'category': 'Appliance repair', 'quantity': 1, 'unitPricePaise': 59900},
    ],
  };
  final job = WorkerTask.fromBackendJson(jobJson);
  http.runWithClient(
    () => WorkerRepository.instance,
    () => MockClient((req) async => http.Response(
          jsonEncode({'success': true, 'data': req.url.path.endsWith('tasks') || req.url.path.endsWith('jobs') ? [jobJson] : <Object>[]}),
          200,
          headers: {'content-type': 'application/json'},
        )),
  );

  final hindiFont = File('C:/Windows/Fonts/Nirmala.ttc');
  setUpAll(() async {
    await loadRealFont();
    // Roboto has no Devanagari; phones fall back to a Devanagari font, so measure with one
    if (hindiFont.existsSync()) await loadDevanagariFont(hindiFont);
  });

  final screens = <String, Widget Function()>{
    'customer home': () => const HomeScreen(),
    'customer login': () => const CustomerLoginScreen(),
    'service details': () => ServiceDetailsScreen(service: testServices.first),
    'cart': () => const CartScreen(),
    'select address': () => SelectAddressScreen(service: testServices.first),
    'select schedule': () => SelectScheduleScreen(service: testServices.first, address: booking.address),
    'checkout': () => const CheckoutScreen(),
    'booking summary': () => BookingSummaryScreen(
          service: testServices.first,
          address: booking.address,
          date: DateTime(2030, 1, 15),
          timeSlot: '09:00 AM - 11:00 AM',
        ),
    'booking confirmation': () => BookingConfirmationScreen(booking: booking),
    'bookings': () => const Scaffold(body: BookingsListView()),
    'tracking': () => ActiveBookingTrackingScreen(bookingId: booking.id),
    'customer profile': () => const ProfileScreen(),
    'worker login': () => const WorkerLoginScreen(),
    'worker home': () => const WorkerMainNavigation(),
    'worker jobs': () => const WorkerMainNavigation(),
    'worker earnings': () => const WorkerMainNavigation(),
    'worker activity': () => const WorkerMainNavigation(),
    'worker profile': () => const WorkerMainNavigation(),
    'worker job details': () => WorkerTaskDetailsScreen(taskId: job.id),
    'worker notifications': () => const Scaffold(body: WorkerNotificationsView()),
    'worker alert guide': () => const WorkerReliabilityScreen(),
  };
  const workerTabs = {'worker jobs': 1, 'worker earnings': 2, 'worker activity': 3, 'worker profile': 4};

  for (final language in [FixKaroLocalization.english, FixKaroLocalization.hindi]) {
    final hindi = language == FixKaroLocalization.hindi;
    for (final width in [320.0, 360.0]) {
      for (final MapEntry(key: name, value: build) in screens.entries) {
        testWidgets('$name fits ${width.toInt()}dp at 1.3x text ($language)',
            skip: hindi && !hindiFont.existsSync(), (tester) async {
          tester.view.physicalSize = Size(width, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          FixKaroLocalization.instance.currentLanguageNotifier.value = language;
          addTearDown(() => FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.english);
          final signedOut = name.endsWith('login');
          ProfileRepository.instance.isLoggedInNotifier.value = !signedOut;
          WorkerRepository.instance.isLoggedInNotifier.value = !signedOut;
          BookingRepository.instance.bookingsNotifier.value = [booking];
          CartRepository.instance.clearCart();
          CartRepository.instance.addToCart(testServices.first);
          WorkerRepository.instance.tasksNotifier.value = [job];
          // The banner and the guide in their fullest form
          WorkerReliabilityService.instance.statusNotifier.value = const WorkerReliabilityStatus(
            family: WorkerPhoneFamily.samsung,
            batteryOptimised: true,
            notificationsOff: true,
            backgroundRestricted: true,
          );

          final overflows = <String>[];
          final previous = FlutterError.onError;
          FlutterError.onError = (details) {
            final text = details.toString();
            if (text.contains('overflowed')) {
              final line = text.split('\n').firstWhere((l) => l.contains('.dart:'), orElse: () => '');
              overflows.add('${details.exceptionAsString()} $line');
            } else {
              previous?.call(details);
            }
          };
          try {
            await tester.pumpWidget(MaterialApp(
              theme: deviceTheme(),
              locale: Locale(FixKaroLocalization.instance.languageCode),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: build(),
            ));
            await tester.pump(const Duration(seconds: 1));
            final tab = workerTabs[name];
            if (tab != null) {
              await tester.tap(find.byType(NavigationDestination).at(tab));
              await tester.pump(const Duration(seconds: 1));
            }
            // Lazy lists lay out rows only as they come into view
            final vertical = find.byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
            if (vertical.evaluate().isNotEmpty) {
              for (var i = 0; i < 12; i++) {
                await tester.drag(vertical.first, const Offset(0, -350), warnIfMissed: false);
                await tester.pump(const Duration(milliseconds: 300));
              }
            }
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 2));
          } finally {
            FlutterError.onError = previous;
          }
          expect(overflows.toSet(), isEmpty);
        });
      }
    }
  }
}
