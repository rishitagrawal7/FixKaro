import 'dart:convert';

import 'dart:io';

import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_login_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_otp_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_startup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// flutter-contracts-2a (worker/booking): fakes carry the response shapes the real backend sends.

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

http.Response _ok(Object data) => _json(200, {'success': true, 'data': data});

http.Response _fail(int status, String code) =>
    _json(status, {'success': false, 'error': {'code': code, 'message': 'refused by test server'}});

Future<T> _withServer<T>(http.Response Function(http.Request) answer, Future<T> Function() body) =>
    http.runWithClient(body, () => MockClient((request) async => answer(request)));

class _Bookings extends AdminBookingsCenterRepository {
  @override
  Future<List<Map<String, dynamic>>> fetchBookings({
    String? status, String? area, String? search, String? workerId, String? couponCode, String? paymentMode,
    String? source, String? slaState, bool hideTest = true, int page = 1, int limit = 20,
  }) async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchPresets() async => [];
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('D-01: feature flags arrive as a bare list once ApiClient unwraps data', () {
    test('the admin flags list is not empty', () async {
      final flags = await _withServer(
        (_) => _ok([
          {'key': 'booking_enabled', 'label': 'Bookings', 'category': 'EMERGENCY', 'enabled': true, 'existsInDb': true},
          {'key': 'qr_web_login', 'label': 'QR login', 'category': 'FEATURE', 'enabled': false, 'existsInDb': false},
        ]),
        () => AdminRepository.instance.fetchAdminFeatureFlags(),
      );
      expect(flags.map((f) => f['key']), ['booking_enabled', 'qr_web_login']);
    });
  });

  group('A-04: every document type on the KYC form is one the server accepts', () {
    // VALID_DOC_TYPES in the backend
    const serverTypes = {'AADHAAR', 'PAN', 'DRIVING_LICENSE', 'PASSPORT', 'VOTER_ID', 'ADDRESS_PROOF'};

    testWidgets('PAN is sent as PAN, never PAN_CARD', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: WorkerKycScreen(initialKycStatus: {'overallStatus': 'PENDING', 'documents': []})));
      await tester.pumpAndSettle();
      final values = tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>)).items!.map((i) => i.value!).toSet();
      expect(values, contains('PAN'));
      expect(values.difference(serverTypes), isEmpty);
    });
  });

  group('A-06: the worker app loads the remote feature flags', () {
    test('at startup, and the screens then see them', () async {
      await _withServer(
        (request) {
          expect(request.url.path, endsWith('/api/v1/config/flags'));
          return _ok([{'key': 'truecaller_login', 'enabled': true}]);
        },
        () async {
          WorkerStartup.loadRemoteFlags();
          await Future<void>.delayed(const Duration(milliseconds: 50));
        },
      );
      expect(FeatureFlagService.instance.isEnabled('truecaller_login', defaultValue: false), isTrue);
    });

    test('worker_main calls it before the first screen', () {
      final main = File('lib/worker_main.dart').readAsStringSync();
      final call = main.indexOf('WorkerStartup.loadRemoteFlags()');
      expect(call, greaterThan(0));
      expect(call, lessThan(main.indexOf('runApp(const WorkerApp())')));
    });
  });

  group('D-08a / M-19b: filters send values the server has', () {
    testWidgets('booking status filter offers only BookingStatus values', (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminBookingsCenterView(repository: _Bookings()))));
      await tester.pumpAndSettle();
      const serverStatuses = {
        'CREATED', 'PENDING_PAYMENT', 'PAYMENT_FAILED', 'CONFIRMED', 'ASSIGNING_WORKER', 'ASSIGNED',
        'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'COMPLETED', 'CANCELLED', 'DISPUTED',
      };
      final offered = tester
          .widgetList<DropdownButton<String>>(find.byType(DropdownButton<String>))
          .expand((d) => d.items!.map((i) => i.value!))
          .where((v) => v == v.toUpperCase() && v != 'ALL' && serverStatuses.union({'IN_PROGRESS'}).contains(v))
          .toSet();
      expect(offered, containsAll({'CONFIRMED', 'ASSIGNING_WORKER', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'}));
      expect(offered, isNot(contains('IN_PROGRESS')));
    });

    testWidgets('the payments "Pending" filter asks for CREATED', (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final paymentQueries = <String?>[];
      await _withServer(
        (request) {
          if (request.url.path.endsWith('/money-hub/payments')) paymentQueries.add(request.url.queryParameters['status']);
          return _ok(request.url.path.endsWith('/overview') ? <String, Object>{} : <Object>[]);
        },
        () async {
          final repo = AdminMoneyHubRepository();
          await tester.pumpWidget(MaterialApp(home: AdminMoneyHubView(repository: repo, initialTab: 1)));
          await tester.pumpAndSettle();
          await tester.tap(find.text('All Statuses').first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Pending').last);
          await tester.pumpAndSettle();
        },
      );
      expect(paymentQueries.last, 'CREATED');
    });
  });

  group('A-10: the daily OTP limit has its own words', () {
    test('message choice', () {
      expect(otpFailureMessage('DAILY_OTP_LIMIT', 429), tr('worker.otp.daily_limit'));
      expect(otpFailureMessage('TOO_MANY_REQUESTS', 429), tr('worker.otp.too_many_tries'));
      expect(otpFailureMessage('OTP_SEND_FAILED', 500, fallback: 'worker.login.could_not_send_otp'),
          tr('worker.login.could_not_send_otp'));
    });

    testWidgets('asking for the first OTP says the limit is reached, not "check your number"', (tester) async {
      final repo = WorkerRepository.forTesting(
        WorkerApiClient(httpClient: MockClient((_) async => _fail(429, 'DAILY_OTP_LIMIT'))),
      );
      await tester.pumpWidget(MaterialApp(home: WorkerLoginScreen(repository: repo)));
      await tester.enterText(find.byType(TextFormField).first, '9876543210');
      await tester.tap(find.text(tr('worker.login.get_otp')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(find.text(tr('worker.otp.daily_limit')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
