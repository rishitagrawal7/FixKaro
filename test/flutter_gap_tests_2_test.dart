import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_approval_engine_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_refunds_dialog.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_otp_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TEST_GAP_AUDIT.md top-30, Agent 1 items TG-26 to TG-30, against fakes with the backend's response shapes.

http.Response json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response fail(int status, String code) =>
    json(status, {'success': false, 'error': {'code': code, 'message': 'refused by test server'}});

Future<void> withHandler(Future<http.Response> Function(http.Request req) handler, Future<void> Function() body) =>
    http.runWithClient(body, () => MockClient(handler));

/// A money-hub repository whose calls are counted and answered by the test.
class _FakeMoneyHub extends AdminMoneyHubRepository {
  _FakeMoneyHub({this.failRecord = false});
  final bool failRecord;
  int recordCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchCashRefunds() async => const [];

  @override
  Future<void> recordCashRefund(Map<String, dynamic> data) async {
    recordCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (failRecord) throw Exception('Server refused: booking not found');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FixKaroLocalization.addStrings(workerStrings);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  group('TG-26: approval inbox with the real server shape', () {
    testWidgets('PENDING_APPROVAL is listed with Approve; APPROVED_PENDING is never shown as done', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final requests = <Map<String, dynamic>>[
        {'id': 'apr-1', 'status': 'PENDING_APPROVAL', 'actionType': 'REFUND', 'amountRupees': 1200, 'amountPaise': 120000, 'reason': 'Duplicate charge refund'},
      ];
      await withHandler((req) async {
        if (req.method == 'POST' && req.url.path.endsWith('/approvals/requests/apr-1/process')) {
          return json(200, {'success': true, 'data': {'id': 'apr-1', 'status': 'APPROVED_PENDING', 'executed': false, 'executionDetails': {'action': 'REFUND_NOT_PAID', 'next': 'Do not pay by hand. Check the payment in Money Hub and Razorpay first.'}}});
        }
        if (req.url.path.endsWith('/approvals/requests')) return json(200, {'success': true, 'data': requests});
        return json(200, {'success': true, 'data': <Object>[]});
      }, () async {
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminApprovalEngineView())));
        await tester.pumpAndSettle();
        final approve = find.widgetWithText(ElevatedButton, 'Approve');
        expect(approve, findsOneWidget, reason: 'the server status PENDING_APPROVAL needs a decision');
        await tester.tap(approve);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('approval_not_paid')), findsOneWidget);
        expect(find.textContaining('marked APPROVED'), findsNothing);
        expect(find.textContaining('Do not pay by hand'), findsOneWidget, reason: "the server's own advice is shown");
      });
    });
  });

  group('Approval amount guard: no Approve for a money request without a real amount', () {
    test('which requests are blocked', () {
      expect(approvalAmountProblem({'actionType': 'EXCEPTIONAL_REFUND'}), 'missing');
      expect(approvalAmountProblem({'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 0}), 'missing');
      expect(approvalAmountProblem({'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 'abc'}), 'missing');
      expect(approvalAmountProblem({'entityType': 'PAYOUT', 'amountRupees': -50}), 'missing');
      expect(approvalAmountProblem({'actionType': 'PRICE_ADJUSTMENT', 'amountRupees': 1200, 'amountPaise': 100000}), 'mismatch');
      // Rupees only: the server would act on 0 paise, so blocked
      expect(approvalAmountProblem({'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 1200}), 'missing');
      expect(approvalAmountProblem({'entityType': 'PAYOUT_ADJUSTMENT', 'amountRupees': 5000}), 'missing');
      expect(approvalAmountProblem({'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': '1200', 'amountPaise': 120000}), isNull);
      expect(approvalAmountProblem({'actionType': 'KYC_OVERRIDE', 'amountRupees': 0}), isNull, reason: 'not a money request');
      // A real over-limit refund as the list sends it TODAY (stored in paise, mapper sends amountRupees 0): blocked
      expect(approvalAmountProblem({'entityType': 'PAYMENT_REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 0}), 'missing');
      // ...and once the backend list adds the paise figure: allowed
      expect(approvalAmountProblem({'entityType': 'PAYMENT_REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 0, 'amountPaise': 250000}), isNull);
      expect(approvalAmountProblem({'entityType': 'SERVICE', 'actionType': 'SERVICE_PRICE_CHANGE', 'amountRupees': 0, 'diffPaise': -5000}), isNull);
      // A non-finite paise string never crashes the card: blocked
      expect(approvalAmountProblem({'entityType': 'REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 500, 'amountPaise': 'Infinity'}), 'mismatch');
      expect(approvalAmountProblem({'entityType': 'REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 500, 'amountPaise': 'NaN'}), 'mismatch');
      // The card shows the amount the guard checked, never Rs 0 for a paise-only row
      expect(approvalDisplayRupees({'amountRupees': 0, 'amountPaise': 250000}), 2500);
      expect(approvalDisplayRupees({'amountRupees': 500}), 500);
      expect(approvalAmountProblem({'entityType': 'REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 1e307, 'amountPaise': 5}), 'mismatch');
    });

    testWidgets('a blocked request shows the warning, Approve is disabled, and no approve is sent', (tester) async {
      tester.view.physicalSize = const Size(1400, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final posts = <String>[];
      final rows = <Map<String, dynamic>>[
        {'id': 'r-missing', 'status': 'PENDING_APPROVAL', 'entityType': 'REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'reason': 'no amount'},
        {'id': 'r-zero', 'status': 'PENDING_APPROVAL', 'entityType': 'REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 0, 'reason': 'zero'},
        {'id': 'r-mismatch', 'status': 'PENDING_APPROVAL', 'entityType': 'PAYOUT', 'actionType': 'PAYOUT_RELEASE', 'amountRupees': 1200, 'amountPaise': 100000, 'reason': 'mismatch'},
        {'id': 'r-ok', 'status': 'PENDING_APPROVAL', 'entityType': 'REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 500, 'amountPaise': 50000, 'reason': 'fine'},
        {'id': 'r-rupees-only', 'status': 'PENDING_APPROVAL', 'entityType': 'PAYOUT_ADJUSTMENT', 'actionType': 'PAYOUT_ADJUSTMENT', 'amountRupees': 5000, 'reason': 'no paise'},
        // The future backend row shape: paise only, rupees 0
        {'id': 'r-paise', 'status': 'PENDING_APPROVAL', 'entityType': 'PAYMENT_REFUND', 'actionType': 'EXCEPTIONAL_REFUND', 'amountRupees': 0, 'amountPaise': 250000, 'reason': 'paise'},
      ];
      await withHandler((req) async {
        if (req.method == 'POST') {
          posts.add(req.url.path);
          return json(200, {'success': true, 'data': {'status': 'APPROVED'}});
        }
        if (req.url.path.endsWith('/approvals/requests')) return json(200, {'success': true, 'data': rows});
        return json(200, {'success': true, 'data': <Object>[]});
      }, () async {
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminApprovalEngineView())));
        await tester.pumpAndSettle();
        for (final id in ['r-missing', 'r-zero', 'r-mismatch', 'r-rupees-only']) {
          expect(find.byKey(Key('approval_amount_blocked_$id')), findsOneWidget, reason: id);
        }
        expect(find.byKey(const Key('approval_amount_blocked_r-ok')), findsNothing);
        final approves = find.widgetWithText(ElevatedButton, 'Approve');
        expect(approves, findsNWidgets(6));
        final enabled = tester.widgetList<ElevatedButton>(approves).where((b) => b.onPressed != null).length;
        expect(enabled, 2, reason: 'only requests with a real amount can be approved');
        expect(find.text('Action: EXCEPTIONAL_REFUND • Amount: ₹2500'), findsOneWidget, reason: 'paise-only row shows its real amount');
        expect(find.textContaining('Amount: ₹0'), findsNWidgets(2), reason: 'only the blocked missing/zero rows show 0');
        for (final i in [0, 1, 2, 4]) {
          await tester.tap(approves.at(i), warnIfMissed: false);
          await tester.pumpAndSettle();
        }
        expect(posts, isEmpty, reason: 'no approve call from a blocked request');
        await tester.tap(approves.at(3));
        await tester.pumpAndSettle();
        expect(posts, ['/api/v1/admin/approvals/requests/r-ok/process']);
        await tester.tap(approves.at(5));
        await tester.pumpAndSettle();
        expect(posts.last, '/api/v1/admin/approvals/requests/r-paise/process');
        // Reject still works on a blocked row
        await tester.tap(find.widgetWithText(ElevatedButton, 'Reject').at(0));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'no amount');
        await tester.tap(find.text('Confirm Rejection'));
        await tester.pumpAndSettle();
        expect(posts.last, '/api/v1/admin/approvals/requests/r-missing/process');
      });
    });
  });

  group('TG-27: admin cash refund dialog', () {
    Future<void> openOwedForm(WidgetTester tester, _FakeMoneyHub repo) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminCashRefundsDialog(repository: repo))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record refund owed'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Booking number'), 'FK-1');
      await tester.enterText(find.widgetWithText(TextField, 'Amount (₹)'), '250');
      await tester.enterText(find.widgetWithText(TextField, 'Reason'), 'Overcharged in cash');
    }

    testWidgets('a double tap sends one request', (tester) async {
      final repo = _FakeMoneyHub();
      await openOwedForm(tester, repo);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(repo.recordCalls, 1);
    });

    testWidgets('a server error is shown and the form stays open', (tester) async {
      final repo = _FakeMoneyHub(failRecord: true);
      await openOwedForm(tester, repo);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('booking not found'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Save'), findsOneWidget);
    });
  });

  test('TG-28: a failed web complaint is never "registered"', () {
    final s = File('lib/features/customer_web/presentation/views/customer_web_booking_details_modal.dart').readAsStringSync();
    final start = s.indexOf('createCustomerDispute(');
    final handler = s.substring(start, s.indexOf('your_complaint_has_been_registered', start));
    expect(handler, contains("Key('web_complaint_failed')"));
    expect(handler, contains('return;'), reason: 'the success message is not reached after a failure');
    expect(handler, isNot(contains('addNotification(')), reason: 'no local "complaint filed" notice for an unsent complaint');
  });

  group('TG-29: worker OTP screen errors', () {
    Future<WorkerRepository> repo(http.Response Function(http.Request) answer) async {
      final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((req) async => answer(req))));
      return r;
    }

    for (final (label, answer, expected) in <(String, http.Response Function(http.Request), String)>[
      ('wrong code', (_) => fail(400, 'OTP_EXPIRED_OR_INVALID'), 'worker.otp.invalid_otp_please_try'),
      ('rate limited 429', (_) => fail(429, 'TOO_MANY_REQUESTS'), 'worker.otp.too_many_tries'),
      ('offline', (_) => throw const SocketException('offline'), 'worker.otp.no_internet'),
    ]) {
      testWidgets('$label: the right message and no session stored', (tester) async {
        final r = (await tester.runAsync(() => repo(answer)))!;
        await tester.pumpWidget(MaterialApp(home: WorkerOtpScreen(phone: '9876543210', repository: r)));
        await tester.enterText(find.byType(TextFormField).first, '123456');
        await tester.tap(find.byType(ElevatedButton).last);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        expect(find.text(tr(expected)), findsOneWidget, reason: 'the exact message for $label');
        expect(r.isLoggedInNotifier.value, isFalse);
        expect(FixKaroStorageService.instance.getAccessToken(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }

    test('message choice', () {
      expect(otpFailureMessage('TOO_MANY_REQUESTS', 429), tr('worker.otp.too_many_tries'));
      expect(otpFailureMessage('MAX_ATTEMPTS_EXCEEDED', 400), tr('worker.otp.too_many_tries'));
      expect(otpFailureMessage('NETWORK_ERROR', 0), tr('worker.otp.no_internet'));
      expect(otpFailureMessage('OTP_EXPIRED_OR_INVALID', 400), tr('worker.otp.invalid_otp_please_try'));
    });

    testWidgets('a failed resend is said, never "OTP sent again"', (tester) async {
      final r = (await tester.runAsync(() => repo((_) => fail(500, 'OTP_SEND_FAILED'))))!;
      await tester.pumpWidget(MaterialApp(home: WorkerOtpScreen(phone: '9876543210', repository: r)));
      await tester.pump(const Duration(seconds: 31)); // resend timer over
      final resend = find.byType(TextButton).last;
      await tester.tap(resend);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(find.byKey(const Key('otp_resend_failed')), findsOneWidget);
      expect(find.byKey(const Key('otp_resent')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('TG-30: account deletion', () {
    test('customer: refused (open bookings) or offline keeps them signed in with the reason; success signs out', () async {
      final calls = <String>[];
      final profile = ProfileRepository.instance;
      profile.login();
      await withHandler((req) async {
        calls.add(req.method);
        return fail(409, 'ACTIVE_BOOKINGS_EXIST');
      }, () async {
        final res = await profile.deleteAccount();
        expect(res['success'], isFalse);
        expect(res['message'], contains('open bookings'));
        expect(profile.isLoggedInNotifier.value, isTrue);
      });
      expect(calls, ['DELETE']);
      // The server sends 400 with these codes (account-erasure.service.ts): each reason is shown, never "try again"
      for (final (code, key) in [('CASH_DUE', 'err_cash_due'), ('REFUND_PENDING', 'err_refund_pending'), ('OPEN_COMPLAINT', 'err_open_complaint')]) {
        await withHandler((req) async => fail(400, code), () async {
          final res = await profile.deleteAccount();
          expect(res['message'], tr(key), reason: code);
          expect(profile.isLoggedInNotifier.value, isTrue);
        });
      }
      await withHandler((req) async => throw const SocketException('offline'), () async {
        final res = await profile.deleteAccount();
        expect(res['success'], isFalse);
        expect(profile.isLoggedInNotifier.value, isTrue);
      });
      await withHandler((req) async => json(200, {'success': true, 'data': {'deleted': true}}), () async {
        final res = await profile.deleteAccount();
        expect(res['success'], isTrue);
        expect(profile.isLoggedInNotifier.value, isFalse);
      });
    });

    test('worker: a refusal keeps them signed in with the reason; success signs out', () async {
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
      final refused = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((_) async => fail(409, 'CASH_HELD'))));
      refused.isLoggedInNotifier.value = true;
      final problem = await refused.requestAccountDeletion(reason: 'leaving');
      expect(problem, isNotNull);
      expect(refused.isLoggedInNotifier.value, isTrue);

      final ok = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((_) async => json(200, {'success': true, 'data': {}}))));
      ok.isLoggedInNotifier.value = true;
      expect(await ok.requestAccountDeletion(reason: 'leaving'), isNull);
      expect(ok.isLoggedInNotifier.value, isFalse);
    });
  });
}
