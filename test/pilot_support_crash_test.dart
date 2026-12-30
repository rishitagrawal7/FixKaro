import 'dart:async';
import 'dart:convert';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/app_config_service.dart';
import 'package:fixkaro_app/core/services/firebase_crash_reporting.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/utils/redact_pii.dart';
import 'package:fixkaro_app/core/widgets/grievance_officer_section.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_support_screen.dart';
import 'package:fixkaro_app/features/profile/presentation/report_problem_sheet.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_support_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  tearDown(() => AppConfigService.instance.configNotifier.value = null);

  group('redaction', () {
    test('removes phones, emails, tokens and labelled addresses', () {
      final out = redactPii('OTP failed for +91 98765 43210 and 9876543210, mail ravi.k@example.com, '
          'Authorization: Bearer abc.def-123, jwt eyJhbGci.eyJzdWIi.c2lnbmF0dXJl, '
          '{"refreshToken":"r-1234","address":"12 MG Road, Gwalior","pincode":"474001"} '
          'GET https://x.test/f.jpg?sig=deadbeef&u=1');
      for (final secret in [
        '98765', '43210', 'ravi.k', 'abc.def', 'eyJ', 'r-1234', 'MG Road', '474001', 'deadbeef',
      ]) {
        expect(out, isNot(contains(secret)), reason: out);
      }
    });

    test('an unquoted or nested address does not leak past a comma', () {
      final out = redactPii('address: 12 MG Road, Lashkar, Gwalior, status: 500 '
          '{deliveryAddress: {flat: 4B, area: City Centre}, city: Morar, code: E1}');
      for (final secret in ['MG Road', 'Lashkar', 'Gwalior', '4B', 'City Centre', 'Morar']) {
        expect(out, isNot(contains(secret)), reason: out);
      }
      expect(out, contains('status: 500'));
      expect(out, contains('code: E1'));
    });

    test('removes ids, account numbers, OTPs, spaced phones, coordinates and names', () {
      const secrets = {
        'aadhaar 2345 6789 0123 failed': '6789',
        'PAN ABCDE1234F rejected': 'ABCDE1234F',
        'accountNumber: 12345678': '12345678',
        'OTP is 4821': '4821',
        'call 987 654 3210 now': '654',
        'at LatLng(26.21, 78.18)': '78.18',
        '{"name":"Ravi Kumar"}': 'Ravi',
      };
      secrets.forEach((input, secret) => expect(redactPii(input), isNot(contains(secret)), reason: input));
    });

    test('keeps ordinary error text', () {
      const text = 'RangeError (index): Invalid value: Not in inclusive range 0..2: 5';
      expect(redactPii(text), text);
    });

    test('what reaches crash reporting is redacted', () {
      final sent = <String>[];
      final reporter = FirebaseCrashReporting(
        send: (error, stack, {reason}) async => sent.add('$error $reason'),
        breadcrumb: (message) async => sent.add(message),
      );
      reporter.recordError(Exception('call 9876543210'), null, reason: 'a@b.com');
      reporter.log('user 9876543210');
      expect(sent.join(), isNot(contains('9876543210')));
      expect(sent.join(), isNot(contains('a@b.com')));
    });
  });

  group('grievance officer', () {
    Future<void> pump(WidgetTester tester, {required bool debug}) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: GrievanceOfficerSection(showUnconfigured: debug))));

    testWidgets('unset: placeholders in debug, nothing in release', (tester) async {
      await pump(tester, debug: true);
      expect(find.textContaining('[[FILL: name]]'), findsOneWidget);
      expect(find.textContaining('(not configured)'), findsNWidgets(4));
      await pump(tester, debug: false);
      expect(find.byType(Card), findsNothing);
      expect(find.textContaining('not configured'), findsNothing);
    });

    testWidgets('release shows only the published rows', (tester) async {
      AppConfigService.instance.configNotifier.value = {
        'support': {
          'grievanceOfficer': {'email': 'officer@example.com'}
        }
      };
      await pump(tester, debug: false);
      expect(find.text('officer@example.com'), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
    });
  });

  group('report a problem', () {
    Future<void> send(WidgetTester tester, Future<void> Function(String, String) submit) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReportProblemSheet(submit: submit))));
      await tester.enterText(find.byKey(const Key('problem_description')), 'Screen is blank');
      await tester.tap(find.byKey(const Key('problem_send')));
      await tester.pumpAndSettle();
    }

    testWidgets('a failed send keeps the text and never says sent', (tester) async {
      await send(tester, (_, _) async => throw ApiException(code: 'X', message: 'x', statusCode: 400));
      expect(find.text(tr('problem.not_sent')), findsOneWidget);
      expect(find.text('Screen is blank'), findsOneWidget);
      expect(find.text(tr('ticket.sent')), findsNothing);
    });

    testWidgets('a retry after a timeout reuses the same idempotency key', (tester) async {
      final keys = <Object?>[];
      var online = false;
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ReportProblemSheet())));
        await tester.enterText(find.byKey(const Key('problem_description')), 'Screen is blank');
        await tester.tap(find.byKey(const Key('problem_send')));
        await tester.pumpAndSettle();
        online = true;
        await tester.tap(find.byKey(const Key('problem_send')));
        await tester.pumpAndSettle();
      }, () => MockClient((request) async {
            keys.add((jsonDecode(request.body) as Map)['idempotencyKey']);
            if (!online) throw TimeoutException('slow');
            return http.Response('{"success":true,"data":{"ticket":{"id":"T1"}}}', 200);
          }));
      expect(keys.length, greaterThanOrEqualTo(2));
      expect(keys.toSet(), hasLength(1));
      expect(keys.first, isNotNull);
    });

    testWidgets('worker report is sent with a category the server accepts', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Object? category;
      final repository = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((request) async {
        if (request.method == 'POST') category = (jsonDecode(request.body) as Map)['category'];
        return http.Response('{"success":true,"data":${request.method == 'POST' ? '{}' : '[]'}}', 200);
      })));
      repository.isLoggedInNotifier.value = true;
      await tester.pumpWidget(MaterialApp(home: WorkerSupportScreen(repository: repository)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('report_problem')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('worker_ticket_subject')), 'App problem');
      await tester.enterText(find.byKey(const Key('worker_ticket_description')), 'Screen is blank');
      await tester.ensureVisible(find.byKey(const Key('worker_ticket_submit')));
      await tester.tap(find.byKey(const Key('worker_ticket_submit')));
      await tester.pumpAndSettle();
      expect(category, 'TECHNICAL');
    });

    testWidgets('customer support screen opens it', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: CustomerSupportScreen(loadTickets: () async => <String, dynamic>{})));
      await tester.tap(find.byKey(const Key('report_problem')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('problem_description')), findsOneWidget);
    });

    testWidgets('worker support opens a ticket in the app-problem category', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: WorkerSupportScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('report_problem')));
      await tester.pumpAndSettle();
      expect(find.text(tr('worker.support.app_issue_bug')), findsOneWidget);
    });
  });
}
