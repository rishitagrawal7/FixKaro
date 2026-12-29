import 'dart:async';

import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_disputes_incidents_view.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_tracking_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_tracking_view.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_reviews_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_support_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_language_voice_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';
import 'support/test_catalog.dart';

/// The pilot scenarios of PILOT_SCENARIO_TRACE.md on the real screens of the three apps, against one
/// shared fake server. Each step asserts what the person sees.
void main() {
  final backend = FakeBackend();
  // Created inside the first scenario, so its client is the shared fake
  late final worker = WorkerRepository.instance;
  final bookings = BookingRepository.instance;
  final voice = WorkerLanguageVoiceService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'customer-token', refreshToken: 'r');
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
    AuthRepository.instance.currentUserNotifier.value = const AuthUser(id: customerUserId, phone: '+91 90000 00001', role: 'CUSTOMER');
    ProfileRepository.instance.login(
      profile: UserProfile(id: customerUserId, name: 'Rishi', email: 't@example.com', phone: '+91 90000 00001', memberSince: DateTime(2025, 1, 1)),
    );
    bookings.bookingsNotifier.value = [];
    backend.reset();
  });

  /// One scenario, with every app talking to the same server.
  void journey(String name, Future<void> Function(WidgetTester tester) body) {
    testWidgets(name, (tester) => backend.run(() async {
          tester.view.physicalSize = const Size(1200, 2000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          worker.isLoggedInNotifier.value = true;
          worker.tasksNotifier.value = [];
          await body(tester);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle(const Duration(seconds: 1));
          expect(backend.unknown.where((c) => !c.contains('service-areas') && !c.contains('/services')), isEmpty,
              reason: 'the apps call only routes the server has');
        }));
  }

  /// Not pumpAndSettle: live screens poll and animate.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    bookings.bookingsNotifier.value = []; // each app is its own phone: it knows what the server told it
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

  Finder inSnack(String text) => find.descendant(of: find.byType(SnackBar), matching: find.text(text));

  /// The worker app's poll (PJ-01).
  Future<void> poll(WidgetTester tester) async {
    var done = false;
    final refresh = worker.refreshTasksFromBackend().whenComplete(() => done = true);
    await settle(tester);
    expect(done, isTrue, reason: 'the refresh finishes');
    await refresh;
  }

  Future<void> workerOpens(WidgetTester tester, FakeBooking job) async {
    await poll(tester);
    await show(tester, WorkerTaskDetailsScreen(taskId: job.id));
  }

  Future<void> workerAccepts(WidgetTester tester, FakeBooking job) async {
    await workerOpens(tester, job);
    await tapOn(tester, find.text(voice.t('accept_job')));
  }

  Future<void> customerTracks(WidgetTester tester, FakeBooking job) =>
      show(tester, ActiveBookingTrackingScreen(bookingId: job.id));

  Future<void> customerSheet(WidgetTester tester, FakeBooking job) =>
      show(tester, Scaffold(body: BookingTrackingSheet(bookingId: job.id, bookingReference: job.reference)));

  journey('1: book, accept, travel, arrive, start, complete, cash', (tester) async {
    final when = DateTime.now().add(const Duration(days: 2));
    await show(tester, BookingSummaryScreen(service: testServices.first, address: bookings.getAddresses().first, date: DateTime(when.year, when.month, when.day), timeSlot: '09:00 AM - 11:00 AM'));
    expect(find.textContaining('352.82'), findsWidgets);
    await tapOn(tester, find.text('Confirm Booking'));
    expect(find.text('Booking Confirmed!'), findsOneWidget);
    final job = backend.bookings.values.single;
    expect(job.start.hour, 9);
    expect(find.textContaining('09:00 AM'), findsWidgets);

    // Worker: the open job shows the appointment time and what he earns, never the customer's bill
    await workerOpens(tester, job);
    expect(find.textContaining('09:00 AM'), findsWidgets);
    expect(find.textContaining('254'), findsWidgets);
    expect(find.textContaining('352.82'), findsNothing);
    await workerAccepts(tester, job);
    expect(inSnack(tr('worker.task_details.job_accepted_you_can')), findsOneWidget);
    expect(job.status, 'ASSIGNED');

    await customerTracks(tester, job);
    expect(find.text('Vikram Singh'), findsWidgets);
    expect(find.text(FakeBackend.startOtp), findsWidgets);

    await workerOpens(tester, job);
    await tapOn(tester, find.text(tr('worker.task_details.start_transit_on_the')));
    expect(inSnack(tr('worker.task_details.status_updated_to_on')), findsOneWidget);
    await workerOpens(tester, job); // the snack bar has gone by the time he gets there
    await tapOn(tester, find.text(voice.t('arrived_at_location')));
    await tester.pump(const Duration(seconds: 5)); // no GPS here: the fix times out
    await settle(tester);
    final otpField = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(otpField, '0000');
    final verify = find.descendant(of: find.byType(AlertDialog), matching: find.byType(ElevatedButton));
    await tapOn(tester, verify);
    expect(find.text(tr('worker.task_details.invalid_otp_please_verify')), findsOneWidget);
    expect(job.status, 'WORKER_EN_ROUTE');
    await tester.enterText(otpField, FakeBackend.startOtp);
    await tapOn(tester, verify);
    expect(job.status, 'WORK_IN_PROGRESS');

    // Finished, without a photo: the worker asks the customer to confirm in their app
    await workerOpens(tester, job);
    await tapOn(tester, find.text(voice.t('complete_service')));
    await tapOn(tester, find.byKey(const Key('ask_customer_confirm')));
    await tapOn(tester, find.byKey(const Key('ask_customer_confirm_yes')));
    expect(find.text(tr('worker.task_details.customer_can_confirm_now')), findsOneWidget);

    await customerSheet(tester, job);
    await tapOn(tester, find.text(tr('booking_tracking.confirm_completed')));
    expect(inSnack(tr('booking_tracking.service_confirmed_thank_you_for')), findsOneWidget);
    expect(job.status, 'COMPLETED');

    await workerOpens(tester, job);
    await tapOn(tester, find.byKey(const Key('confirm_cash_button')));
    expect(find.textContaining('₹352.82'), findsWidgets);
    final cashAmount = find.byKey(const Key('worker_cash_amount'));
    final cashReceived = find.widgetWithText(
      ElevatedButton, tr('worker.task_details.cash_received'),
    );
    await tester.enterText(cashAmount, '351.00');
    await settle(tester);
    expect(tester.widget<ElevatedButton>(cashReceived).onPressed, isNull);
    expect(job.cashConfirmed, isFalse);
    await tester.enterText(cashAmount, '३५२.८२');
    await settle(tester);
    await tapOn(tester, cashReceived);
    expect(inSnack(tr('worker.task_details.amount_cash_recorded', {'amount': '₹352.82'})), findsOneWidget);

    await customerTracks(tester, job);
    expect(find.textContaining('352.82'), findsWidgets);
    expect(find.byKey(const Key('tracking_pay_online')), findsNothing, reason: 'settled in cash');

    await show(tester, const Scaffold(body: AdminBookingsView()));
    expect(find.text('COMPLETED'), findsWidgets);
    expect(find.textContaining(' 09:00'), findsWidgets, reason: 'admin reads a local time, not a UTC stamp');
    expect(find.textContaining('.000Z'), findsNothing);
  });

  Future<void> cancelFromList(WidgetTester tester) async {
    await show(tester, const Scaffold(body: BookingsListView()));
    await tapOn(tester, find.widgetWithText(TextButton, tr('bookings_list.cancel')).evaluate().isNotEmpty
        ? find.widgetWithText(TextButton, tr('bookings_list.cancel'))
        : find.text(tr('bookings_list.cancel')));
    await tapOn(tester, find.text(tr('bookings_list.confirm_cancellation')));
  }

  journey('1b: the open tracking screen learns the cash was taken; nothing is asked for during the work', (tester) async {
    final job = backend.addBooking(status: 'WORK_IN_PROGRESS', assigned: true);
    await customerTracks(tester, job);
    expect(find.text(tr('active_booking_tracking.post_service_payment_due')), findsNothing);
    job.status = 'COMPLETED';
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(find.text(tr('active_booking_tracking.post_service_payment_due')), findsOneWidget);
    job.cashConfirmed = true; // the worker's tap, proven in scenario 1
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(find.text(tr('active_booking_tracking.post_service_payment_due')), findsNothing);
  });

  journey('1c: money already received is shown during the work', (tester) async {
    final job = backend.addBooking(status: 'WORK_IN_PROGRESS', assigned: true)..cashConfirmed = true;
    await customerTracks(tester, job);
    expect(find.text(tr('active_booking_tracking.payment_settled', {'paymentStatus': tr('payment_status_paid_cash')})), findsOneWidget);
    expect(find.text(tr('active_booking_tracking.post_service_payment_due')), findsNothing);
  });

  journey('1d: web: pay and cash buttons go once the worker confirms the cash', (tester) async {
    final job = backend.addBooking(status: 'COMPLETED', assigned: true);
    final booking = BookingModel.fromJson(backend.customerView(job));
    await show(tester, const SizedBox());
    bookings.bookingsNotifier.value = [booking];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomerWebTrackingView(initialBooking: booking))));
    await settle(tester);
    expect(find.text(tr('web.tracking.settle_with_cash')), findsOneWidget);
    job.cashConfirmed = true;
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(find.text(tr('web.tracking.settle_with_cash')), findsNothing);
  });

  journey('1e: a refunded finished booking is not polled for ever', (tester) async {
    for (final status in ['Refunded', 'Refund Processing', 'Partially Paid']) {
      final job = backend.addBooking(status: 'COMPLETED', assigned: true)..paymentStatus = status;
      await customerTracks(tester, job);
      int reads() => backend.calls.where((c) => c.endsWith('/${job.id}/tracking')).length;
      final before = reads();
      await tester.pump(const Duration(seconds: 30));
      await settle(tester);
      expect(reads(), before, reason: status);
    }
  });

  journey('4c: a refresh while the accept is on its way keeps the job', (tester) async {
    final job = backend.addBooking();
    await poll(tester);
    final answer = backend.holds['/accept'] = Completer<void>();
    final accept = worker.acceptTask(job.id);
    backend.workerOnline = false; // the open list no longer has it
    await poll(tester);
    answer.complete();
    await settle(tester);
    expect(await accept, isTrue);
    expect(worker.tasksNotifier.value.where((t) => t.id == job.id).single.status.name, 'accepted');
  });

  journey('4d: what one worker turned down is not hidden from the next one on the phone', (tester) async {
    final job = backend.addBooking();
    await poll(tester);
    await worker.rejectTask(job.id, 'Too far');
    await tester.runAsync(worker.purgeOfflineData);
    await poll(tester);
    expect(worker.tasksNotifier.value.map((t) => t.id), contains(job.id));
  });

  journey('2a: cancel before the worker arrives; the job leaves the worker', (tester) async {
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true);
    await poll(tester);
    await show(tester, const Scaffold(body: WorkerTasksView()));
    await tapOn(tester, find.textContaining('Upcoming'));
    expect(find.textContaining(job.reference), findsWidgets);
    // An open job nobody took yet, cancelled too, must leave the open list
    final open = backend.addBooking();
    await poll(tester);
    expect(worker.tasksNotifier.value.map((t) => t.id), contains(open.id));
    open.status = 'CANCELLED';
    await cancelFromList(tester);
    expect(inSnack(tr('bookings_list.booking_cancelled_successfully')), findsOneWidget);
    expect(job.status, 'CANCELLED');
    await customerTracks(tester, job);
    expect(find.text(tr('booking_status_cancelled')), findsWidgets);
    await poll(tester);
    expect(worker.tasksNotifier.value.single.status.name, 'rejected');
    expect(worker.tasksNotifier.value.single.id, job.id);
  });

  journey('2b: cancel after arrival is refused, and the customer is told why', (tester) async {
    final job = backend.addBooking(status: 'WORKER_EN_ROUTE', assigned: true)..arrived = true;
    await cancelFromList(tester);
    expect(inSnack(tr('err_cannot_cancel')), findsOneWidget);
    expect(find.textContaining('ApiException'), findsNothing);
    expect(job.status, 'WORKER_EN_ROUTE');
    expect(bookings.bookingsNotifier.value.single.status, isNot('Cancelled'));
  });

  journey('3: the accepted worker never arrives; the customer reports it', (tester) async {
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true, start: DateTime.now().subtract(const Duration(hours: 1)));
    await customerSheet(tester, job);
    await tapOn(tester, find.text(tr('booking_tracking.report_professional_no_show')));
    await tapOn(tester, find.text(tr('booking_tracking.report')));
    expect(inSnack(tr('booking_tracking.no_show_not_reassigned')), findsOneWidget);
    expect(job.status, 'ASSIGNING_WORKER');
    expect(find.text(tr('booking_tracking.st_searching')), findsOneWidget);
    expect(find.text(tr('booking_tracking.st_confirmed')), findsNothing);
  });

  journey('4: the offer is ignored and taken back; both apps say so', (tester) async {
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true);
    await workerOpens(tester, job);
    expect(find.byKey(const Key('task_accept_offer')), findsOneWidget);
    // The server's 5 minute timeout (worker-dispatch.service.ts:350)
    job
      ..status = 'ASSIGNING_WORKER'
      ..workerId = null;
    await poll(tester);
    expect(worker.tasksNotifier.value.where((t) => t.id == job.id && t.status.name == 'accepted'), isEmpty);
    await customerSheet(tester, job);
    expect(find.text(tr('booking_tracking.st_searching')), findsOneWidget);
    expect(find.text('Vikram Singh'), findsNothing);
  });

  journey('4b: a rejected open job stays rejected after the next poll', (tester) async {
    final job = backend.addBooking();
    await workerOpens(tester, job);
    await worker.rejectTask(job.id, 'Too far');
    await poll(tester);
    await show(tester, const Scaffold(body: WorkerTasksView()));
    expect(find.textContaining(job.reference), findsNothing);
  });

  journey('5: the customer reschedules; the worker sees the new time', (tester) async {
    final day = DateTime.now().add(const Duration(days: 3));
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true, start: DateTime(day.year, day.month, day.day, 9));
    await workerOpens(tester, job);
    expect(find.textContaining('09:00 AM - 11:00 AM'), findsWidgets);
    await show(tester, const Scaffold(body: BookingsListView()));
    await tapOn(tester, find.text(tr('bookings_list.reschedule')));
    await tapOn(tester, find.text('02:00 PM - 04:00 PM'));
    await tapOn(tester, find.text('Confirm New Schedule'));
    expect(job.start.hour, 14);
    expect(find.textContaining('02:00 PM'), findsWidgets);
    await workerOpens(tester, job);
    expect(find.textContaining('02:00 PM - 04:00 PM'), findsWidgets);
    expect(find.textContaining('09:00 AM - 11:00 AM'), findsNothing);
  });

  journey('6: cash dispute reaches the admin with the complaint text', (tester) async {
    final job = backend.addBooking(status: 'COMPLETED', assigned: true)..cashConfirmed = true;
    Future<void> report() async {
      await customerSheet(tester, job);
      await tapOn(tester, find.text(tr('booking_tracking.report_an_issue_dispute')));
      await tapOn(tester, find.byType(DropdownButtonFormField<String>));
      await tapOn(tester, find.text(tr('booking_tracking.cat_other')).last);
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'I did not pay any cash');
      await tapOn(tester, find.text(tr('booking_tracking.submit_report')));
    }

    await report();
    expect(inSnack(tr('booking_tracking.dispute_submitted_our_support_team')), findsOneWidget);
    await report();
    expect(inSnack(tr('err_already_reported')), findsOneWidget, reason: '409 DUPLICATE_DISPUTE is said as such');

    await show(tester, const Scaffold(body: AdminDisputesIncidentsView()));
    expect(find.textContaining('I did not pay any cash'), findsWidgets);
    expect(find.text('OPEN'), findsWidgets);
    // The filter offers the statuses the server has (admin.controller.ts:807)
    await tapOn(tester, find.text('All Statuses'));
    expect(find.text('IN_PROGRESS'), findsWidgets);
    expect(find.text('UNDER_REVIEW'), findsNothing);
    await tapOn(tester, find.text('All Statuses').last);

    // The note route only knows built-in samples (admin.controller.ts:4780): a refused note is said so
    await tapOn(tester, find.text('Note'));
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Called the worker');
    await tapOn(tester, find.text('Save Note'));
    expect(inSnack('Not saved: the server did not store the note.'), findsOneWidget);
  });

  journey('7: an offline worker gets no open jobs; going online shows them', (tester) async {
    final job = backend.addBooking();
    backend.workerOnline = false;
    await poll(tester);
    await show(tester, const Scaffold(body: WorkerTasksView()));
    expect(find.textContaining(job.reference), findsNothing);
    await show(tester, Scaffold(body: WorkerDashboardView(onNavigateToTab: (_) {})));
    await tapOn(tester, find.byType(Switch));
    if (!backend.workerOnline) await tapOn(tester, find.byType(Switch));
    expect(inSnack(tr('worker.dashboard.you_are_now_online')), findsOneWidget);
    await poll(tester);
    await show(tester, const Scaffold(body: WorkerTasksView()));
    expect(find.textContaining(job.reference), findsWidgets);

    // No network: going offline is not reported as done
    backend.down.add('/worker/availability');
    await show(tester, Scaffold(body: WorkerDashboardView(onNavigateToTab: (_) {})));
    await tapOn(tester, find.byType(Switch));
    expect(inSnack(tr('err_result_unknown')), findsOneWidget);
    expect(inSnack(tr('worker.dashboard.you_are_now_offline')), findsNothing);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(backend.workerOnline, isTrue);
    expect(WorkerOfflineSyncService.instance.pendingCount, 0);

    // The worker retries their offline choice after reconnecting.
    backend.down.clear();
    await tapOn(tester, find.byType(Switch));
    expect(inSnack(tr('worker.dashboard.you_are_now_offline')), findsOneWidget);
    expect(backend.workerOnline, isFalse);
    expect(WorkerOfflineSyncService.instance.pendingCount, 0);
  });

  journey('8: the customer rates; the worker sees the stars and the words', (tester) async {
    final job = backend.addBooking(status: 'COMPLETED', assigned: true)..cashConfirmed = true;
    await show(tester, const Scaffold(body: BookingsListView()));
    await tapOn(tester, find.textContaining(tr('bookings_list.completed', {'b': 1})));
    await tapOn(tester, find.text(tr('bookings_list.rate_service')));
    await tapOn(tester, find.descendant(of: find.byType(Dialog), matching: find.byIcon(Icons.star_outline_rounded)).last);
    await tester.enterText(find.byType(TextField).last, 'Neat and on time');
    await tapOn(tester, find.text(tr('rating_review.submit_review')));
    expect(job.review!['comment'], 'Neat and on time');
    expect(job.review!['rating'], 5);
    await show(tester, const Scaffold(body: BookingsListView()));
    await tapOn(tester, find.textContaining(tr('bookings_list.completed', {'b': 1})));
    expect(find.text(tr('bookings_list.rate_service')), findsNothing, reason: 'rated once');
    await show(tester, const WorkerReviewsScreen());
    expect(find.text('Neat and on time'), findsOneWidget);
    expect(find.text('5.0'), findsWidgets);
  });

  journey('9: a worker ticket with the job reference the app shows is sent', (tester) async {
    final job = backend.addBooking(status: 'COMPLETED', assigned: true);
    await poll(tester);
    await show(tester, const WorkerSupportScreen());
    await tapOn(tester, find.text(tr('worker.support.new_ticket')));
    await tapOn(tester, find.byKey(const Key('related_worker_job')));
    await tapOn(tester, find.text(job.reference));
    await tester.enterText(find.byKey(const Key('worker_ticket_subject')), 'Payment missing');
    await tester.enterText(find.byKey(const Key('worker_ticket_description')), 'Cash job not in my earnings');
    await tapOn(tester, find.text(tr('worker.support.submit_ticket')));
    expect(backend.tickets.single['bookingId'], job.id);
    expect(find.text('Payment missing'), findsWidgets);
    await show(tester, const Scaffold(body: AdminDisputesIncidentsView()));
    expect(find.textContaining('Cash job not in my earnings'), findsWidgets);
  });

  journey('10: the admin assigns by hand; worker and customer see it', (tester) async {
    final job = backend.addBooking(status: 'ASSIGNING_WORKER');
    await show(tester, const Scaffold(body: AdminBookingsView()));
    await tapOn(tester, find.text('Assign Worker'));
    await tapOn(tester, find.text('Vikram Singh'));
    expect(inSnack('Worker manually assigned to booking.'), findsOneWidget);
    expect(find.text('ASSIGNED'), findsWidgets);
    await workerOpens(tester, job);
    expect(find.byKey(const Key('task_accept_offer')), findsOneWidget);
    await customerTracks(tester, job);
    expect(find.text('Vikram Singh'), findsWidgets);
  });
}
