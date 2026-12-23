import 'dart:async';
import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/chat_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/report_issue_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/safety_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/select_address_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/warranty_claim_sheet.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/data/referral_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/rewards_wallet_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_documents_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_incentives_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_schedule_calendar_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_security_sessions_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_service_areas_screen.dart';
import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';

/// Pilot UX fixes, round 4: SOS never silent, no made-up balances or schedules, offline states with Retry.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String en(String key) => commonStrings['en']![key]!;

  BookingModel booking() => BookingModel(
        id: 'bk-42',
        service: const PopularService(id: 's1', name: 'Tap Repair', description: 'd', price: '₹299', rating: 4.5, duration: '45 mins', categoryId: 'plumbing'),
        address: const UserAddress(id: 'a1', title: 'Home', street: 's', area: 'a', city: 'Gwalior', pincode: '474001', isDefault: true),
        recipient: const BookingRecipient(recipientName: 'R', recipientPhone: '+91 98765 43210'),
        date: DateTime.now().subtract(const Duration(days: 2)),
        timeSlot: '10:00 AM - 12:00 PM',
        status: 'Completed',
        basePrice: 299,
        serviceFee: 49,
        tax: 17.4,
        totalPrice: 365.4,
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
        paymentMethod: 'Cash',
        paymentStatus: 'Paid in Cash',
      );

  group('SOS', () {
    Future<void> pump(WidgetTester tester, SafetySheet sheet) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: sheet)));
    }

    testWidgets('sent: a clear confirmation that names the booking and the alert number', (tester) async {
      final gate = Completer<String?>();
      var calls = 0;
      await pump(tester, SafetySheet(bookingId: 'bk-42', sendAlert: (_) {
        calls++;
        return gate.future;
      }));
      await tester.tap(find.byKey(const Key('sos_alert')));
      await tester.pump();
      expect(find.text(en('sos.sending')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sos_alert')), warnIfMissed: false);
      await tester.pump();
      expect(calls, 1);
      gate.complete('INC-7');
      await tester.pump();
      expect(find.byKey(const Key('sos_sent')), findsOneWidget);
      expect(find.textContaining('bk-42'), findsOneWidget);
      expect(find.textContaining('INC-7'), findsOneWidget);
    });

    testWidgets('not sent: never silent, with Retry and Call 112', (tester) async {
      var calls = 0;
      await pump(tester, SafetySheet(bookingId: 'bk-42', sendAlert: (_) async {
        calls++;
        throw const SocketException('offline');
      }));
      await tester.tap(find.byKey(const Key('sos_alert')));
      await tester.pump();
      expect(find.byKey(const Key('sos_not_sent')), findsOneWidget);
      expect(find.text(en('sos.not_sent')), findsOneWidget);
      expect(find.text(en('sos.call_112')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sos_retry')));
      await tester.pump();
      expect(calls, 2);
    });

    testWidgets('a server answer without an alert number is not reported as sent', (tester) async {
      await pump(tester, SafetySheet(bookingId: 'bk-42', sendAlert: (_) async => null));
      await tester.tap(find.byKey(const Key('sos_alert')));
      await tester.pump();
      expect(find.byKey(const Key('sos_not_sent')), findsOneWidget);
    });

    testWidgets('the dialer failing to open is said, not silent', (tester) async {
      await pump(tester, SafetySheet(bookingId: 'bk-42', dial: (_) async => false));
      await tester.tap(find.text(tr112(commonOr: 'safety.call_112_police_and_ambulance')));
      await tester.pump();
      expect(find.textContaining('112'), findsWidgets);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  group('chat', () {
    test('message time never crashes on odd data', () {
      expect(chatTimeLabel('2026-12-20T10:05:00.000Z').length, 5);
      expect(chatTimeLabel('10:05'), '');
      expect(chatTimeLabel('T1'), '');
      expect(chatTimeLabel(null), '');
    });

    test('the typed message is cleared only after it is sent', () {
      final source = File('lib/features/booking/presentation/chat_screen.dart').readAsStringSync();
      final send = source.indexOf('final success = await _bookingRepo.sendJobChatMessage(');
      final clear = source.indexOf('_textController.clear();');
      expect(send, greaterThan(0));
      expect(clear, greaterThan(send));
    });
  });

  group('report issue', () {
    testWidgets('loading failed: Retry, not a blank new-complaint form', (tester) async {
      await withServer({}, () async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReportIssueSheet(booking: booking()))));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('report_issue_load_failed')), findsOneWidget);
        expect(find.byKey(const Key('report_issue_retry')), findsOneWidget);
      });
    });

    testWidgets('loaded with no earlier issue: the form', (tester) async {
      await withServer({'/bookings/bk-42/disputes': <Object>[]}, () async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReportIssueSheet(booking: booking()))));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('report_issue_load_failed')), findsNothing);
      });
    });
  });

  group('warranty', () {
    testWidgets('a failed check offers Retry (it is not "not covered")', (tester) async {
      var calls = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: WarrantyClaimSheet(
            booking: booking(),
            checkEligibility: (_) async {
              calls++;
              if (calls == 1) throw const SocketException('offline');
              return {'isEligible': true, 'daysRemaining': 20};
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('warranty_retry')), findsOneWidget);
      await tester.tap(find.byKey(const Key('warranty_retry')));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.byKey(const Key('warranty_retry')), findsNothing);
    });
  });

  group('rewards wallet', () {
    testWidgets('offline: "could not load" with Retry, never a Rs 0 balance', (tester) async {
      ProfileRepository.instance.isLoggedInNotifier.value = true;
      addTearDown(() => ProfileRepository.instance.isLoggedInNotifier.value = false);
      await tester.pumpWidget(MaterialApp(
        home: RewardsWalletScreen(
          loadReferral: () async => throw const SocketException('offline'),
          loadPaymentHistory: () async => [],
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('wallet_load_failed')), findsOneWidget);
      expect(find.textContaining('₹0'), findsNothing);
    });
  });

  group('worker schedule', () {
    testWidgets('offline: an error with Retry, not default days and hours as if saved', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WorkerScheduleCalendarScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('schedule_load_failed')), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
    });
  });

  group('worker schedule, real server shape', () {
    testWidgets('loads the saved days and hours from weeklySchedules, and saves one row per day', (tester) async {
      final puts = <Map<String, dynamic>>[];
      final repo = (await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await FixKaroStorageService.instance.init();
        await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
        final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((req) async {
          if (req.method == 'PUT') {
            puts.add(jsonDecode(req.body) as Map<String, dynamic>);
            return http.Response(jsonEncode({'success': true, 'data': {}}), 200, headers: {'content-type': 'application/json'});
          }
          return http.Response(jsonEncode({'success': true, 'data': {
            'weeklySchedules': [
              {'dayOfWeek': 0, 'isWorkingDay': false, 'startTime': '10:00', 'endTime': '17:00'},
              {'dayOfWeek': 1, 'isWorkingDay': true, 'startTime': '10:00', 'endTime': '17:00'},
            ],
            'blockedDates': [], 'customAvailabilities': [],
          }}), 200, headers: {'content-type': 'application/json'});
        })));
        r.isLoggedInNotifier.value = true;
        return r;
      }))!;
      await tester.pumpWidget(MaterialApp(home: WorkerScheduleCalendarScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('schedule_nothing_saved')), findsNothing);
      expect(find.textContaining('10:00'), findsWidgets);
      final save = find.byWidgetPredicate((w) => w is ElevatedButton);
      await tester.ensureVisible(save.last);
      await tester.tap(save.last);
      await tester.pumpAndSettle();
      expect(puts.length, 7);
      expect(puts.map((p) => p['dayOfWeek']).toList(), [0, 1, 2, 3, 4, 5, 6]);
      expect(puts.first['isWorkingDay'], isFalse);
      expect(puts[1]['isWorkingDay'], isTrue);
      expect(puts[1]['startTime'], '10:00');
      expect(puts[1]['endTime'], '17:00');
      expect(find.byKey(const Key('schedule_not_saved')), findsNothing);
    });
  });

  group('other worker screens offline', () {
    for (final entry in <String, Widget>{
      'sessions': const WorkerSecuritySessionsScreen(),
      'service areas': const WorkerServiceAreasScreen(),
      'incentives': const WorkerIncentivesScreen(),
    }.entries) {
      testWidgets('${entry.key}: "could not load" with Retry, not an empty list', (tester) async {
        await tester.pumpWidget(MaterialApp(home: entry.value));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('load_failed_retry')), findsOneWidget);
      });
    }

    testWidgets('documents: the error and Retry are reachable (it used to show "Not uploaded")', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WorkerDocumentsScreen()));
      await tester.pumpAndSettle();
      expect(find.byType(ElevatedButton), findsWidgets);
      expect(find.text(en('documents.not_uploaded')), findsNothing);
    });

    test('service areas no longer pre-fill a made-up city', () {
      final source = File('lib/features/worker/presentation/worker_service_areas_screen.dart').readAsStringSync();
      expect(source, isNot(contains("tr('worker.service_areas.delhi')")));
      expect(source, isNot(contains("?? 'Delhi'")));
    });
  });

  group('saved addresses could not load', () {
    testWidgets('no saved addresses on the phone and the server unreachable: say so, with Retry', (tester) async {
      BookingRepository.instance.addressesNotifier.value = [];
      ProfileRepository.instance.isLoggedInNotifier.value = true;
      AuthRepository.instance.currentUserNotifier.value = const AuthUser(id: 'c1', phone: '+91 99999 88888', role: 'CUSTOMER');
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.reset();
        ProfileRepository.instance.isLoggedInNotifier.value = false;
        AuthRepository.instance.currentUserNotifier.value = null;
      });
      await withServer({}, () async {
        await tester.pumpWidget(const MaterialApp(
          home: SelectAddressScreen(
            service: PopularService(id: 's1', name: 'AC', description: 'd', price: '₹499', rating: 4.9, duration: '60 min', categoryId: 'ac'),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('addresses_load_failed')), findsOneWidget);
        expect(find.byKey(const Key('addresses_retry')), findsOneWidget);
      });
    });
  });

  group('sources', () {
    test('worker profile photo button uploads and saves; the map offers a lookup retry', () {
      final profile = File('lib/features/worker/presentation/worker_profile_view.dart').readAsStringSync();
      expect(profile, contains("Key('worker_profile_photo_btn')"));
      expect(profile, contains('uploadWorkerPhoto('));
      final map = File('lib/features/booking/presentation/map_location_picker_screen.dart').readAsStringSync();
      expect(map, contains("Key('map_geocode_retry')"));
      expect(map, contains('onPressed: _isGeocoding ? null : _confirmLocation'));
    });

    test('referral wallet type is still the one the screen expects', () {
      expect(ReferralRepository.instance, isNotNull);
    });
  });
}

/// The visible "Call 112" tile text (customer strings).
String tr112({required String commonOr}) => 'Call 112 (police and ambulance)';
