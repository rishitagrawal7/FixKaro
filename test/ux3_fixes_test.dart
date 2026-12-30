import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/reschedule_booking_modal.dart';
import 'package:fixkaro_app/features/booking/presentation/select_address_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_support_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_certificates_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_extra_work_quotes_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_material_requests_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_language_voice_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_performance_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_schedule_calendar_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_support_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';

/// Pilot UX fixes, round 3: no endless spinners, no silent empty lists, no made-up figures or successes,
/// no sheet that closes before its request has succeeded.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String en(String key) => commonStrings['en']![key]!;

  // ---------------------------------------------------------------------------------------------- customer
  group('address serviceability', () {
    const service = PopularService(
      id: 'srv-1', name: 'AC Deep Cleaning', description: 'd', price: '₹499', rating: 4.9, duration: '60 min', categoryId: 'ac');

    Future<void> pumpAddress(WidgetTester tester) async {
      ProfileRepository.instance.isLoggedInNotifier.value = true;
      AuthRepository.instance.currentUserNotifier.value = const AuthUser(id: 'c1', phone: '+91 99999 88888', role: 'CUSTOMER');
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.reset();
        ProfileRepository.instance.isLoggedInNotifier.value = false;
        AuthRepository.instance.currentUserNotifier.value = null;
      });
      await tester.pumpWidget(const MaterialApp(home: SelectAddressScreen(service: service)));
      await tester.pumpAndSettle();
    }

    // The bottom Continue button (its label changes while checking / outside the area)
    ElevatedButton continueButton(WidgetTester tester) => tester.widgetList<ElevatedButton>(find.byWidgetPredicate((w) => w is ElevatedButton)).last;

    testWidgets('outside the service area: clear message and booking blocked', (tester) async {
      await withServer({'/service-areas/check-eligibility': {'serviceAvailable': false}}, () async {
        await pumpAddress(tester);
        expect(find.text(en('area.outside')), findsOneWidget);
        expect(continueButton(tester).onPressed, isNull);
      });
    });

    testWidgets('check failed: message and Retry, booking blocked until the address is confirmed', (tester) async {
      await withServer({}, () async {
        await pumpAddress(tester);
        expect(find.byKey(const Key('serviceability_check_failed')), findsOneWidget);
        expect(find.text(en('area.check_failed')), findsOneWidget);
        expect(find.byKey(const Key('serviceability_retry')), findsOneWidget);
        // Unknown is not "served": no booking until the address is confirmed
        expect(continueButton(tester).onPressed, isNull);
      });
      // Retry with the server answering "served": the warning goes away
      await withServer({'/service-areas/check-eligibility': {'serviceAvailable': true}}, () async {
        await tester.tap(find.byKey(const Key('serviceability_retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('serviceability_check_failed')), findsNothing);
        expect(find.text(en('area.check_failed')), findsNothing);
        expect(continueButton(tester).onPressed, isNotNull);
      });
    });

    testWidgets('a served address enables Continue; the check runs for the address shown on open', (tester) async {
      var checks = 0;
      await http.runWithClient(() async {
        await pumpAddress(tester);
        expect(checks, greaterThan(0));
        expect(continueButton(tester).onPressed, isNotNull);
      }, () => MockClient((req) async {
            if (req.url.path.endsWith('/service-areas/check-eligibility')) {
              checks++;
              return http.Response(jsonEncode({'success': true, 'data': {'serviceAvailable': true}}), 200,
                  headers: {'content-type': 'application/json'});
            }
            return http.Response('{"success":false}', 404);
          }));
    });
  });

  group('reschedule never leaves a spinner', () {
    BookingModel booking() => BookingModel(
          id: 'bk-1',
          service: const PopularService(id: 's1', name: 'Tap Repair', description: 'd', price: '₹299', rating: 4.5, duration: '45 mins', categoryId: 'plumbing'),
          address: const UserAddress(id: 'a1', title: 'Home', street: 's', area: 'a', city: 'Gwalior', pincode: '474001', isDefault: true),
          recipient: const BookingRecipient(recipientName: 'R', recipientPhone: '+91 98765 43210'),
          date: DateTime.now().add(const Duration(days: 2)),
          timeSlot: '10:00 AM - 12:00 PM',
          status: 'Confirmed',
          basePrice: 299,
          serviceFee: 49,
          tax: 17.4,
          totalPrice: 365.4,
          createdAt: DateTime.now(),
          paymentMethod: 'Cash',
          paymentStatus: 'Pending',
        );

    Future<void> pump(WidgetTester tester, RescheduleBookingModal modal) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: modal)));
      await tester.pump();
    }

    Finder submit() => find.byWidgetPredicate((w) => w is ElevatedButton);

    testWidgets('slots failing to load: message and Retry, not an endless spinner', (tester) async {
      var loads = 0;
      await pump(tester, RescheduleBookingModal(
        booking: booking(),
        onRescheduled: () {},
        loadSlots: (_) async {
          loads++;
          throw const SocketException('offline');
        },
      ));
      await tester.pump();
      expect(find.byKey(const Key('reschedule_slots_failed')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.byKey(const Key('reschedule_slots_retry')));
      await tester.pump();
      expect(loads, 2);
    });

    testWidgets('slots never answering: the spinner stops after the time limit', (tester) async {
      await pump(tester, RescheduleBookingModal(
        booking: booking(),
        onRescheduled: () {},
        loadSlots: (_) => Completer<Map<String, dynamic>?>().future,
      ));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(RescheduleBookingModal.timeout + const Duration(seconds: 1));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const Key('reschedule_slots_failed')), findsOneWidget);
    });

    for (final failing in ['availability check throws', 'reschedule throws', 'reschedule never answers']) {
      testWidgets('confirm: $failing -> spinner cleared and an error shown', (tester) async {
        await pump(tester, RescheduleBookingModal(
          booking: booking(),
          onRescheduled: () {},
          loadSlots: (_) async => {'availableSlots': ['10:00 AM - 12:00 PM']},
          checkAvailability: (d, s) async {
            if (failing == 'availability check throws') throw const SocketException('offline');
            return {'hasConflict': false};
          },
          reschedule: (d, s, r) {
            if (failing == 'reschedule throws') return Future.error(const SocketException('offline'));
            return Completer<bool>().future;
          },
        ));
        await tester.pump();
        await tester.ensureVisible(submit().last);
        await tester.tap(submit().last);
        await tester.pump();
        await tester.pump(RescheduleBookingModal.writeTimeout + const Duration(seconds: 1));
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.widget<ElevatedButton>(submit().last).onPressed, isNotNull);
      });
    }
  });

  group('support tickets (customer)', () {
    Future<void> pumpTickets(WidgetTester tester, Future<dynamic> Function() load) async {
      await tester.pumpWidget(MaterialApp(home: CustomerSupportScreen(loadTickets: load)));
      await tester.tap(find.byType(Tab).last);
      await tester.pumpAndSettle();
    }

    testWidgets('a failed load shows an error and Retry, never "no tickets"', (tester) async {
      var calls = 0;
      await pumpTickets(tester, () async {
        calls++;
        if (calls == 1) throw const SocketException('offline');
        return {'data': {'tickets': [<String, dynamic>{'subject': 'Refund for booking', 'status': 'OPEN'}]}};
      });
      expect(find.byKey(const Key('tickets_error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tickets_retry')));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Refund for booking'), findsOneWidget);
    });

    testWidgets('it loads once, not on every rebuild', (tester) async {
      var calls = 0;
      await pumpTickets(tester, () async {
        calls++;
        return {'data': {'tickets': []}};
      });
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 1);
      expect(find.byKey(const Key('tickets_error')), findsNothing);
    });
  });

  // ------------------------------------------------------------------------------------------------ worker
  Future<WorkerRepository> workerRepo(http.Client client) async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
    final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
    r.isLoggedInNotifier.value = true;
    return r;
  }

  // Storage set-up does real async work: outside the widget test's fake clock
  Future<WorkerRepository> repoIn(WidgetTester tester, http.Client client) async =>
      (await tester.runAsync(() => workerRepo(client)))!;

  final offline = MockClient((_) async => throw http.ClientException('no network'));
  http.Response ok(Object data, [int status = 200]) =>
      http.Response(jsonEncode({'success': true, 'data': data}), status, headers: {'content-type': 'application/json'});

  group('worker: nothing is closed or reported done before it is saved', () {
    testWidgets('support ticket offline: the sheet stays open with an error', (tester) async {
      final repo = await repoIn(tester, offline);
      await tester.pumpWidget(MaterialApp(home: WorkerSupportScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('worker_tickets_error')), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add_comment_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('worker_ticket_subject')), 'Payment missing');
      await tester.enterText(find.byKey(const Key('worker_ticket_description')), 'Job TSK-1 payment not received');
      await tester.ensureVisible(find.byKey(const Key('worker_ticket_submit')));
      await tester.tap(find.byKey(const Key('worker_ticket_submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('worker_ticket_error')), findsOneWidget);
      expect(find.text('Payment missing'), findsOneWidget);
    });

    testWidgets('support ticket with empty fields says what is missing', (tester) async {
      final repo = await repoIn(tester, offline);
      await tester.pumpWidget(MaterialApp(home: WorkerSupportScreen(repository: repo)));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_comment_rounded));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('worker_ticket_submit')));
      await tester.tap(find.byKey(const Key('worker_ticket_submit')));
      await tester.pump();
      expect(find.text(en('form.fill_subject_and_details')), findsOneWidget);
    });

    testWidgets('support ticket saved: the sheet closes', (tester) async {
      final repo = await repoIn(tester, MockClient((req) async => req.method == 'POST' ? ok({'id': 't1'}, 201) : ok([])));
      await tester.pumpWidget(MaterialApp(home: WorkerSupportScreen(repository: repo)));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_comment_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('worker_ticket_subject')), 'Payment missing');
      await tester.enterText(find.byKey(const Key('worker_ticket_description')), 'Details');
      await tester.ensureVisible(find.byKey(const Key('worker_ticket_submit')));
      await tester.tap(find.byKey(const Key('worker_ticket_submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('worker_ticket_submit')), findsNothing);
      expect(find.text(en('ticket.sent')), findsOneWidget);
    });

    testWidgets('certificate offline: the sheet stays open with an error', (tester) async {
      final repo = await repoIn(tester, offline);
      await tester.pumpWidget(MaterialApp(home: WorkerCertificatesScreen(repository: repo)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton).evaluate().isNotEmpty
          ? find.byType(FloatingActionButton)
          : find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Master Electrician');
      // All required fields, so the failure shown is the offline one
      await tester.enterText(find.byType(TextField).at(1), 'NSDC');
      await tester.tap(find.byKey(const Key('worker_certificate_issue_date')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('worker_certificate_submit')));
      await tester.tap(find.byKey(const Key('worker_certificate_submit')));
      await tester.pumpAndSettle();
      expect(find.text(en('certificate.not_saved')), findsOneWidget);
      expect(find.text('Master Electrician'), findsOneWidget);
    });

    for (final sheet in ['quote', 'material']) {
      testWidgets('$sheet sheet: one request while sending, error shown in the sheet, sheet stays open', (tester) async {
        var posts = 0;
        final gate = Completer<http.Response>();
        final repo = await repoIn(tester, MockClient((req) {
          if (req.method == 'POST') {
            posts++;
            return gate.future;
          }
          return Future.value(ok([]));
        }));
        await tester.pumpWidget(MaterialApp(
          home: sheet == 'quote'
              ? WorkerExtraWorkQuotesScreen(jobId: 'job-1', taskNumber: 'TSK-1', repository: repo)
              : WorkerMaterialRequestsScreen(jobId: 'job-1', taskNumber: 'TSK-1', repository: repo),
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        if (sheet == 'quote') {
          await tester.enterText(fields.at(0), 'Replace capacitor');
          await tester.enterText(fields.at(1), 'Old one is burnt');
          await tester.enterText(fields.at(2), '300');
          await tester.enterText(fields.at(3), '100');
        } else {
          await tester.enterText(fields.at(0), 'Capacitor');
          await tester.enterText(fields.at(2), '250');
        }
        final submitKey = Key(sheet == 'quote' ? 'worker_quote_submit' : 'worker_material_submit');
        await tester.ensureVisible(find.byKey(submitKey));
        await tester.tap(find.byKey(submitKey));
        await tester.pump();
        await tester.tap(find.byKey(submitKey), warnIfMissed: false);
        await tester.pump();
        expect(posts, 1);
        gate.complete(http.Response('{"success":false}', 503));
        await tester.pumpAndSettle();
        expect(find.byKey(Key(sheet == 'quote' ? 'worker_quote_error' : 'worker_material_error')), findsOneWidget);
        expect(find.byKey(submitKey), findsOneWidget);
      });
    }

    testWidgets('schedule save fails: an error, never a green "updated"', (tester) async {
      // The saved schedule loads, then saving it fails (offline loading now shows its own error screen)
      final repo = await repoIn(tester, MockClient((req) async => req.method == 'GET'
          ? ok({'weeklySchedules': [{'dayOfWeek': 1, 'isWorkingDay': true, 'startTime': '09:00', 'endTime': '18:00'}], 'blockedDates': [], 'customAvailabilities': []})
          : http.Response('{"success":false}', 503)));
      await tester.pumpWidget(MaterialApp(home: WorkerScheduleCalendarScreen(repository: repo)));
      await tester.pumpAndSettle();
      final save = find.byWidgetPredicate((w) => w is ElevatedButton);
      await tester.ensureVisible(save.last);
      await tester.tap(save.last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('schedule_not_saved')), findsOneWidget);
    });
  });

  group('worker: no made-up figures', () {
    testWidgets('scorecard offline: error and Retry, no 100% or 5.0', (tester) async {
      final repo = await repoIn(tester, offline);
      await tester.pumpWidget(MaterialApp(home: WorkerPerformanceScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('performance_load_failed')), findsOneWidget);
      expect(find.textContaining('100.0%'), findsNothing);
      expect(find.textContaining('5.0'), findsNothing);
    });

    testWidgets('scorecard with missing figures shows "-", not invented ones', (tester) async {
      final repo = await repoIn(tester, MockClient((_) async => ok({'metrics': {'totalCompletedJobs': 0, 'totalReviews': 0}})));
      await tester.pumpWidget(MaterialApp(home: WorkerPerformanceScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('performance_load_failed')), findsNothing);
      expect(find.textContaining('100.0%'), findsNothing);
      expect(find.textContaining('95.0%'), findsNothing);
      expect(find.text('5.0 ★'), findsNothing);
    });

    testWidgets('voice screen has no microphone button and says practice only', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WorkerLanguageVoiceScreen()));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.mic), findsNothing);
      expect(find.text(en('voice.typing_only')), findsOneWidget);
    });

    test('source: no fabricated review text, referral code or photo picker; pending-sync banner is mounted', () {
      String read(String p) => File(p).readAsStringSync();
      expect(read('lib/features/worker/presentation/worker_reviews_screen.dart'), isNot(contains('Excellent service quality and punctuality.')));
      expect(read('lib/features/worker/presentation/worker_referrals_screen.dart'), isNot(contains("'FIX\${")));
      final profile = read('lib/features/worker/presentation/worker_profile_view.dart');
      expect(profile, isNot(contains('_showPhotoPicker')));
      // The photo button now uploads for real (kind avatar) and saves it on the profile
      expect(profile, contains('uploadWorkerPhoto('));
      expect(profile, contains('repository.updateProfile(avatarUrl: url)'));
      final nav = read('lib/features/worker/presentation/worker_main_navigation.dart');
      expect(nav, contains('const WorkerPendingSyncBanner()'));
    });

    test('profile update reports whether the server has it', () async {
      final repo = await workerRepo(offline);
      expect(await repo.updateProfile(name: 'Asha'), isFalse);
      final good = await workerRepo(MockClient((_) async => ok({'fullName': 'Asha'})));
      expect(await good.updateProfile(name: 'Asha'), isTrue);
    });
  });
}
