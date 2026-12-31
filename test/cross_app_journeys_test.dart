import 'dart:async';

import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_collection_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_payments_payouts_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_support_inbox_view.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_support_screen.dart';
import 'package:fixkaro_app/features/profile/presentation/report_problem_sheet.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_payout_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_language_voice_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';
import 'support/journey_backend.dart';
import 'support/real_font.dart';
import 'support/test_catalog.dart';

/// Journeys that cross the customer, worker and admin apps on one shared fake server, then the same
/// steps with one thing going wrong. Findings: docs/pilot-ops/CROSS_APP_FINDINGS.md.
void main() {
  final backend = JourneyBackend();
  late final worker = WorkerRepository.instance;
  final bookings = BookingRepository.instance;
  final voice = WorkerLanguageVoiceService.instance;

  setUpAll(loadRealFont);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // Without this a token refresh waits on a platform channel no test clock can finish
    FlutterSecureStorage.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'customer-token', refreshToken: 'r');
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyRefreshToken, 'worker-refresh');
    AuthRepository.instance.currentUserNotifier.value = const AuthUser(id: customerUserId, phone: '+91 90000 00001', role: 'CUSTOMER');
    ProfileRepository.instance.login(
      profile: UserProfile(id: customerUserId, name: 'Rishi', email: 't@example.com', phone: '+91 90000 00001', memberSince: DateTime(2025, 1, 1)),
    );
    bookings.bookingsNotifier.value = [];
    backend.reset();
  });

  void journey(String name, Future<void> Function(WidgetTester tester) body) {
    testWidgets(name, (tester) => backend.run(() async {
          tester.view.physicalSize = const Size(1400, 2400);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          worker.isLoggedInNotifier.value = true;
          worker.tasksNotifier.value = [];
          await body(tester);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle(const Duration(seconds: 1));
        }));
  }

  /// A break that is in the app today: [fixed] states the right behaviour and must still fail.
  /// When it passes, the bug is gone: move the check into the journey as a normal expect.
  void knownBug(String reason, void Function() fixed) =>
      expect(fixed, throwsA(isA<TestFailure>()), reason: 'FIXED? Promote this known bug to a normal check: $reason');

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    bookings.bookingsNotifier.value = []; // each app is its own phone
    await tester.pumpWidget(const SizedBox());
    ScaffoldMessenger.maybeOf(tester.element(find.byType(SizedBox).first))?.clearSnackBars();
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

  /// Taps if it is there and enabled: a second tap of a double tap finds a busy button.
  Future<void> tapAgain(WidgetTester tester, Finder f) async {
    if (f.evaluate().isNotEmpty) await tester.tap(f.first, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
  }

  Finder inSnack(String text) => find.descendant(of: find.byType(SnackBar), matching: find.text(text));
  Finder inDialog(Finder f) => find.descendant(of: find.byType(AlertDialog), matching: f);

  void noRawText() {
    for (final raw in ['RAW_SERVER_TEXT', 'ApiException', 'ClientException', 'Exception:', 'INTERNAL_SERVER_ERROR', 'INVALID_TOKEN']) {
      expect(find.textContaining(raw), findsNothing, reason: 'no raw error text: $raw');
    }
  }

  // ---- The three apps ------------------------------------------------------

  Future<void> poll(WidgetTester tester) async {
    final refresh = worker.refreshTasksFromBackend();
    await settle(tester);
    await refresh;
  }

  Future<void> workerOpens(WidgetTester tester, FakeBooking job) async {
    await poll(tester);
    await show(tester, WorkerTaskDetailsScreen(taskId: job.id));
  }

  Future<void> customerTracks(WidgetTester tester, FakeBooking job) => show(tester, ActiveBookingTrackingScreen(bookingId: job.id));

  Future<void> confirmScreen(WidgetTester tester) {
    final when = DateTime.now().add(const Duration(days: 2));
    return show(tester, BookingSummaryScreen(service: testServices.first, address: bookings.getAddresses().first, date: DateTime(when.year, when.month, when.day), timeSlot: '09:00 AM - 11:00 AM'));
  }

  Future<void> adminPayoutsScreen(WidgetTester tester) async {
    await show(tester, const Scaffold(body: AdminPaymentsPayoutsView()));
    await tapOn(tester, find.text('Worker Payout Approvals'));
  }

  Future<void> earningsScreen(WidgetTester tester) => show(tester, const WorkerEarningsPayoutScreen());

  Future<void> askPayout(WidgetTester tester, String rupees) async {
    await tester.enterText(find.widgetWithText(TextFormField, tr('worker.common.amount')), rupees);
    await tapOn(tester, find.text(tr('worker.earnings_payout.confirm_payout_request')));
  }

  Future<void> payWithUtr(WidgetTester tester, String utr) async {
    await tapOn(tester, find.text('Approve'));
    await tester.enterText(find.byKey(const Key('admin_reason')), utr);
    await tapOn(tester, inDialog(find.text('Approve')));
  }

  Future<void> settleDialog(WidgetTester tester) async {
    await tapOn(tester, find.byKey(const Key('settle_$workerProfileId')));
    await tester.enterText(find.byKey(const Key('settle_reason')), 'Cash handed over');
  }

  Future<void> cancelDialog(WidgetTester tester) async {
    await show(tester, const Scaffold(body: BookingsListView()));
    final button = find.widgetWithText(TextButton, tr('bookings_list.cancel'));
    await tapOn(tester, button.evaluate().isNotEmpty ? button : find.text(tr('bookings_list.cancel')));
  }

  Future<void> rescheduleDialog(WidgetTester tester) async {
    await show(tester, const Scaffold(body: BookingsListView()));
    await tapOn(tester, find.text(tr('bookings_list.reschedule')));
    await tapOn(tester, find.text('02:00 PM - 04:00 PM'));
  }

  Future<void> declineSheet(WidgetTester tester, FakeBooking job) async {
    await workerOpens(tester, job);
    await tapOn(tester, find.byKey(const Key('decline_assigned_job')));
  }

  Future<void> refundDialog(WidgetTester tester) async {
    await show(tester, const Scaffold(body: AdminPaymentsPayoutsView()));
    await tapOn(tester, find.widgetWithText(OutlinedButton, 'Refund').evaluate().isNotEmpty ? find.widgetWithText(OutlinedButton, 'Refund') : find.text('Refund'));
    await tester.enterText(inDialog(find.byType(TextField)), 'Job was not done');
  }

  Future<void> problemSheet(WidgetTester tester) async {
    await show(
      tester,
      Scaffold(
        body: Builder(builder: (context) => TextButton(onPressed: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const ReportProblemSheet()), child: const Text('open'))),
      ),
    );
    await tapOn(tester, find.text('open'));
    await tester.enterText(find.byKey(const Key('problem_description')), 'Fan still not working');
  }

  Future<void> resolveDialog(WidgetTester tester, String reply) async {
    await tester.tap(find.textContaining(backend.customerTickets.single['subject'] as String).first); // ensureVisible would swipe the tabs
    await settle(tester);
    await tester.tap(find.text('Resolve'));
    await settle(tester);
    await tester.enterText(inDialog(find.byType(TextField)).first, reply);
    await tester.enterText(inDialog(find.byType(TextField)).last, 'Visit arranged');
  }

  // ---- 1. Book to payout ---------------------------------------------------

  journey('J1: book, accept, start with PIN, complete, cash, admin sees it, payout paid with UTR', (tester) async {
    await confirmScreen(tester);
    await tapOn(tester, find.text('Confirm Booking'));
    final job = backend.bookings.values.single;

    await workerOpens(tester, job);
    await tapOn(tester, find.text(voice.t('accept_job')));
    await workerOpens(tester, job);
    await tapOn(tester, find.text(tr('worker.task_details.start_transit_on_the')));
    await workerOpens(tester, job);
    await tapOn(tester, find.text(voice.t('arrived_at_location')));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await tester.enterText(inDialog(find.byType(TextField)), FakeBackend.startOtp);
    await tapOn(tester, inDialog(find.byType(ElevatedButton)));
    expect(job.status, 'WORK_IN_PROGRESS');
    job
      ..status = 'COMPLETED' // completion by PIN or customer confirm is journeys_test 1
      ..earnedPaise = job.subtotalPaise * 85 ~/ 100;

    await workerOpens(tester, job);
    await tapOn(tester, find.byKey(const Key('confirm_cash_button')));
    await tester.enterText(find.byKey(const Key('worker_cash_amount')), '352.82');
    await settle(tester);
    await tapOn(tester, find.widgetWithText(ElevatedButton, tr('worker.task_details.cash_received')));
    expect(job.cashConfirmed, isTrue);

    await customerTracks(tester, job);
    expect(find.text(tr('active_booking_tracking.payment_settled', {'paymentStatus': tr('payment_status_paid_cash')})), findsOneWidget);
    expect(find.textContaining('352.82'), findsWidgets);

    await show(tester, const Scaffold(body: AdminCashCollectionView()));
    expect(find.text('₹352.82'), findsWidgets);
    await settleDialog(tester);
    await tapOn(tester, find.text('Confirm Settle'));
    expect(backend.settlements, [35282]);
    expect(find.text('₹0.00'), findsWidgets);

    await earningsScreen(tester);
    await askPayout(tester, '254.15');
    expect(backend.workerPayouts.single['amountPaise'], 25415);

    await adminPayoutsScreen(tester);
    expect(find.textContaining('254.15'), findsWidgets);
    await payWithUtr(tester, 'UTR123456789');
    expect(backend.workerPayouts.single['status'], 'PAID');
    expect(backend.workerPayouts.single['providerReference'], 'UTR123456789');

    await earningsScreen(tester);
    await tapOn(tester, find.text(tr('worker.earnings_payout.payouts_destinations')));
    expect(find.textContaining('254.15'), findsWidgets);
    expect(find.textContaining(tr('worker.earnings_payout.status_paid')), findsWidgets);
    expect(find.textContaining('UTR123456789'), findsWidgets, reason: 'the worker can match it in the bank');
  });

  // ---- 2. Cancel before arrival --------------------------------------------

  journey('J2: cancel before arrival shows the rule, then worker and admin see it cancelled', (tester) async {
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true);
    await cancelDialog(tester);
    expect(inDialog(find.textContaining('free')), findsWidgets, reason: 'the rule is on the dialog');
    await tapOn(tester, find.text(tr('bookings_list.confirm_cancellation')));
    expect(job.status, 'CANCELLED');
    await poll(tester);
    expect(worker.tasksNotifier.value.single.status.name, 'rejected');
    await customerTracks(tester, job);
    expect(find.text(tr('booking_status_cancelled')), findsWidgets);
    await show(tester, const Scaffold(body: AdminBookingsView()));
    expect(find.text('CANCELLED'), findsWidgets);
  });

  // ---- 3. Reschedule -------------------------------------------------------

  journey('J3: reschedule; the worker and the admin see the new time', (tester) async {
    final day = DateTime.now().add(const Duration(days: 3));
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true, start: DateTime(day.year, day.month, day.day, 9));
    await rescheduleDialog(tester);
    await tapOn(tester, find.text('Confirm New Schedule'));
    expect(job.start.hour, 14);
    await workerOpens(tester, job);
    expect(find.textContaining('02:00 PM - 04:00 PM'), findsWidgets);
    await show(tester, const Scaffold(body: AdminBookingsView()));
    expect(find.textContaining(' 14:00'), findsWidgets);
  });

  // ---- 4. Decline, timeout, reassign ---------------------------------------

  journey('J4: the worker declines, admin reassigns, the offer times out, admin assigns again', (tester) async {
    final job = backend.addBooking(status: 'ASSIGNED', assigned: true);
    await declineSheet(tester, job);
    await tapOn(tester, find.text(tr('worker.task_details.submit_decline')));
    expect(job.status, 'ASSIGNING_WORKER');
    await customerTracks(tester, job);
    expect(find.text('Vikram Singh'), findsNothing);

    Future<void> adminAssigns() async {
      await show(tester, const Scaffold(body: AdminBookingsView()));
      await tapOn(tester, find.text('Assign Worker'));
      await tapOn(tester, find.text('Vikram Singh'));
      expect(job.status, 'ASSIGNED');
    }

    await adminAssigns();
    await customerTracks(tester, job);
    expect(find.text('Vikram Singh'), findsWidgets);
    job // the server's 5 minute offer timeout (worker-dispatch.service.ts:350)
      ..status = 'ASSIGNING_WORKER'
      ..workerId = null;
    await customerTracks(tester, job);
    expect(find.text('Vikram Singh'), findsNothing);
    await adminAssigns();
    await workerOpens(tester, job);
    expect(find.byKey(const Key('task_accept_offer')), findsOneWidget);
  });

  // ---- 5. Refund -----------------------------------------------------------

  journey('J5: the admin refunds; the customer sees it, the worker is not asked for cash', (tester) async {
    final job = backend.addBooking(status: 'COMPLETED', assigned: true);
    backend.addPayment(job);
    await refundDialog(tester);
    await tapOn(tester, find.text('Issue Refund'));
    expect(backend.refunds.single['amountPaise'], 35282);
    await customerTracks(tester, job);
    expect(find.textContaining('Ceiling Fan Repair'), findsWidgets, reason: 'the booking is on screen');
    expect(find.text(tr('active_booking_tracking.post_service_payment_due')), findsNothing, reason: 'never ask for the money again');
    knownBug('the customer cannot see the refund on a finished booking', () => expect(find.textContaining(RegExp('[Rr]efund')), findsWidgets));
    await workerOpens(tester, job);
    await tapOn(tester, find.byKey(const Key('confirm_cash_button')));
    expect(find.byKey(const Key('worker_cash_amount')), findsNothing, reason: 'the worker is not asked for cash');
  });

  // ---- 6. Support ticket ---------------------------------------------------

  journey('J6: customer ticket, admin reply, customer reads it', (tester) async {
    await problemSheet(tester);
    await tapOn(tester, find.byKey(const Key('problem_send')));
    expect(backend.customerTickets, hasLength(1));
    await show(tester, const Scaffold(body: AdminSupportInboxView()));
    expect(tester.takeException(), isNull, reason: 'a real 36 character ticket id fits');
    await tester.tap(find.textContaining(backend.customerTickets.single['subject'] as String).first);
    await settle(tester);
    expect(find.textContaining('Write internal note'), findsNothing, reason: 'the box under "Reply to customer" does not call itself internal');
    await resolveDialog(tester, 'We will visit tomorrow');
    expect(inDialog(find.textContaining('they will see it')), findsOneWidget, reason: 'the admin is told who reads it');
    await tapOn(tester, inDialog(find.text('Resolve')));
    expect(backend.customerTickets.single['status'], 'RESOLVED');
    await show(tester, const Scaffold(body: CustomerTicketsTab()));
    expect(find.textContaining('We will visit tomorrow'), findsWidgets);
    expect(find.textContaining(RegExp('resolved', caseSensitive: false)), findsWidgets);
  });

  // ---- The same steps with one thing going wrong ---------------------------

  FakeBooking assignedJob(String status) => backend.addBooking(status: status, assigned: true);
  FakeBooking cashJob() => assignedJob('COMPLETED')
    ..cashConfirmed = true
    ..earnedPaise = 25415;
  late FakeBooking job;
  Finder said(String text) => find.textContaining(text);

  /// Every step that moves money or a booking: how to reach its button, and how to count what it did.
  final steps = <_Step>[
    _Step('customer books', 'POST /bookings',
        arrange: () {},
        open: confirmScreen,
        commit: () => find.text('Confirm Booking'),
        done: () => backend.bookings.length,
        success: () => find.text('Booking received!')),
    _Step('worker accepts', '/accept',
        arrange: () => job = backend.addBooking(),
        open: (t) => workerOpens(t, job),
        commit: () => find.text(voice.t('accept_job')),
        done: () => job.workerId == workerProfileId && job.status == 'ASSIGNED' ? 1 : 0,
        success: () => inSnack(tr('worker.task_details.job_accepted_you_can'))),
    _Step('worker sets off', '/status',
        arrange: () => job = assignedJob('ASSIGNED'),
        open: (t) => workerOpens(t, job),
        commit: () => find.text(tr('worker.task_details.start_transit_on_the')),
        done: () => job.status == 'WORKER_EN_ROUTE' ? 1 : 0,
        success: () => inSnack(tr('worker.task_details.status_updated_to_on'))),
    _Step('worker records cash', '/collect-cash',
        arrange: () => job = assignedJob('COMPLETED'),
        open: (t) async {
          await workerOpens(t, job);
          await tapOn(t, find.byKey(const Key('confirm_cash_button')));
          if (find.byKey(const Key('worker_cash_amount')).evaluate().isNotEmpty) {
            await t.enterText(find.byKey(const Key('worker_cash_amount')), '352.82');
            await settle(t);
          }
        },
        commit: () => find.widgetWithText(ElevatedButton, tr('worker.task_details.cash_received')),
        done: () => job.cashConfirmed ? 1 : 0,
        success: () => inSnack(tr('worker.task_details.amount_cash_recorded', {'amount': '₹352.82'}))),
    _Step('admin settles cash', '/settle',
        arrange: () => job = cashJob(),
        open: (t) async {
          await show(t, const Scaffold(body: AdminCashCollectionView()));
          if (find.byKey(const Key('settle_$workerProfileId')).evaluate().isNotEmpty) await settleDialog(t);
        },
        commit: () => find.text('Confirm Settle'),
        done: () => backend.settlements.length,
        success: () => said('Settled ₹')),
    _Step('worker asks for a payout', '/payouts/request',
        arrange: () => job = cashJob()..cashHandedIn = true,
        open: (t) async {
          await earningsScreen(t);
          final field = find.widgetWithText(TextFormField, tr('worker.common.amount'));
          if (field.evaluate().isNotEmpty) await t.enterText(field, '254.15');
          await settle(t);
        },
        commit: () => find.widgetWithText(ElevatedButton, tr('worker.earnings_payout.confirm_payout_request')),
        done: () => backend.workerPayouts.length,
        success: () => inSnack(tr('worker.earnings_payout.payout_of_amountrupees_requested', {'amountRupees': '₹254.15'}))),
    _Step('admin pays with a UTR', '/status',
        arrange: () => backend.addPayout(25415),
        open: (t) async {
          await adminPayoutsScreen(t);
          if (find.text('Approve').evaluate().isEmpty) return;
          await tapOn(t, find.text('Approve'));
          await t.enterText(find.byKey(const Key('admin_reason')), 'UTR123456789');
        },
        commit: () => inDialog(find.text('Approve')),
        done: () => backend.workerPayouts.where((p) => p['status'] == 'PAID').length,
        success: () => said('Payout marked as')),
    _Step('customer cancels', '/cancel',
        arrange: () => job = assignedJob('ASSIGNED'),
        open: (t) async {
          await show(t, const Scaffold(body: BookingsListView()));
          final button = find.text(tr('bookings_list.cancel'));
          if (button.evaluate().isNotEmpty) await tapOn(t, button);
        },
        commit: () => find.text(tr('bookings_list.confirm_cancellation')),
        done: () => job.status == 'CANCELLED' ? 1 : 0,
        success: () => inSnack(tr('bookings_list.booking_cancelled_successfully'))),
    _Step('customer reschedules', '/reschedule',
        arrange: () {
          final day = DateTime.now().add(const Duration(days: 3));
          job = backend.addBooking(status: 'ASSIGNED', assigned: true, start: DateTime(day.year, day.month, day.day, 9));
        },
        open: rescheduleDialog,
        commit: () => find.text('Confirm New Schedule'),
        done: () => job.start.hour == 14 ? 1 : 0,
        success: () => inSnack(tr('bookings_list.booking_rescheduled_successfully'))),
    _Step('worker declines', '/decline',
        arrange: () => job = assignedJob('ASSIGNED'),
        open: (t) async {
          await workerOpens(t, job);
          final button = find.byKey(const Key('decline_assigned_job'));
          if (button.evaluate().isNotEmpty) await tapOn(t, button);
        },
        commit: () => find.text(tr('worker.task_details.submit_decline')),
        done: () => job.status == 'ASSIGNING_WORKER' ? 1 : 0,
        success: () => find.descendant(of: find.byType(SnackBar), matching: find.textContaining('declined'))),
    _Step('admin assigns', '/assign',
        arrange: () => job = backend.addBooking(status: 'ASSIGNING_WORKER'),
        open: (t) async {
          await show(t, const Scaffold(body: AdminBookingsView()));
          if (find.text('Assign Worker').evaluate().isNotEmpty) await tapOn(t, find.text('Assign Worker'));
        },
        commit: () => find.text('Vikram Singh'),
        done: () => job.status == 'ASSIGNED' ? 1 : 0,
        success: () => inSnack('Worker manually assigned to booking.')),
    _Step('admin refunds', '/refund',
        arrange: () => backend.addPayment(job = assignedJob('COMPLETED')),
        open: (t) async {
          await show(t, const Scaffold(body: AdminPaymentsPayoutsView()));
          if (find.text('Refund').evaluate().isNotEmpty) await refundDialog(t);
        },
        commit: () => find.text('Issue Refund'),
        done: () => backend.refunds.length,
        success: () => said('Refund processed successfully')),
    _Step('customer raises a ticket', 'POST /support/tickets',
        arrange: () {},
        open: problemSheet,
        commit: () => find.byKey(const Key('problem_send')),
        done: () => backend.customerTickets.length,
        success: () => find.text(tr('ticket.sent'))),
    _Step('admin answers the ticket', '/resolve',
        arrange: () => backend.customerTickets.add({'id': 'T-1', 'customerId': customerUserId, 'subject': 'Fan', 'description': 'Still broken', 'status': 'OPEN', 'priority': 'MEDIUM', 'category': 'TECHNICAL', 'createdAt': DateTime.now().toUtc().toIso8601String()}),
        open: (t) async {
          await show(t, const Scaffold(body: AdminSupportInboxView()));
          await resolveDialog(t, 'We will visit tomorrow');
        },
        commit: () => inDialog(find.text('Resolve')),
        done: () => backend.customerTickets.single['status'] == 'RESOLVED' ? 1 : 0,
        success: () => find.text('Ticket resolved')),
  ];

  /// Breaks in the app today, by "step / fault". See CROSS_APP_FINDINGS.md.
  const bugs = <String, String>{
    'customer books / killed': 'the booking retry key lives only in the screen, so booking again after a restart makes a second booking',
    'customer raises a ticket / killed': 'the ticket retry key lives only in the sheet, so a second ticket is opened',
  };

  void noErrors(WidgetTester tester) => expect(tester.takeException(), isNull);

  bool here(Finder f) => f.evaluate().isNotEmpty;

  for (final step in steps) {
    for (final fault in [Fault.offline, Fault.serverError, Fault.answerLost, Fault.expiredToken]) {
      final name = '${step.name} / ${fault.name}';
      journey('F $name', (tester) async {
        step.arrange();
        await step.open(tester);
        expect(step.done(), 0);
        backend.inject(fault, step.route);
        await tapOn(tester, step.commit());
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(backend.faultHits, 1, reason: 'the fault was met');
        final first = step.done();
        final claimed = here(step.success());
        final raw = [for (final text in ['RAW_SERVER_TEXT', 'ApiException', 'ClientException', 'INTERNAL_SERVER', 'INVALID_TOKEN']) if (here(find.textContaining(text))) text];

        // The way forward: the same button, or the screen opened again (as after a restart)
        if (fault != Fault.expiredToken) {
          await tester.pump(const Duration(seconds: 10)); // the message has gone, as it would by the next try
          await settle(tester);
          if (!here(step.commit())) await step.open(tester);
          if (here(step.commit())) await tapAgain(tester, step.commit());
          await settle(tester);
        }
        noErrors(tester);
        void correct() {
          expect(raw, isEmpty, reason: 'no raw error text');
          switch (fault) {
            case Fault.offline || Fault.serverError:
              expect(first, 0, reason: 'nothing happened');
              expect(claimed, isFalse, reason: 'no success on failure');
            case Fault.answerLost:
              expect(claimed, isFalse, reason: 'the answer never came');
            case Fault.expiredToken:
              expect(first, 1, reason: 'the token is refreshed and the step goes through');
          }
          expect(step.done(), 1, reason: 'done exactly once after trying again');
        }

        bugs.containsKey(name) ? knownBug(bugs[name]!, correct) : correct();
      });
    }

    journey('F ${step.name} / screen thrown away before the answer, then opened again', (tester) async {
      step.arrange();
      await step.open(tester);
      // The server does the work, the app never learns it, and the screen is thrown away
      backend.inject(Fault.answerLost, step.route);
      await tapOn(tester, step.commit());
      expect(backend.faultHits, 1, reason: 'the fault was met');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      await step.open(tester);
      if (here(step.commit())) await tapAgain(tester, step.commit());
      await settle(tester);
      noErrors(tester);
      noRawText();
      void correct() => expect(step.done(), 1, reason: 'once, also after a restart');
      final name = '${step.name} / killed';
      bugs.containsKey(name) ? knownBug(bugs[name]!, correct) : correct();
    });

    journey('F ${step.name} / slow answer and a second tap', (tester) async {
      step.arrange();
      await step.open(tester);
      final wait = backend.holds[step.route.split(' ').last] = Completer<void>();
      await tapOn(tester, step.commit());
      await tapAgain(tester, step.commit());
      expect(here(step.success()), isFalse, reason: 'no success before the answer');
      wait.complete();
      await settle(tester);
      noErrors(tester);
      noRawText();
      void correct() => expect(step.done(), 1, reason: 'once, however often it is tapped');
      final name = '${step.name} / double tap';
      bugs.containsKey(name) ? knownBug(bugs[name]!, correct) : correct();
    });
  }

  // ---- A list that cannot load must not read as "nothing" or "zero" --------

  void load(String name, String route, Future<void> Function(WidgetTester tester) open, List<Pattern> falseClaims, {String? bug}) {
    for (final fault in [Fault.offline, Fault.serverError]) {
      journey('L $name / ${fault.name}', (tester) async {
        job = cashJob();
        backend.addPayment(job);
        backend.addPayout(100);
        backend.inject(fault, route, sticky: true);
        await open(tester);
        await tester.pump(const Duration(seconds: 40));
        await settle(tester);
        expect(backend.faultHits, greaterThan(0), reason: 'the fault was met');
        noErrors(tester);
        noRawText();
        void honest() {
          for (final claim in falseClaims) {
            expect(find.textContaining(claim), findsNothing, reason: 'not loaded is not "$claim"');
          }
        }

        bug == null ? honest() : knownBug(bug, honest);
      });
    }
  }

  load('customer bookings', 'GET /bookings', (t) => show(t, const Scaffold(body: BookingsListView())), [tr('bookings_list.empty_all'), tr('bookings_list.no_bookings_yet')]);
  load('customer tickets', 'GET /customer/support/tickets', (t) => show(t, const Scaffold(body: CustomerTicketsTab())), [tr('customer_support.no_support_tickets_raised_yet')]);
  load('worker earnings', 'GET /worker/payments/account', earningsScreen, [RegExp(r'₹ ?0\b')]);
  load('admin payouts', 'GET /admin/payouts', adminPayoutsScreen, ['No Payout'], bug: 'a payout list that failed to load reads "No Payouts" (admin_repository.dart:751)');
  load('admin payments', 'GET /admin/payments', (t) => show(t, const Scaffold(body: AdminPaymentsPayoutsView())), ['No Payments', 'No customer payments'], bug: 'a payment list that failed to load reads "No Payments"');
  load('admin cash', 'GET /admin/cash-collection/workers', (t) => show(t, const Scaffold(body: AdminCashCollectionView())), ['₹0.00', 'No worker', 'No cash']);
  load('admin bookings', 'GET /admin/bookings', (t) => show(t, const Scaffold(body: AdminBookingsView())), ['No Bookings', 'No bookings']);
  load('admin tickets', 'GET /admin/support-safety/tickets', (t) => show(t, const Scaffold(body: AdminSupportInboxView())), ['No tickets']);

  for (final fault in [Fault.serverError]) {
    journey('L admin ticket error wording / ${fault.name}', (tester) async {
      backend.inject(fault, 'GET /admin/support-safety/tickets', sticky: true);
      await show(tester, const Scaffold(body: AdminSupportInboxView()));
      await tester.pump(const Duration(seconds: 40));
      await settle(tester);
      expect(find.textContaining('may still have gone through'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });
  }

  // ---- A push tapped after the booking has moved on -------------------------

  journey('P customer taps a push for a booking that is gone', (tester) async {
    await show(tester, const ActiveBookingTrackingScreen(bookingId: 'aaaaaaaa-0000-4000-8000-999999999999'));
    noRawText();
    expect(find.text(tr('active_booking_tracking.booking_not_found')), findsOneWidget);
    expect(find.byType(BackButton).evaluate().isNotEmpty || find.byType(ElevatedButton).evaluate().isNotEmpty || find.byType(AppBar).evaluate().isNotEmpty, isTrue);
  });

  journey('P customer taps an old push for a cancelled booking', (tester) async {
    final gone = assignedJob('CANCELLED');
    await customerTracks(tester, gone);
    expect(find.text(tr('booking_status_cancelled')), findsWidgets);
    expect(find.text(FakeBackend.startOtp), findsNothing);
  });

  journey('P worker taps a push for a job given to someone else', (tester) async {
    final gone = backend.addBooking(status: 'ASSIGNED')..workerId = 'somebody-else';
    await show(tester, WorkerTaskDetailsScreen(taskId: gone.id));
    noRawText();
    knownBug('a job that is no longer yours reads as an internet problem', () => expect(find.textContaining(tr('common.check_internet')), findsNothing));
    expect(find.byKey(const Key('task_accept_offer')), findsNothing);
    expect(find.textContaining('12A'), findsNothing, reason: 'not this worker’s customer any more');
  });

  journey('P worker acts from a screen that is behind: the booking was cancelled', (tester) async {
    job = assignedJob('ASSIGNED');
    await workerOpens(tester, job);
    job.status = 'CANCELLED';
    await tapOn(tester, find.text(tr('worker.task_details.start_transit_on_the')));
    noRawText();
    expect(job.status, 'CANCELLED');
    expect(inSnack(tr('worker.task_details.status_updated_to_on')), findsNothing);
  });

  // ---- Two admins on the same item -----------------------------------------

  for (final decision in ['Approve', 'Reject']) {
    journey('A two admins: $decision on a payout the other has paid', (tester) async {
      final payout = backend.addPayout(25415);
      await adminPayoutsScreen(tester);
      payout
        ..['status'] = 'PAID'
        ..['providerReference'] = 'FIRST-UTR';
      await tapOn(tester, find.text(decision));
      await tester.enterText(find.byKey(const Key('admin_reason')), 'SECOND-UTR');
      await tapOn(tester, inDialog(find.text(decision)));
      noRawText();
      expect(payout['status'], 'PAID');
      expect(payout['providerReference'], 'FIRST-UTR');
      expect(find.textContaining('Payout marked as'), findsNothing);
      expect(find.textContaining('Payout not updated'), findsOneWidget);
      expect(find.text(decision), findsNothing, reason: 'the list is read again');
    });
  }

  journey('A two admins settle the same cash', (tester) async {
    job = cashJob();
    await show(tester, const Scaffold(body: AdminCashCollectionView()));
    await settleDialog(tester);
    backend.settlements.add(job.totalPaise); // the other admin
    await tapOn(tester, find.text('Confirm Settle'));
    noRawText();
    expect(backend.settlements, hasLength(1));
    expect(find.textContaining('Settlement failed'), findsOneWidget);
    expect(find.textContaining('Settled ₹'), findsNothing);
  });

  journey('A two admins refund the same payment', (tester) async {
    job = assignedJob('COMPLETED');
    final payment = backend.addPayment(job);
    await refundDialog(tester);
    backend.refunds.add({'id': 'rf-other', 'paymentId': payment['id'], 'amountPaise': job.totalPaise});
    await tapOn(tester, find.text('Issue Refund'));
    noRawText();
    expect(backend.refunds, hasLength(1));
    expect(find.textContaining('Refund failed'), findsOneWidget);
    expect(find.textContaining('Refund processed'), findsNothing);
  });

  journey('A two admins assign the same booking to different workers', (tester) async {
    job = backend.addBooking(status: 'ASSIGNING_WORKER');
    await show(tester, const Scaffold(body: AdminBookingsView()));
    await tapOn(tester, find.text('Assign Worker'));
    job
      ..status = 'ASSIGNED'
      ..workerId = 'somebody-else';
    await tapOn(tester, find.text('Vikram Singh'));
    noRawText();
    expect(job.workerId, 'somebody-else');
    expect(inSnack('Worker manually assigned to booking.'), findsNothing);
  });

  journey('J6b: a note on a complaint logged by the office is labelled internal', (tester) async {
    backend.customerTickets.add({'id': 'T-9', 'customerId': customerUserId, 'loggedById': 'staff-1', 'subject': 'Phoned in', 'description': 'Late', 'status': 'OPEN', 'priority': 'MEDIUM', 'category': 'GENERAL', 'createdAt': DateTime.now().toUtc().toIso8601String()});
    await show(tester, const Scaffold(body: AdminSupportInboxView()));
    await resolveDialog(tester, 'Called back');
    expect(inDialog(find.textContaining('internal')), findsOneWidget);
    expect(inDialog(find.textContaining('they will see it')), findsNothing);
  });

  journey('J5b: a refund over the approval limit is not reported as processed', (tester) async {
    job = backend.addBooking(subtotalPaise: 300000, status: 'COMPLETED', assigned: true);
    backend.addPayment(job);
    await refundDialog(tester);
    for (final ask in ['the first ask', 'asking again while it waits']) {
      await tapOn(tester, find.text('Issue Refund'));
      expect(backend.refunds, isEmpty, reason: 'it waits for the founder');
      expect(find.textContaining('Refund processed'), findsNothing, reason: ask);
      expect(find.textContaining('No money has been refunded yet'), findsOneWidget, reason: ask);
      if (ask == 'the first ask') await refundDialog(tester);
    }
    expect(backend.approvalsAsked, 2);
  });

  journey('A two admins answer the same ticket', (tester) async {
    final ticket = {'id': 'T-1', 'customerId': customerUserId, 'subject': 'Fan', 'description': 'Still broken', 'status': 'OPEN', 'priority': 'MEDIUM', 'category': 'TECHNICAL', 'createdAt': DateTime.now().toUtc().toIso8601String()};
    backend.customerTickets.add(ticket);
    await show(tester, const Scaffold(body: AdminSupportInboxView()));
    await resolveDialog(tester, 'Second answer');
    ticket
      ..['status'] = 'RESOLVED'
      ..['agentNotes'] = 'First answer';
    await tapOn(tester, inDialog(find.text('Resolve')));
    knownBug('the second answer silently replaces the first one the customer may have read (no status check, support-safety.controller.ts:244)',
        () => expect(ticket['agentNotes'], 'First answer'));
  });
}

class _Step {
  _Step(this.name, this.route, {required this.arrange, required this.open, required this.commit, required this.done, required this.success});
  final String name;
  final String route;
  final void Function() arrange;
  final Future<void> Function(WidgetTester tester) open;
  final Finder Function() commit;
  final int Function() done;
  final Finder Function() success;
}
