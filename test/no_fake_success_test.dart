import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_address_modal.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_booking_view.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_tracking_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_location_modal.dart';
import 'package:fixkaro_app/features/home/data/location_state.dart';
import 'support/fake_backend.dart';
import 'support/test_catalog.dart';

/// A failed, refused or stale call never shows success (the test-only fallbacks of PR #75 are gone).
void main() {
  final backend = FakeBackend();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'test-token', refreshToken: 'test-refresh');
    AuthRepository.instance.currentUserNotifier.value = const AuthUser(id: customerUserId, phone: '+91 90000 00001', role: 'CUSTOMER');
    ProfileRepository.instance.login(
      profile: UserProfile(id: customerUserId, name: 'Rishi', email: 't@example.com', phone: '+91 90000 00001', memberSince: DateTime(2025, 1, 1)),
    );
    BookingRepository.instance.bookingsNotifier.value = [];
    backend.reset();
  });

  Finder hint(String part) => find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains(part));

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: screen)));
    await tester.pumpAndSettle();
  }

  /// The web wizard up to its final "Confirm" button.
  Future<void> reachReview(WidgetTester tester) async {
    await show(tester, const CustomerWebBookingView(service: PopularService(id: 'fan-repair', name: 'Fan Repair', categoryId: 'electrician', price: '₹299', rating: 4.8, duration: '45 mins', description: 'Fan')));
    await tapOn(tester, find.text(tr('web.booking.next_choose_address')));
    await tester.enterText(hint('Flat 402'), '12A Green Avenue');
    await tester.enterText(hint('474001'), '474001');
    await tester.enterText(hint('City'), 'Gwalior');
    await tapOn(tester, find.text(tr('web.booking.next_choose_date_time')));
    await tapOn(tester, find.text(tr('web.booking.next_review_summary')));
  }

  for (final (label, path) in [('address save', '/addresses'), ('price check', '/bookings/quote'), ('booking create', '/bookings')]) {
    testWidgets('web booking: the $label gets no answer, so no "Booking Confirmed!"', (tester) => backend.run(() async {
          await reachReview(tester);
          backend.down.add('/api/v1$path'.replaceFirst('/api/v1', ''));
          await tapOn(tester, find.text('Confirm & Request Professional'));
          expect(find.text('Booking Confirmed!'), findsNothing);
          expect(backend.bookings, isEmpty);
          expect(BookingRepository.instance.bookingsNotifier.value, isEmpty);
          expect(find.text('Confirm & Request Professional'), findsOneWidget, reason: 'still on the review step');
        }));
  }

  for (final (name, chosenState) in [('Gwalior picked by PIN code', 'Madhya Pradesh'), ('no state known', null)]) {
    testWidgets('web booking: the address carries the state only when the app knows it ($name)', (tester) => backend.run(() async {
          CustomerWebLocationNotifier.instance.locationNotifier.value = FixKaroLocationState(cityName: 'Gwalior', stateName: chosenState);
          final saved = BookingRepository.instance.addressesNotifier.value;
          BookingRepository.instance.addressesNotifier.value = []; // a new customer types the address
          addTearDown(() => BookingRepository.instance.addressesNotifier.value = saved);
          addTearDown(() => CustomerWebLocationNotifier.instance.locationNotifier.value = const FixKaroLocationState());
          await reachReview(tester);
          await tapOn(tester, find.text('Confirm & Request Professional'));
          expect(backend.addresses.single['state'], chosenState);
        }));
  }

  testWidgets('web location by PIN code: the looked-up state is kept with the city', (tester) => backend.run(() async {
        addTearDown(() => CustomerWebLocationNotifier.instance.locationNotifier.value = const FixKaroLocationState());
        await show(tester, const CustomerWebLocationModal());
        await tester.enterText(find.byType(TextField).last, '474001');
        await tapOn(tester, find.text(tr('web.location.check')));
        await tapOn(tester, find.byType(TextButton).last);
        expect(CustomerWebLocationNotifier.instance.stateFor('Gwalior'), 'Madhya Pradesh');
        expect(CustomerWebLocationNotifier.instance.stateFor('Delhi'), isNull);
      }));

  testWidgets('booking summary: the price is read again before booking, and a changed price is said first', (tester) => backend.run(() async {
        backend.down.add('/bookings/quote');
        await show(
          tester,
          BookingSummaryScreen(service: testServices.first, address: BookingRepository.instance.getAddresses().first, date: DateTime.now().add(const Duration(days: 2)), timeSlot: '09:00 AM - 11:00 AM'),
        );
        await tapOn(tester, find.text('Confirm Booking'));
        expect(backend.calls, isNot(contains('POST /bookings')), reason: 'no price, no booking');
        expect(find.text('Booking received!'), findsNothing);

        backend.down.clear();
        backend.servicePricePaise = 39900; // dearer than the estimate on screen
        await tapOn(tester, find.text('Confirm Booking'));
        expect(backend.calls, isNot(contains('POST /bookings')));
        expect(find.text(tr('booking_summary.the_final_price_is_please', {'totalAmount': '470.82'})), findsOneWidget);
        backend.servicePricePaise = 29900;
      }));

  testWidgets('web address: signed out, nothing is saved and the dialog does not report an address', (tester) => backend.run(() async {
        await tester.runAsync(FixKaroStorageService.instance.clearAuthSession);
        AuthRepository.instance.currentUserNotifier.value = null;
        UserAddress? saved;
        await show(tester, CustomerWebAddressModal(onAddressSaved: (a) => saved = a));
        await tester.enterText(hint(tr('web.address.e_g_402_block_b')), '12A');
        await tester.enterText(hint(tr('web.address.e_g_main_ring_road')), 'Green Avenue');
        await tester.enterText(hint(tr('web.address.6_digits')), '474001');
        await tester.enterText(hint(tr('web.address.e_g_connaught_place_indirapuram')), 'City Centre');
        await tester.enterText(hint(tr('web.address.e_g_delhi')).last, 'Madhya Pradesh');
        await tester.enterText(hint(tr('web.address.e_g_delhi')).first, 'Gwalior');
        final save = find.byType(ElevatedButton).last;
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(saved, isNull);
        expect(backend.calls, isNot(contains('POST /addresses')));
      }));

  testWidgets('web tracking: a refused completion keeps the job in progress; no customer "start" button', (tester) => backend.run(() async {
        final job = backend.addBooking(status: 'WORK_IN_PROGRESS', assigned: true);
        final booking = BookingModel.fromJson(backend.customerView(job));
        BookingRepository.instance.bookingsNotifier.value = [booking];
        await show(tester, CustomerWebTrackingView(initialBooking: booking));
        await tapOn(tester, find.text(tr('web.tracking.confirm_completion_rate')));
        expect(backend.calls, contains('POST /bookings/${job.id}/confirm'));
        expect(find.text(tr('booking_tracking.unable_to_confirm_service_please')), findsOneWidget);
        expect(find.text(tr('web.tracking.service_marked_completed_thank_you')), findsNothing);
        expect(BookingRepository.instance.bookingsNotifier.value.single.status, isNot(BookingStatus.serviceCompleted.displayName));

        job.readyForCompletion = true;
        await tester.pumpAndSettle(const Duration(seconds: 5));
        await tapOn(tester, find.text(tr('web.tracking.confirm_completion_rate')));
        expect(find.text(tr('web.tracking.service_marked_completed_thank_you')), findsOneWidget);
        expect(job.status, 'COMPLETED');

        await tester.pumpWidget(const SizedBox());
        final here = backend.addBooking(status: 'WORKER_EN_ROUTE', assigned: true);
        final arrived = BookingModel.fromJson(backend.customerView(here)).copyWith(status: BookingStatus.arrived.displayName);
        BookingRepository.instance.bookingsNotifier.value = [arrived];
        await show(tester, CustomerWebTrackingView(initialBooking: arrived));
        expect(find.text('Confirm Entry & Start Service'), findsNothing);
      }));
}
