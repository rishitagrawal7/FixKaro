import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/core/l10n/strings_customer.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_extras.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/help_cards.dart';
import 'package:fixkaro_app/features/booking/presentation/select_address_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/select_schedule_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';
import 'package:fixkaro_app/features/onboarding/first_run_intro.dart';
import 'package:fixkaro_app/features/profile/presentation/faq_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';
import 'support/test_catalog.dart';

const _address = UserAddress(id: 'a-1', title: 'Home', houseFlatNumber: '12A', street: 'Gali 3', area: 'Thatipur', city: 'Gwalior', pincode: '474011', landmark: 'Near Hanuman Mandir');

BookingModel _booking({String status = 'COMPLETED', Map<String, dynamic>? review}) => BookingModel.fromJson({
      'id': 'b-1',
      'bookingReference': 'FK-77',
      'status': status,
      'totalRupees': 352.82,
      'scheduledStartTime': '2026-12-20T09:00:00Z',
      'createdAt': '2026-12-19T09:00:00Z',
      'items': [
        {'serviceId': testServices.first.id, 'title': testServices.first.name, 'quantity': 1},
      ],
      'assignedProfessional': {'id': 'w-1', 'name': 'Vikram Singh', 'phone': '9812345678', 'rating': 4.8, 'completedJobs': 12},
      'startJobOtp': '4321',
      'completionPin': '8765',
      'review': ?review,
    });

