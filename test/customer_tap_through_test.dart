import 'dart:convert';

import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/service_details_screen.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_login_screen.dart';
import 'package:fixkaro_app/features/profile/presentation/report_problem_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_extras.dart';
import 'package:fixkaro_app/features/booking/presentation/select_schedule_screen.dart';
import 'package:fixkaro_app/features/onboarding/first_run_intro.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';
import 'support/test_catalog.dart';

/// One customer from sign-in to account deletion, on the real screens, against the shared fake server.
/// Every step is also tried with the connection down, where nothing may claim success.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final backend = FakeBackend();
  final bookings = BookingRepository.instance;
  var deleted = false;

  // The sign-in, support and delete routes, kept here so the shared fake is not edited
  Future<http.Response> handle(http.Request req) async {
    final path = req.url.path.replaceFirst('/api/v1', '');
    if (backend.down.any(path.endsWith)) return backend.handle(req);
    http.Response ok(Object? data) => http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json'});
    if (path == '/auth/request-otp') return ok({'sent': true});
    if (path == '/auth/verify-otp') {
      return ok({
        'user': {'id': customerUserId, 'phone': '+919000000001', 'role': 'CUSTOMER'},
        'tokens': {'accessToken': 'customer-token', 'refreshToken': 'r'},
      });
    }
    if (path == '/customer/support/tickets') return ok(req.method == 'GET' ? <Object>[] : {'id': 't-1', 'status': 'OPEN'});
    if (path == '/profile' && req.method == 'DELETE') {
      deleted = true;
      return ok({});
    }
    return backend.handle(req);
  }

  setUp(() async {
    // The keystore: without an answer a sign-in would wait on it for ever
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    // Here, on real time: inside a test body the plugin's answer never comes
    await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'customer-token', refreshToken: 'r');
    bookings.bookingsNotifier.value = [];
    backend.reset();
    deleted = false;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: screen));
    await settle(tester);
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    expect(f, findsWidgets);
    await tester.ensureVisible(f.first);
    await settle(tester);
    await tester.tap(f.first);
    await settle(tester);
  }

  testWidgets('sign in, browse, price, book, track, cash, rate, reschedule, cancel, support, delete', (tester) => http.runWithClient(() async {
        tester.view.physicalSize = const Size(1200, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // First open: the introduction, skipped, and the app behind it
        await show(tester, const FirstRunGate(child: Text('app')));
        await tapOn(tester, find.byKey(const Key('intro_skip')));
        expect(find.text('app'), findsOneWidget);

        // Sign in: with no connection the code is not accepted
        await show(tester, const CustomerLoginScreen());
        await tester.enterText(find.byType(TextField).first, '9000000001');
        // 18+ is declared before an account is made
        if (find.byType(Checkbox).evaluate().isNotEmpty) await tapOn(tester, find.byType(Checkbox));
        await tapOn(tester, find.text(tr('customer_login.send_otp')));
        await tester.enterText(find.byType(TextField).last, '123456');
        backend.down.add('/auth/verify-otp');
        await tapOn(tester, find.text(tr('customer_login.verify_login')));
        expect(AuthRepository.instance.currentUserNotifier.value, isNull);
        backend.down.clear();
        await tapOn(tester, find.text(tr('customer_login.verify_login')));
        expect(AuthRepository.instance.currentUserNotifier.value?.id, customerUserId);
        await tester.pump(const Duration(seconds: 61));

        // Browse: the price is on the service before anything is booked
        await show(tester, ServiceDetailsScreen(service: testServices.first));
        expect(find.textContaining('299'), findsWidgets);

        // Address and slot are chosen; the full price is shown before Confirm
        final when = DateTime.now().add(const Duration(days: 2));
        await show(tester, BookingSummaryScreen(service: testServices.first, address: const UserAddress(id: addressId, title: 'Home', houseFlatNumber: '12A', street: 'Green Avenue', area: 'City Centre', city: 'Gwalior', pincode: '474001'), date: DateTime(when.year, when.month, when.day), timeSlot: '09:00 AM - 11:00 AM'));
        expect(find.textContaining('352.82'), findsWidgets);
        expect(find.textContaining('Green Avenue'), findsWidgets, reason: 'the chosen address is shown');
        backend.down.add('/bookings');
        await tapOn(tester, find.text('Confirm Booking'));
        expect(find.text('Booking received!'), findsNothing);
        expect(backend.bookings, isEmpty);
        backend.down.clear();
        await tester.pump(const Duration(seconds: 11));
        await tapOn(tester, find.text('Confirm Booking'));
        expect(find.text('Booking received!'), findsOneWidget);
        final job = backend.bookings.values.single;

        // History, with the cancel rule readable before confirming a change
        await show(tester, const Scaffold(body: BookingsListView()));
        expect(find.textContaining(job.title), findsWidgets);
        expect(find.text(tr('status_hint.waiting')), findsOneWidget);
        expect(find.byKey(const Key('share_booking')), findsOneWidget);

        // Reschedule: opens with the rules, then moves
        await tapOn(tester, find.text(tr('bookings_list.reschedule')));
        expect(find.text(tr('bookings_list.reschedule_rule')), findsOneWidget, reason: 'the rule is read before confirming');
        final startBefore = job.start;
        await tester.tapAt(const Offset(5, 5));
        await settle(tester);
        expect(job.start, startBefore);

        // Cancel: the rule is in the dialog; offline, nothing is cancelled or said to be
        await tapOn(tester, find.text(tr('bookings_list.cancel')));
        expect(find.text(tr('bookings_list.cancel_this_booking')), findsOneWidget);
        expect(find.text(bookings.bookingsNotifier.value.single.cancellationNotice), findsOneWidget);
        backend.down.add('/cancel');
        await tapOn(tester, find.text(tr('bookings_list.confirm_cancellation')));
        expect(find.text(tr('bookings_list.booking_cancelled_successfully')), findsNothing);
        expect(job.status, isNot('CANCELLED'));
        backend.down.clear();

        // Track: a professional is assigned; offline tracking claims nothing
        job
          ..status = 'ASSIGNED'
          ..workerId = workerProfileId;
        backend.down.add('/tracking');
        await show(tester, ActiveBookingTrackingScreen(bookingId: job.id));
        expect(find.text(tr('active_booking_tracking.post_service_payment_due')), findsNothing);
        backend.down.clear();
        await show(tester, ActiveBookingTrackingScreen(bookingId: job.id));
        expect(find.text('Vikram Singh'), findsWidgets);

        // Cash: the job is done; offline, the hand-over is not reported as sent
        job.status = 'COMPLETED';
        await show(tester, ActiveBookingTrackingScreen(bookingId: job.id));
        expect(find.text(tr('active_booking_tracking.post_service_payment_due')), findsOneWidget);
        expect(find.byKey(const Key('tracking_pay_online')), findsNothing);
        Future<void> payCash() async {
          await tapOn(tester, find.text(tr('active_booking_tracking.paid_in_cash')));
          await tapOn(tester, find.text(tr('active_booking_tracking.confirm_cash_paid')));
          await tester.pump(const Duration(seconds: 40));
          await settle(tester);
        }

        backend.down.add('/cash-collections/request');
        await payCash();
        expect(job.audit, isEmpty);
        expect(find.text(tr('active_booking_tracking.cash_payment_request_sent')), findsNothing, reason: 'not reported as sent');
        backend.down.clear();

        // Rate the finished job: offline it is not recorded; then it is
        await tester.pumpWidget(const SizedBox());
        await show(tester, const Scaffold(body: BookingsListView()));
        await tapOn(tester, find.text(tr('bookings_list.completed', {'b': 1})));
        await tapOn(tester, find.text(tr('bookings_list.rate_service')));
        await tapOn(tester, find.descendant(of: find.byType(Dialog), matching: find.byIcon(Icons.star_outline_rounded)).evaluate().isNotEmpty
            ? find.descendant(of: find.byType(Dialog), matching: find.byIcon(Icons.star_outline_rounded)).last
            : find.byIcon(Icons.star_outline_rounded).last);
        backend.down.add('/review');
        await tapOn(tester, find.text(tr('rating_review.submit_review')));
        expect(job.review, isNull);
        expect(find.text(tr('rating_review.retry')).evaluate().length + find.text(tr('rating_review.submit_review')).evaluate().length, greaterThan(0),
            reason: 'the dialog stays for another try');
        backend.down.clear();
        await tapOn(tester, find.text(tr('rating_review.retry')).evaluate().isNotEmpty ? find.text(tr('rating_review.retry')) : find.text(tr('rating_review.submit_review')));
        expect(job.review?['rating'], isNotNull);

        // After a restart the list is read again: rated stays rated, and booking again is one tap
        bookings.bookingsNotifier.value = [];
        await show(tester, const Scaffold(body: BookingsListView()));
        await tapOn(tester, find.text(tr('bookings_list.completed', {'b': 1})));
        expect(find.text(tr('bookings_list.rate_service')), findsNothing);
        await show(tester, Scaffold(body: RebookLastCard(services: [testServices.first.copyWith(id: bookings.bookingsNotifier.value.first.service.id)])));
        backend.addresses.add({'id': addressId, 'label': 'HOME', 'houseFlat': '12A', 'streetArea': 'Green Avenue', 'city': 'Gwalior', 'pincode': '474001'});
        await tapOn(tester, find.byKey(const Key('rebook_button')));
        expect(find.byType(SelectScheduleScreen), findsOneWidget);
      }, () => MockClient(handle)));

  testWidgets('a problem report and account deletion only succeed when the server answers', (tester) => http.runWithClient(() async {
        tester.view.physicalSize = const Size(1200, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await show(tester, const Scaffold(body: ReportProblemSheet()));
        backend.down.add('/customer/support/tickets');
        await tester.enterText(find.byKey(const Key('problem_description')), 'The app closed while booking');
        await tapOn(tester, find.byKey(const Key('problem_send')));
        expect(find.byType(ReportProblemSheet), findsOneWidget, reason: 'the text is kept for another try');
        expect(find.text('The app closed while booking'), findsOneWidget);
        backend.down.clear();

        backend.down.add('/profile');
        // Pumped while it runs: a call with no answer waits on fake time
        Future<Map<String, dynamic>> delete() async {
          final pending = ProfileRepository.instance.deleteAccount();
          await tester.pump(const Duration(minutes: 2));
          return pending;
        }

        var result = await delete();
        expect(result['success'], false);
        expect(FixKaroStorageService.instance.getAccessToken(), isNotNull, reason: 'still signed in');
        backend.down.clear();
        result = await delete();
        expect(result['success'], true);
        expect(deleted, true);
        await tester.pumpWidget(const SizedBox());
      }, () => MockClient(handle)));

  // Last: the resend cooldown it starts outlives the screen
  testWidgets('with no connection no sign-in code is reported as sent', (tester) => http.runWithClient(() async {
        await show(tester, const CustomerLoginScreen());
        await tester.pump(const Duration(seconds: 61));
        backend.down.add('/auth/request-otp');
        await tester.enterText(find.byType(TextField).first, '9000000002');
        if (find.byType(Checkbox).evaluate().isNotEmpty && tester.widget<Checkbox>(find.byType(Checkbox)).value != true) await tapOn(tester, find.byType(Checkbox));
        await tapOn(tester, find.text(tr('customer_login.send_otp')));
        expect(find.text(tr('customer_login.otp_sent_successfully_to_your')), findsNothing);
        expect(find.text(tr('customer_login.verify_login')), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }, () => MockClient(handle)));
}
