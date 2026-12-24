import 'dart:convert';

import 'package:fixkaro_app/core/l10n/status_labels.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/booking/presentation/chat_screen.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';
import 'package:fixkaro_app/features/profile/data/notification_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/notifications_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/cash_upi_earnings_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_customer_no_show_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_payout_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_job_chat_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_notifications_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_verification_summary_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/real_font.dart';

/// Loading, failed and empty states on the busiest customer and worker screens, and the last
/// worker strings that were only in English.

/// The server is down until a test says otherwise.
bool _down = true;
Map<String, Object> _answers = {};

http.Client _client() => MockClient((request) async {
      http.Response reply(int status, Object body) =>
          http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
      if (!_down) {
        for (final e in _answers.entries) {
          if (!request.url.path.endsWith(e.key)) continue;
          if (e.value == 404 || e.value == 500) {
            return reply(e.value as int, {'success': false, 'error': {'code': 'REFUSED', 'message': 'refused'}});
          }
          return reply(200, {'success': true, 'data': e.value});
        }
        return reply(200, {'success': true, 'data': <Object>[]});
      }
      return reply(500, {'success': false, 'error': {'code': 'INTERNAL_ERROR', 'message': 'down'}});
    });

/// A test whose requests, including the worker repository's, go to the server above.
void _screenTest(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) => http.runWithClient(() async {
        tester.view.physicalSize = const Size(1200, 2600);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({});
          await FixKaroStorageService.instance.init();
          await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
        });
        // Built inside this zone, so it keeps the fake server
        WorkerRepository.instance.isLoggedInNotifier.value = true;
        await body(tester);
        await tester.pumpWidget(const SizedBox());
      }, _client));
}

Future<void> _show(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: screen)));
  await tester.pumpAndSettle();
}

/// Retry with the server back
Future<void> _retry(WidgetTester tester, Finder button) async {
  _down = false;
  await tester.tap(button.first);
  await tester.pumpAndSettle();
}