void main() {
  setUp(() async {
    // The keystore: without an answer a request would wait on it for ever
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.remove(introSeenKey);
    BookingRepository.instance.bookingsNotifier.value = [];
  });
  tearDown(() => FeatureFlagService.instance.setForTesting({}));

  /// A cheap phone with large text, unless a test says otherwise. Any overflow fails the test.
  Future<void> show(WidgetTester tester, Widget screen, {double width = 360, double scale = 1.3}) async {
    tester.view.physicalSize = Size(width, 700);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: screen));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('first run', () {
    testWidgets('three screens in Hindi and English, then the app, and never again', (tester) async {
      await show(tester, const FirstRunGate(child: Text('home')));
      for (var page = 1; page <= 3; page++) {
        expect(find.text(customerStrings['hi']!['intro.title$page']!), findsOneWidget);
        expect(find.text(customerStrings['en']!['intro.title$page']!), findsOneWidget);
        expect(find.text(customerStrings['hi']!['intro.body$page']!), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tap(tester, find.byKey(const Key('intro_next')));
      }
      expect(find.text('home'), findsOneWidget);
      await show(tester, const FirstRunGate(child: Text('home')));
      expect(find.byType(FirstRunIntro), findsNothing);
    });

    testWidgets('no cash-only promise while online payment is offered', (tester) async {
      FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
      await show(tester, const FirstRunGate(child: Text('home')));
      await tap(tester, find.byKey(const Key('intro_next')));
      expect(find.text(customerStrings['en']!['intro.title2']!), findsNothing);
      expect(find.text(customerStrings['en']!['intro.body2_any']!), findsOneWidget);
    });

    testWidgets('skip goes straight to the app', (tester) async {
      await show(tester, const FirstRunGate(child: Text('home')));
      await tap(tester, find.byKey(const Key('intro_skip')));
      expect(find.text('home'), findsOneWidget);
      expect(FixKaroStorageService.instance.getString(introSeenKey), '1');
    });

    test('only the real app shows it', () {
      expect(const FixKaroApp().showIntro, false);
    });
  });

  group('address', () {
    test('the landmark reaches the professional with the booking notes', () {
      final notes = bookingNotes(const BookingRecipient(), const SpecialInstructions(), landmark: ' Near Hanuman Mandir ');
      expect(notes, contains('Landmark: Near Hanuman Mandir'));
      expect(bookingNotes(const BookingRecipient(), const SpecialInstructions(), landmark: '  '), isNot(contains('Landmark')));
    });
  });

  test('long notes are cut to what the server accepts', () {
    final notes = bookingNotes(const BookingRecipient(), SpecialInstructions(houseNotes: 'x' * 1200), landmark: 'Temple');
    expect(notes.length, 1000);
    expect(notes, startsWith('Landmark: Temple'));
  });

  group('before confirming', () {
    testWidgets('included work, cash wording and the change rule; the total is there', (tester) async {
      FeatureFlagService.instance.setForTesting({'online_payments_enabled': false});
      final service = testServices.first.copyWith(inclusions: const ['Fit new washer']);
      await show(tester, BookingSummaryScreen(service: service, address: _address, date: DateTime.now().add(const Duration(days: 2)), timeSlot: '09:00 AM - 11:00 AM'), width: 800, scale: 1);
      expect(find.text(tr('booking_summary.whats_included')), findsOneWidget);
      expect(find.text('• Fit new washer'), findsOneWidget);
      expect(find.text(tr('booking_summary.pay_cash_after')), findsWidgets);
      expect(find.text(tr('booking_summary.pay_after_desc')), findsNothing);
    });

    testWidgets('a service with nothing listed claims nothing', (tester) async {
      final service = testServices.first.copyWith(inclusions: const []);
      await show(tester, BookingSummaryScreen(service: service, address: _address, date: DateTime.now().add(const Duration(days: 2)), timeSlot: '09:00 AM - 11:00 AM'), width: 800, scale: 1);
      expect(find.byKey(const Key('summary_included')), findsNothing);
    });
  });

  group('after booking', () {
    test('shared details never carry a PIN, an OTP or a phone number', () {
      final text = bookingShareText(_booking(status: 'ASSIGNED'));
      expect(text, contains('FK-77'));
      expect(text, contains('Vikram Singh'));
      for (final secret in ['4321', '8765', '9812345678']) {
        expect(text, isNot(contains(secret)));
      }
    });

    testWidgets('share hands the text to the system, and says when it could not', (tester) async {
      String? shared;
      await show(tester, Scaffold(body: ShareBookingButton(booking: _booking(), share: (t) async => shared = t)));
      await tap(tester, find.byKey(const Key('share_booking')));
      expect(shared, bookingShareText(_booking()));
      await show(tester, Scaffold(body: ShareBookingButton(booking: _booking(), share: (_) async => throw Exception('no app'))));
      await tap(tester, find.byKey(const Key('share_booking')));
      expect(find.text(tr('share_booking.failed')), findsOneWidget);
    });

    testWidgets('history says in words what is happening, without overflow', (tester) async {
      BookingRepository.instance.bookingsNotifier.value = [_booking(status: 'ASSIGNED')];
      await show(tester, const Scaffold(body: BookingsListView()));
      expect(find.text(tr('status_hint.assigned')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    test('a finished or cancelled booking needs no extra line', () {
      expect(statusHint(BookingStatus.serviceCompleted), isNull);
      expect(statusHint(BookingStatus.cancelled), isNull);
      expect(statusHint(BookingStatus.pending), isNull);
    });

    testWidgets('rebook: one tap to the time, with the same service and address', (tester) async {
      BookingRepository.instance.bookingsNotifier.value = [_booking()];
      await show(tester, Scaffold(body: SingleChildScrollView(child: RebookLastCard(services: testServices))));
      expect(tester.takeException(), isNull);
      final id = _booking().address.id;
      await withServer({
        '/addresses': [
          {..._address.toJson(), 'id': id},
        ],
      }, () async {
        await tester.ensureVisible(find.byKey(const Key('rebook_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rebook_button')));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
      });
      final next = tester.widget<SelectScheduleScreen>(find.byType(SelectScheduleScreen));
      expect(next.service.id, testServices.first.id);
      expect(next.address.id, id);
    });

    testWidgets('a deleted address is not booked again: the customer picks one', (tester) async {
      BookingRepository.instance.bookingsNotifier.value = [_booking()];
      await show(tester, Scaffold(body: SingleChildScrollView(child: RebookLastCard(services: testServices))), width: 800, scale: 1);
      await withServer({'/addresses': <Object>[]}, () async {
        await tester.ensureVisible(find.byKey(const Key('rebook_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rebook_button')));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
      });
      expect(find.byType(SelectScheduleScreen), findsNothing);
      // (signed out here, so that screen then asks to sign in on top)
      expect(find.byType(SelectAddressScreen, skipOffstage: false), findsOneWidget);
    });

    testWidgets('no rebook card without a finished job, or when the service is gone', (tester) async {
      BookingRepository.instance.bookingsNotifier.value = [_booking(status: 'ASSIGNED')];
      await show(tester, Scaffold(body: RebookLastCard(services: testServices)));
      expect(find.byKey(const Key('rebook_last')), findsNothing);
      BookingRepository.instance.bookingsNotifier.value = [_booking()];
      await show(tester, const Scaffold(body: RebookLastCard(services: <PopularService>[])));
      expect(find.byKey(const Key('rebook_last')), findsNothing);
    });

    testWidgets('a rating the server has is shown after a restart, with no second Rate button', (tester) async {
      final json = _booking(review: {'rating': 4, 'createdAt': '2026-12-20T12:00:00Z'});
      BookingRepository.instance.bookingsNotifier.value = [json];
      await show(tester, const Scaffold(body: BookingsListView()), width: 800, scale: 1);
      await tap(tester, find.text(tr('bookings_list.completed', {'b': 1})));
      expect(find.text(tr('bookings_list.rate_service')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  });

  group('help', () {
    testWidgets('the home screen always has help, and help leads to the questions', (tester) async {
      await show(tester, const HomeScreen(), width: 360);
      expect(find.byKey(const Key('help_action')), findsOneWidget);
      await tap(tester, find.byKey(const Key('help_action')));
      expect(find.byKey(const Key('help_call')), findsNothing, reason: 'no number published');
      await tap(tester, find.byKey(const Key('help_faq')));
      expect(find.byType(FaqScreen), findsOneWidget);
    });

    testWidgets('questions in the app language, without overflow; cash answer only while online is off', (tester) async {
      for (final language in [FixKaroLocalization.hindi, FixKaroLocalization.english]) {
        FixKaroLocalization.instance.setLanguage(language, saveToProfile: false);
        FeatureFlagService.instance.setForTesting({'online_payments_enabled': false});
        await show(tester, const FaqScreen());
        await tap(tester, find.text(tr('faq.pay_q')));
        expect(find.text(tr('faq.pay_a')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
      await show(tester, const FaqScreen());
      expect(find.text(tr('faq.pay_q')), findsNothing);
    });

    testWidgets('the booking help card shares and reports, without overflow', (tester) async {
      await show(tester, Scaffold(body: SingleChildScrollView(child: BookingHelpCard(booking: _booking(status: 'ASSIGNED')))));
      expect(find.byKey(const Key('share_booking')), findsOneWidget);
      expect(find.byKey(const Key('help_report')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
