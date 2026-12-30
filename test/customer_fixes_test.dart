// The customer fixes of #128 that had no test of their own.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/pdf_receipt_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/payment_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/address_form_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_receipt_dialog.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_tracking_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/chat_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/help_cards.dart';
import 'package:fixkaro_app/features/booking/presentation/map_location_picker_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/select_address_screen.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/cart/presentation/cart_screen.dart';
import 'package:fixkaro_app/features/cart/presentation/checkout_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_login_screen.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_support_screen.dart';
import 'package:fixkaro_app/features/profile/services/customer_fcm_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

const _service = PopularService(
  id: 'deep-clean',
  name: 'Full Home Deep Cleaning',
  description: 'Deep cleaning service',
  price: 'Starting ₹1499',
  rating: 4.9,
  duration: '120 min',
  categoryId: 'cleaning',
);
const _address = UserAddress(
  id: 'addr-1',
  title: 'Home',
  houseFlatNumber: 'Flat 3',
  street: 'Main Road',
  area: 'Lashkar',
  city: 'Gwalior',
  pincode: '474001',
);

class _Gps extends GeolocatorPlatform with MockPlatformInterfaceMixin {
  bool enabled = true;
  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async => Position(
        latitude: 26.2,
        longitude: 78.17,
        timestamp: DateTime(2027),
        accuracy: 5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
}

/// Each path suffix answers with its data; a status number answers with that error.
MockClient _server(Map<String, Object> answers, {List<String>? calls, Map<String, Completer<void>>? holds}) =>
    MockClient((request) async {
      final path = request.url.path;
      calls?.add('${request.method} $path');
      if (request.url.host == 'api.postalpincode.in') {
        return http.Response(
            jsonEncode([
              {
                'Status': 'Success',
                'PostOffice': [
                  {'Name': 'Lashkar', 'District': 'Gwalior', 'State': 'Madhya Pradesh'},
                ],
              }
            ]),
            200);
      }
      for (final entry in holds?.entries ?? const <MapEntry<String, Completer<void>>>[]) {
        if (path.endsWith(entry.key)) await entry.value.future;
      }
      for (final entry in answers.entries) {
        if (!path.endsWith(entry.key)) continue;
        final status = entry.value is int ? entry.value as int : 200;
        return http.Response(
          jsonEncode(status == 200
              ? {'success': true, 'data': entry.value}
              : {'success': false, 'error': {'code': 'NOT_FOUND', 'message': 'no'}}),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{"success":false,"error":{"code":"NOT_FOUND","message":"no"}}', 404);
    });

Future<void> _serve(Map<String, Object> answers, Future<void> Function() body,
        {List<String>? calls, Map<String, Completer<void>>? holds}) =>
    http.runWithClient(body, () => _server(answers, calls: calls, holds: holds));

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _show(WidgetTester tester, Widget child) async {
  _tall(tester);
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

/// The tracking and chat screens poll: never settle, just let the first answers land.
Future<void> _beat(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

BookingModel _booking([List<BookingStatus> path = const []]) {
  final repo = BookingRepository.instance;
  repo.bookingsNotifier.value = [];
  final booking = repo.createBooking(
      service: _service, address: _address, date: DateTime.now(), timeSlot: '09:00 AM - 11:00 AM');
  for (final status in path) {
    repo.updateBookingStatus(booking.id, status);
  }
  return repo.bookingsNotifier.value.firstWhere((b) => b.id == booking.id);
}

const _assigned = [BookingStatus.searchingForProfessional, BookingStatus.professionalAssigned];
const _completed = [
  ..._assigned,
  BookingStatus.professionalAccepted,
  BookingStatus.onTheWay,
  BookingStatus.arrived,
  BookingStatus.serviceStarted,
  BookingStatus.serviceCompleted,
];

Future<void> _openPinSheet(WidgetTester tester) async {
  await _show(tester, const HomeScreen());
  await tester.tap(find.byIcon(Icons.location_on_rounded).first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, '474001');
  await tester.pumpAndSettle(const Duration(seconds: 1));
}

void main() {
  setUp(() => GeolocatorPlatform.instance = _Gps());
  tearDown(() {
    FeatureFlagService.instance.setForTesting({});
    BookingRepository.instance.bookingsNotifier.value = [];
  });

  final confirmPin = find.widgetWithText(ElevatedButton, tr('home.confirm_location', {'city': 'Gwalior'}));

  testWidgets('a PIN we do not serve is refused', (tester) async {
    await _serve({'/service-areas/474001': 404}, () async {
      await _openPinSheet(tester);
      await tester.tap(confirmPin);
      await tester.pumpAndSettle();
    });
    expect(find.text(tr('area.pin_not_served', {'pincode': '474001'})), findsOneWidget);
    expect(confirmPin, findsOneWidget, reason: 'the sheet stays open');
  });

  testWidgets('a double tap on Confirm PIN closes only the sheet', (tester) async {
    final hold = Completer<void>();
    await _serve({'/service-areas/474001': {'isServiceable': true}}, () async {
      await _openPinSheet(tester);
      await tester.tap(confirmPin);
      await tester.tap(confirmPin);
      hold.complete();
      await tester.pumpAndSettle();
    }, holds: {'/service-areas/474001': hold});
    expect(confirmPin, findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('a guest is asked to sign in before checkout', (tester) async {
    CartRepository.instance.addToCart(_service);
    addTearDown(CartRepository.instance.clearCart);
    await _show(tester, const CartScreen());
    await tester.tap(find.text(tr('cart.proceed_to_checkout')));
    await tester.pumpAndSettle();
    expect(find.byType(CustomerLoginScreen), findsOneWidget);
    expect(find.byType(CheckoutScreen), findsNothing);
  });

  test('prices say tax is extra, and Terms match the cancel rule, in both languages', () {
    expect(tr('home.starting_from'), contains('tax'));
    expect(tr('service_details.price', {'_quantity': 1}), contains('tax'));
    expect(commonStrings['en']!['legal_terms_body'], contains('{cancel_rules}'));
    expect(commonStrings['en']!['cancel_rule.free'], contains('free until your professional is on the way'));
    expect(commonStrings['hi']!['legal_terms_body'], isNot(contains('रास्ते में नहीं')));
  });

  testWidgets('map: a guessed pin opens on Gwalior and cannot be confirmed', (tester) async {
    final confirm = find.widgetWithText(ElevatedButton, tr('map_location_picker.confirm_service_location'));
    final gps = _Gps()..enabled = false;
    GeolocatorPlatform.instance = gps;
    await _serve(const {}, () async {
      await _show(tester, const MapLocationPickerScreen());
      final camera = tester.widget<GoogleMap>(find.byType(GoogleMap)).initialCameraPosition;
      expect(camera.target.latitude, closeTo(26.22, 0.01));
      expect(tester.widget<ElevatedButton>(confirm).onPressed, isNull);

      // GPS finds the spot: enough on its own, even with no camera movement
      gps.enabled = true;
      await tester.tap(find.byTooltip(tr('map_location_picker.my_current_location')));
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(confirm).onPressed, isNotNull);
    });
  });

  testWidgets('address form: GPS with no city name says the spot was saved', (tester) async {
    await _show(tester, const Scaffold(body: AddressFormSheet()));
    await tester.tap(find.textContaining('GPS').first);
    await tester.pumpAndSettle();
    expect(find.text(tr('address_form.gps_saved_type_city')), findsOneWidget);
  });

  testWidgets('tracking shows help, the slow search notice and the real reference', (tester) async {
    final booking = _booking([BookingStatus.searchingForProfessional]);
    BookingRepository.instance.bookingsNotifier.value = [
      booking.copyWith(createdAt: DateTime.now().subtract(const Duration(minutes: 20)), bookingReference: 'FK-TEST-77'),
    ];
    await _serve(const {}, () async {
      _tall(tester);
      await tester.pumpWidget(MaterialApp(home: ActiveBookingTrackingScreen(bookingId: booking.id)));
      await _beat(tester);
      expect(find.byKey(const Key('booking_help_card')), findsOneWidget);
      expect(find.byKey(const Key('slow_search_notice')), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, tr('active_booking_tracking.full_view')));
      await _beat(tester);
      expect(find.descendant(of: find.byType(BookingTrackingSheet), matching: find.textContaining('FK-TEST-77')),
          findsWidgets);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('help card: change booking and "professional did not come"', (tester) async {
    final calls = <String>[];
    await _serve({'/report-no-show': {'status': 'ASSIGNING_WORKER'}}, () async {
      await _show(tester, Scaffold(body: BookingHelpCard(booking: _booking(_assigned))));
      expect(find.byKey(const Key('help_change_booking')), findsOneWidget);
      await tester.tap(find.byKey(const Key('help_no_show')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, tr('booking_tracking.report')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('help_change_booking')));
      await tester.pumpAndSettle();
      expect(find.byType(BookingsListView), findsOneWidget);
    }, calls: calls);
    expect(calls.where((c) => c.startsWith('POST') && c.contains('no-show')), hasLength(1));
  });

  testWidgets('a professional with no name does not crash tracking', (tester) async {
    final booking = _booking(_assigned);
    BookingRepository.instance.bookingsNotifier.value = [
      booking.copyWith(
          assignedProfessional:
              const AssignedProfessional(id: 'p1', name: '', phone: '', rating: 0, completedJobs: 0)),
    ];
    await _serve(const {}, () async {
      _tall(tester);
      await tester.pumpWidget(MaterialApp(home: ActiveBookingTrackingScreen(bookingId: booking.id)));
      await _beat(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('?'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('cash only: no pay-online button on tracking or retry in My Bookings', (tester) async {
    final booking = _booking(_completed);
    await _serve(const {}, () async {
      _tall(tester);
      await tester.pumpWidget(MaterialApp(home: ActiveBookingTrackingScreen(bookingId: booking.id)));
      await _beat(tester);
      expect(find.byKey(const Key('tracking_pay_online')), findsNothing);
      await tester.pumpWidget(const SizedBox());

      BookingRepository.instance.bookingsNotifier.value = [booking.copyWith(paymentStatus: 'Payment Failed')];
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: BookingsListView())));
      await _beat(tester);
      expect(find.text(tr('bookings_list.retry_payment')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('cash only: the booking summary offers one way to pay, and help', (tester) async {
    await _serve(const {}, () async {
      await _show(
          tester,
          BookingSummaryScreen(
            service: _service,
            address: _address,
            date: DateTime(2027, 1, 5),
            timeSlot: '09:00 AM - 11:00 AM',
            recipient: const BookingRecipient(),
            instructions: const SpecialInstructions(),
          ));
    });
    expect(find.byType(RadioListTile<PaymentMethodType>), findsOneWidget);
    expect(find.byKey(const Key('help_action')), findsOneWidget);
    await tester.tap(find.byKey(const Key('help_action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('help_contacts')), findsOneWidget);
  });

  testWidgets('support is reachable from sign-in and address choice', (tester) async {
    await _show(tester, const CustomerLoginScreen());
    expect(find.byKey(const Key('help_contacts')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _serve(const {}, () => _show(tester, const SelectAddressScreen(service: _service)));
    expect(find.byKey(const Key('help_action'), skipOffstage: false), findsOneWidget);
  });

  testWidgets('My Bookings shows the payment status of a finished job', (tester) async {
    _booking(_completed);
    await _serve(const {}, () async {
      _tall(tester);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: BookingsListView())));
      await _beat(tester);
      expect(find.byKey(const Key('booking_payment_status')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('an unpaid booking is a summary, not a receipt', (tester) async {
    final unpaid = _booking(_completed);
    final paid = unpaid.copyWith(paymentStatus: 'Paid in Cash');
    String pdf(BookingModel b) => latin1.decode(PdfReceiptService.generateReceiptPdfBytes(b));
    expect(pdf(unpaid), allOf(contains('(Booking Summary)'), contains('This is not a receipt or a GST invoice')));
    expect(pdf(paid), allOf(contains('(Service Receipt)'), isNot(contains('not paid yet'))));
    await _show(tester, Scaffold(body: BookingReceiptDialog(booking: unpaid)));
    expect(find.text(tr('booking_receipt.booking_summary_title')), findsOneWidget);
  });

  testWidgets('chat shows photos, and a broken one does not break the chat', (tester) async {
    const png = 'data:image/png;base64,'
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
    final booking = _booking(_assigned);
    await _serve({
      '/messages': [
        {'senderRole': 'WORKER', 'messageText': 'see this', 'attachmentUrl': png},
        {'senderRole': 'WORKER', 'messageText': 'and this', 'attachmentUrl': 'data:image/png;base64,%%%'},
      ],
    }, () async {
      _tall(tester);
      await tester.pumpWidget(MaterialApp(home: ChatScreen(booking: booking)));
      await _beat(tester);
      expect(find.byKey(const Key('chat_photo')), findsNWidgets(2));
      expect(find.text('and this'), findsOneWidget);
      tester.takeException(); // the broken picture's decode error, shown as an icon
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('a failed warranty lookup keeps the tickets, and is an error with none', (tester) async {
    Future<dynamic> fail() async => throw Exception('down');
    await _show(
        tester,
        Scaffold(
          body: CustomerTicketsTab(
              loadTickets: () async => {
                    'tickets': [
                      {'subject': 'Old complaint', 'status': 'OPEN'},
                    ],
                  },
              loadClaims: fail),
        ));
    expect(find.text('Old complaint'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, Scaffold(body: CustomerTicketsTab(loadTickets: () async => {'tickets': []}, loadClaims: fail)));
    expect(find.byKey(const Key('tickets_error')), findsOneWidget);
  });

  testWidgets('cart custom time is written the same on a 24-hour phone', (tester) async {
    CartRepository.instance.clearCart();
    CartRepository.instance.addToCart(_service, selectedOption: 'Custom time test');
    addTearDown(CartRepository.instance.clearCart);
    await _serve(const {}, () async {
      _tall(tester);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
        home: const CheckoutScreen(),
      ));
      await tester.pumpAndSettle();
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final day = find.byWidgetPredicate((w) => w is ChoiceChip && (w.label as Text).data!.startsWith('${tomorrow.day} '));
      if (day.evaluate().isNotEmpty) await tester.tap(day.first);
      await tester.tap(find.text(tr('checkout.custom_time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.textContaining('10:00 AM'), findsWidgets);
    });
  });

  testWidgets('a push that arrives with the app open is shown', (tester) async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    await tester.pumpWidget(MaterialApp(navigatorKey: FixKaroApp.navigatorKey, home: const Scaffold()));
    CustomerFcmService.instance.showForegroundBanner(
        const RemoteMessage(notification: RemoteNotification(title: 'Booking update', body: 'On the way')));
    await tester.pump();
    expect(find.byKey(const Key('push_banner')), findsOneWidget);
    // The message handler itself needs a live Firebase stream, so check that it calls the banner
    final source = File('lib/features/profile/services/customer_fcm_service.dart').readAsStringSync();
    expect(source, matches(RegExp(r'syncBookingsFromBackend\(\);\s+showForegroundBanner\(message\);')));
  });
}