final _loadFailedRetry = find.byKey(const Key('load_failed_retry'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = FixKaroLocalization.instance;

  setUp(() {
    _down = true;
    _answers = {};
    l10n.currentLanguageNotifier.value = FixKaroLocalization.english;
  });

  group('worker screens: a failed load is not an empty list', () {
    _screenTest('jobs tab', (tester) async {
      await _show(tester, const WorkerTasksView());
      expect(_loadFailedRetry, findsOneWidget);
      await _retry(tester, _loadFailedRetry);
      expect(_loadFailedRetry, findsNothing);
      expect(find.text(tr('worker.tasks.refresh_jobs')), findsOneWidget);
    });

    _screenTest('home dashboard', (tester) async {
      await tester.runAsync(WorkerRepository.instance.refreshTasksFromBackend);
      await _show(tester, WorkerDashboardView(onNavigateToTab: (_) {}));
      final failed = find.byKey(const Key('dashboard_jobs_failed'));
      await tester.ensureVisible(failed);
      expect(find.text(tr('worker.dashboard.refresh_opportunities')), findsNothing);
      await _retry(tester, find.text(tr('fixkaro_widgets.retry')));
      expect(failed, findsNothing);
      expect(find.text(tr('worker.dashboard.refresh_opportunities')), findsOneWidget);
    });

    _screenTest('notifications are fetched when opened', (tester) async {
      await _show(tester, const WorkerNotificationsView());
      expect(find.text(tr('worker.notifications.no_notifications')), findsNothing);
      await _retry(tester, _loadFailedRetry);
      expect(find.text(tr('worker.notifications.no_notifications')), findsOneWidget);
    });

    _screenTest('job chat', (tester) async {
      await _show(tester, const WorkerJobChatScreen(jobId: 'j1', clientName: 'Asha', taskNumber: 'FK-1'));
      expect(find.text(tr('worker.job_chat.no_messages_yet')), findsNothing);
      await _retry(tester, _loadFailedRetry);
      expect(find.text(tr('worker.job_chat.no_messages_yet')), findsOneWidget);
    });

    _screenTest('a job that could not be read is not "not found"', (tester) async {
      await _show(tester, const WorkerTaskDetailsScreen(taskId: 'unknown-job'));
      expect(find.text(tr('worker.task_details.task_not_found')), findsNothing);
      _answers = {'unknown-job': 404};
      await _retry(tester, _loadFailedRetry);
      expect(find.text(tr('worker.task_details.task_not_found')), findsOneWidget);
    });

    _screenTest('earnings: balances and payouts are not guessed', (tester) async {
      _answers = {'payments/account': <String, Object>{}};
      await _show(tester, const WorkerEarningsView());
      expect(find.byKey(const Key('earnings_load_failed')), findsOneWidget);
      expect(find.text(tr('worker.earnings.no_recent_payouts_yet')), findsNothing);
      await _retry(tester, find.text(tr('retry')));
      expect(find.byKey(const Key('earnings_load_failed')), findsNothing);
      expect(find.text(tr('worker.earnings.no_recent_payouts_yet')), findsOneWidget);
    });

    _screenTest('payouts screen shows Retry instead of zero balances', (tester) async {
      await _show(tester, const WorkerEarningsPayoutScreen());
      expect(find.text(tr('worker.earnings_payout.could_not_load_financial')), findsOneWidget);
      expect(find.text(tr('worker.common.retry')), findsOneWidget);
    });
  });

  group('QA follow-ups', () {
    final booking404 = {'bookings/gone/tracking': 404, 'bookings/gone': 404};

    _screenTest('tracking read but booking read failed: Retry, not "not found"', (tester) async {
      _down = false;
      _answers = {'bookings/b9/tracking': <String, Object>{}, 'bookings/b9': 500};
      await tester.pumpWidget(const MaterialApp(home: ActiveBookingTrackingScreen(bookingId: 'b9')));
      await tester.pumpAndSettle();
      expect(_loadFailedRetry, findsOneWidget);
      expect(find.text(tr('active_booking_tracking.booking_not_found')), findsNothing);
    });

    _screenTest('a booking the server does not know is "not found"', (tester) async {
      _down = false;
      _answers = booking404;
      await tester.pumpWidget(const MaterialApp(home: ActiveBookingTrackingScreen(bookingId: 'gone')));
      await tester.pumpAndSettle();
      expect(find.text(tr('active_booking_tracking.booking_not_found')), findsOneWidget);
      expect(_loadFailedRetry, findsNothing);
    });

    _screenTest('a failed job history is not "no completed jobs"', (tester) async {
      _down = false;
      _answers = {'jobs/history': 500};
      WorkerRepository.instance.tasksNotifier.value = [];
      await _show(tester, const WorkerTasksView());
      await tester.tap(find.byType(Tab).last);
      await tester.pumpAndSettle();
      expect(_loadFailedRetry, findsOneWidget);
      _answers = {};
      await tester.tap(_loadFailedRetry);
      await tester.pumpAndSettle();
      expect(_loadFailedRetry, findsNothing);
    });

    _screenTest('Retry after a failed refresh shows loading, not "no jobs"', (tester) async {
      final repo = WorkerRepository.instance;
      _down = false;
      await tester.runAsync(repo.refreshTasksFromBackend);
      _down = true;
      await tester.runAsync(repo.refreshTasksFromBackend);
      _down = false;
      final retry = repo.refreshTasksFromBackend();
      expect(repo.tasksLoadNotifier.value.loading, isTrue);
      await tester.pump();
      await tester.runAsync(() => retry);
      expect(repo.tasksLoadNotifier.value.loading, isFalse);
    });

    _screenTest('cash screen: a failed dashboard read is not zero rupees', (tester) async {
      await tester.runAsync(loadRealFont);
      _down = false;
      _answers = {'earnings/transactions': <String, Object>{}, 'performance': 500};
      await _show(tester, const CashUpiEarningsScreen());
      expect(find.text(tr('worker.cash_upi_earnings.failed_to_load_cash')), findsOneWidget);
      expect(find.text(tr('worker.cash_upi_earnings.total_outstanding')), findsNothing);
      _answers = {'earnings/transactions': <String, Object>{}, 'performance': <String, Object>{}};
      await tester.tap(find.text(tr('worker.common.retry')));
      await tester.pumpAndSettle();
      expect(find.text(tr('worker.cash_upi_earnings.total_outstanding')), findsOneWidget);
    });

    _screenTest('earnings: no zero balances while the first read is running', (tester) async {
      _down = false;
      _answers = {'payments/account': <String, Object>{}};
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WorkerEarningsView())));
      expect(find.text(tr('worker.earnings.recent_settlements')), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text(tr('worker.earnings.recent_settlements')), findsOneWidget);
    });
  });

  group('customer screens: a failed load is not an empty list', () {
    _screenTest('my bookings, server unreachable', (tester) async {
      ProfileRepository.instance.isLoggedInNotifier.value = true;
      addTearDown(() => ProfileRepository.instance.isLoggedInNotifier.value = false);
      await _show(tester, const BookingsListView());
      expect(find.text(tr('bookings_list.unable_to_load_bookings')), findsOneWidget);
      expect(find.text(tr('bookings_list.no_bookings_yet')), findsNothing);
    });

    _screenTest('booking chat', (tester) async {
      final booking = BookingModel.fromJson({'id': 'b1', 'status': 'PROFESSIONAL_ASSIGNED'});
      await tester.pumpWidget(MaterialApp(home: ChatScreen(booking: booking)));
      await tester.pumpAndSettle();
      expect(find.text(tr('chat.unable_to_load_messages')), findsOneWidget);
      expect(find.text(tr('chat.no_messages_yet')), findsNothing);
    });

    _screenTest('notifications', (tester) async {
      NotificationRepository.instance.notificationsNotifier.value = [];
      ProfileRepository.instance.isLoggedInNotifier.value = true;
      addTearDown(() => ProfileRepository.instance.isLoggedInNotifier.value = false);
      await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notifications_load_failed')), findsOneWidget);
      expect(find.text(tr('notifications.no_notifications_yet')), findsNothing);
      await tester.ensureVisible(find.text(tr('fixkaro_widgets.retry')));
      await _retry(tester, find.text(tr('fixkaro_widgets.retry')));
      expect(find.text(tr('notifications.no_notifications_yet')), findsOneWidget);
    });

    _screenTest('home with no catalog kept says it could not load', (tester) async {
      // The shared test setup seeds a catalog; this is a first run with none kept
      HomeRepository.seedCatalog([], []);
      await tester.runAsync(loadRealFont);
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();
      expect(find.text(tr('home.unable_to_load_services'), skipOffstage: false), findsOneWidget);
      expect(find.text(tr('home.no_services_available'), skipOffstage: false), findsNothing);
    });

    _screenTest('a booking that could not be read is not "not found"', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ActiveBookingTrackingScreen(bookingId: 'nope')));
      await tester.pumpAndSettle();
      expect(_loadFailedRetry, findsOneWidget);
      expect(find.text(tr('active_booking_tracking.booking_not_found')), findsNothing);
    });
  });

  group('worker strings follow the chosen language', () {
    test('server status codes are put into words; unknown ones stay as sent', () {
      expect(workerStatusLabel('PENDING'), 'Pending');
      l10n.currentLanguageNotifier.value = FixKaroLocalization.hindi;
      expect(workerStatusLabel('PENDING'), 'बाकी');
      expect(workerStatusLabel('SOMETHING_NEW'), 'SOMETHING_NEW');
    });

    _screenTest('verification summary in Hindi', (tester) async {
      l10n.currentLanguageNotifier.value = FixKaroLocalization.hindi;
      _down = false;
      _answers = {
        'kyc/status': {
          'documents': [
            {'documentType': 'PAN', 'status': 'PENDING'}
          ]
        }
      };
      await _show(tester, const WorkerVerificationSummaryScreen());
      expect(find.text('Partially Verified'), findsNothing);
      expect(find.text(tr('worker.verification_summary.partially_verified')), findsOneWidget);
      expect(find.textContaining('PENDING'), findsNothing);
    });

    _screenTest('no-show: the fallback message is in Hindi and claims no money', (tester) async {
      l10n.currentLanguageNotifier.value = FixKaroLocalization.hindi;
      _down = false;
      await _show(tester, const WorkerCustomerNoShowScreen(jobId: 'j', taskNumber: 't', customerName: 'Asha'));
      // Two contact attempts, then the ten minute wait
      for (final icon in [Icons.phone_in_talk_rounded, Icons.chat_bubble_outline_rounded]) {
        await tester.ensureVisible(find.byIcon(icon));
        await tester.tap(find.byIcon(icon));
        await tester.pumpAndSettle();
      }
      for (var i = 0; i < 601; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.ensureVisible(find.byIcon(Icons.person_off_rounded));
      await tester.tap(find.byIcon(Icons.person_off_rounded));
      await tester.pumpAndSettle();
      expect(find.text(tr('worker.no_show.recorded')), findsOneWidget);
      expect(find.textContaining('credited'), findsNothing);
    });
  });
}
