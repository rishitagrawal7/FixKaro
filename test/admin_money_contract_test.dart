import 'dart:convert';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_action_dialog.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b17_ops_views.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_collection_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_refunds_dialog.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_payments_payouts_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_worker_incentives_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Admin money and destructive actions against the answers the backend routes really give.
class FakeApi {
  FakeApi([this.answers = const {}]);

  /// "METHOD path-suffix" to (status, body). Anything else answers an empty success.
  final Map<String, (int, Object)> answers;
  final writes = <(String, String, Object?)>[];

  Future<T> run<T>(Future<T> Function() body) => http.runWithClient(
        body,
        () => MockClient((request) async {
          final path = request.url.path;
          if (request.method != 'GET') {
            writes.add((request.method, path, request.body.isEmpty ? null : jsonDecode(request.body)));
          }
          var (status, answer) = (200, <String, Object>{'success': true, 'data': <Object>[]} as Object);
          for (final e in answers.entries) {
            final [method, suffix] = e.key.split(' ');
            if (request.method == method && path.endsWith(suffix)) (status, answer) = e.value;
          }
          return http.Response(jsonEncode(answer), status, headers: {'content-type': 'application/json; charset=utf-8'});
        }),
      );
}

/// The shape almost every route refuses with.
(int, Object) refuse(int status, String code, String message) =>
    (status, {'success': false, 'error': {'code': code, 'message': message}});

(int, Object) ok(Object data) => (200, {'success': true, 'data': data});

Matcher refused(String message) => throwsA(isA<ApiException>().having((e) => e.message, 'message', message));

Future<void> screen(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

Finder inDialog(String text) => find.descendant(of: find.byType(AlertDialog), matching: find.text(text));
final reasonField = find.byKey(const Key('admin_reason'));
final confirmReason = find.byKey(const Key('admin_reason_confirm'));

void main() {
  final repo = AdminRepository.instance;

  group('the server\'s refusal reaches the caller', () {
    // action: (route, request body the route validates, call)
    final actions = <String, (String, Map<String, Object>, Future<void> Function())>{
      'payout reject': ('PATCH /admin/payouts/p1/status', {'status': 'FAILED', 'reason': 'Wrong account'},
          () => repo.updatePayoutStatus('p1', status: 'FAILED', reason: 'Wrong account')),
      'payment refund': ('POST /admin/payments/y1/refund', {'amountPaise': 100, 'reason': 'Damaged'},
          () => repo.initiateRefund('y1', amountPaise: 100, reason: 'Damaged')),
      'unassign': ('POST /admin/bookings/b1/unassign', {'reason': 'Re-dispatch'},
          () => repo.unassignWorkerFromBooking('b1', reason: 'Re-dispatch')),
      'cancel booking': ('POST /admin/bookings/b1/cancel', {'reason': 'Asked', 'refund': true},
          () => repo.cancelBookingAsAdmin('b1', reason: 'Asked', refund: true)),
      'worker suspend': ('PATCH /admin/workers/w1/account-status', {'action': 'SUSPEND', 'reason': 'Fraud'},
          () => repo.updateWorkerAccountStatus('w1', action: 'SUSPEND', reason: 'Fraud')),
      'customer block': ('PATCH /admin/customers/c1/status', {'status': 'BLOCKED', 'reason': 'Abuse'},
          () => repo.updateCustomerStatus('c1', 'BLOCKED', reason: 'Abuse')),
      'bonus reward approve': ('POST /admin/incentives/approve-reward', {'progressId': 'g1'},
          () => repo.approveWorkerIncentiveReward('g1')),
      'dispute status': ('PATCH /admin/disputes/d1/status', {'status': 'RESOLVED'},
          () => repo.updateDisputeStatus('d1', status: 'RESOLVED')),
      'warranty decision': ('PATCH /admin/warranty-claims/k1/status', {'status': 'REJECTED'},
          () => repo.updateWarrantyClaimStatus('k1', status: 'REJECTED')),
    };
    for (final MapEntry(key: name, value: (route, body, call)) in actions.entries) {
      test('$name: sends what the route reads and throws its reason', () async {
        final fake = FakeApi({route: refuse(409, 'CONFLICT', 'Server says no')});
        await fake.run(() => expectLater(call(), refused('Server says no')));
        final (method, path, sent) = fake.writes.single;
        expect('$method $path', endsWith(route.split(' ').last));
        expect(method, route.split(' ').first);
        expect(sent, body);
      });

      test('$name: a 200 that says success false is still a failure', () async {
        final fake = FakeApi({route: (200, {'success': false, 'error': {'code': 'X', 'message': 'Not done'}})});
        await fake.run(() => expectLater(call(), refused('Not done')));
      });
    }

    test('wallet adjust, damage claim and withdrawal answer in other shapes; the text survives', () async {
      final fake = FakeApi({
        'POST /admin/wallet/adjust': (403, {'success': false, 'error': 'APPROVAL_REQUIRED', 'message': 'Needs SUPER_ADMIN'}),
        'POST /damage-claims/x/approve': (400, {'success': false, 'error': 'reason required'}),
        'POST /withdrawals/x/review': (409, {'success': false, 'message': 'Withdrawal already PAID'}),
      });
      await fake.run(() async {
        await expectLater(
            repo.adminWalletAdjust(customerId: 'c', amountPaise: 1, type: 'CREDIT', reason: 'r'), refused('Needs SUPER_ADMIN'));
        await expectLater(repo.approveDamageClaim('x', 0, 'r'), refused('reason required'));
        await expectLater(repo.reviewB17Withdrawal('x', 'APPROVE', 'r'), refused('Withdrawal already PAID'));
      });
    });
  });

  group('legacy payouts screen', () {
    const payout = {'id': 'po1', 'status': 'PROCESSING', 'amountPaise': 50000};

    Future<void> openReject(WidgetTester tester) async {
      await screen(tester, const AdminPaymentsPayoutsView(initialPayments: [], initialPayouts: [payout]));
      await press(tester, find.text('Worker Payout Approvals'));
      await press(tester, find.text('Reject'));
    }

    testWidgets('payout reject needs a reason and sends it', (tester) async {
      final fake = FakeApi();
      await fake.run(() async {
        await openReject(tester);
        await press(tester, confirmReason);
        expect(find.text('Reason is required'), findsOneWidget);
        expect(fake.writes, isEmpty);
        await tester.enterText(reasonField, 'Wrong account');
        await press(tester, confirmReason);
      });
      expect(fake.writes.single.$3, {'status': 'FAILED', 'reason': 'Wrong account'});
      expect(find.text('Payout marked as FAILED.'), findsOneWidget);
    });

    testWidgets('a refused payout shows the server reason and no success', (tester) async {
      final fake = FakeApi({'PATCH /payouts/po1/status': refuse(409, 'IN_PAYOUT_BATCH', 'This payout is in batch B-1.')});
      await fake.run(() async {
        await openReject(tester);
        await tester.enterText(reasonField, 'Wrong account');
        await press(tester, confirmReason);
      });
      expect(find.textContaining('This payout is in batch B-1.'), findsOneWidget);
      expect(find.textContaining('marked as'), findsNothing);
    });
  });

  group('money hub', () {
    final rows = <String, (int, Object)>{
      'GET /money-hub/overview': ok(<String, Object>{}),
      'GET /money-hub/refunds': ok([
        {'id': 'r1', 'bookingId': 'BK-1', 'amountPaise': 100, 'reason': 'x', 'status': 'PENDING_APPROVAL'},
        {'id': 'r2', 'bookingId': 'BK-2', 'amountPaise': 100, 'reason': 'x', 'status': 'FAILED'},
      ]),
      'GET /money-hub/payout-batches': ok([
        {'id': 'd1', 'batchNumber': 'D', 'totalAmountPaise': 100, 'status': 'PENDING_APPROVAL'},
        {
          'id': 'a1', 'batchNumber': 'A', 'totalAmountPaise': 100, 'status': 'APPROVED',
          'items': [{'id': 'i1', 'workerName': 'Ravi', 'amountPaise': 100, 'status': 'PENDING'}],
        },
      ]),
    };

    Future<FakeApi> open(WidgetTester tester, int tab, Map<String, (int, Object)> answers, Future<void> Function(FakeApi) body) async {
      final fake = FakeApi({...rows, ...answers});
      await fake.run(() async {
        await screen(tester, AdminMoneyHubView(initialTab: tab, repository: AdminMoneyHubRepository()));
        await body(fake);
      });
      return fake;
    }

    Map<String, (int, Object)> payment() => {
          'GET /money-hub/payments': ok([
            {'id': 'y1', 'bookingId': 'BK-1', 'amountPaise': 100, 'status': 'PENDING'}
          ]),
        };

    Future<void> choose(WidgetTester tester, String item) async {
      await press(tester, find.byType(PopupMenuButton<String>));
      await press(tester, find.text(item));
    }

    testWidgets('verify with gateway shows the refusal and no success', (tester) async {
      await open(tester, 1, {...payment(), 'POST /payments/y1/verify-gateway': refuse(409, 'GATEWAY_NOT_PAID', 'Gateway says not paid.')},
          (_) => choose(tester, 'Verify with Gateway'));
      expect(find.text('Not verified: Gateway says not paid.'), findsOneWidget);
      expect(find.textContaining('Payment verified'), findsNothing);
    });

    for (final (item, path, failure) in [
      ('Mark Paid (Manual Override)', 'mark-paid', 'Not marked paid'),
      ('Mark Failed', 'mark-failed', 'Not marked failed'),
    ]) {
      testWidgets('$path needs 5 characters and shows the refusal', (tester) async {
        final fake = await open(tester, 1, {
          ...payment(),
          'POST /payments/y1/$path': refuse(400, 'USE_VERIFY_GATEWAY', 'Verify with the gateway instead.'),
        }, (fake) async {
          await choose(tester, item);
          await tester.enterText(reasonField, 'ok');
          await press(tester, confirmReason);
          expect(fake.writes, isEmpty);
          await tester.enterText(reasonField, 'Seen in the bank');
          await press(tester, confirmReason);
        });
        expect((fake.writes.single.$3 as Map)['reason'], 'Seen in the bank');
        expect(find.text('$failure: Verify with the gateway instead.'), findsOneWidget);
      });
    }

    for (final (tooltip, decision) in [('Maker-Checker: Approve', 'APPROVE'), ('Maker-Checker: Reject', 'REJECT')]) {
      testWidgets('refund $decision asks for a 5 character reason and shows the refusal', (tester) async {
        final fake = await open(tester, 2, {
          'POST /refunds/r1/approve': refuse(403, 'MAKER_CHECKER_VIOLATION', 'You cannot decide your own request.'),
        }, (fake) async {
          await press(tester, find.byTooltip(tooltip));
          await tester.enterText(reasonField, 'ok');
          await press(tester, confirmReason);
          expect(fake.writes, isEmpty);
          await tester.enterText(reasonField, 'Checked the job');
          await press(tester, confirmReason);
        });
        expect(fake.writes.single.$3, {'decision': decision, 'reason': 'Checked the job'});
        expect(find.textContaining('You cannot decide your own request.'), findsOneWidget);
        expect(find.textContaining('ApiException'), findsNothing);
      });
    }

    testWidgets('refund retry shows the gateway reason without claiming a lost reply', (tester) async {
      await open(tester, 2, {'POST /refunds/r2/retry': refuse(502, 'GATEWAY_ERROR', 'Gateway declined.')}, (_) async {
        await press(tester, find.byKey(const Key('retry_refund_btn')));
      });
      expect(find.text('Retry failed: Gateway declined.'), findsOneWidget);
      expect(find.text('Refund retry initiated'), findsNothing);
    });

    testWidgets('batch approve confirms, sends the reason and shows the founder limit', (tester) async {
      final fake = await open(tester, 3, {'POST /payout-batches/d1/approve': refuse(403, 'BUSINESS_RULE', 'Above your limit.')},
          (fake) async {
        await press(tester, find.byTooltip('Approve Batch'));
        expect(fake.writes, isEmpty);
        await press(tester, confirmReason);
      });
      expect(fake.writes.single.$3, {'reason': 'Audit completed and payout batch approved'});
      expect(find.text('Batch not approved: Above your limit.'), findsOneWidget);
    });

    testWidgets('batch reject sends the admin\'s reason, not a canned one', (tester) async {
      final fake = await open(tester, 3, {}, (_) async {
        await press(tester, find.byTooltip('Reject Batch'));
        await tester.enterText(reasonField, 'Totals do not match');
        await press(tester, confirmReason);
      });
      expect(fake.writes.single.$3, {'reason': 'Totals do not match'});
    });

    testWidgets('bank refused payout needs 5 characters', (tester) async {
      final fake = await open(tester, 3, {}, (fake) async {
        await press(tester, find.byKey(const Key('fail_payout_i1')));
        await tester.enterText(reasonField, 'no');
        await press(tester, confirmReason);
        expect(fake.writes, isEmpty);
        await tester.enterText(reasonField, 'Account closed');
        await press(tester, confirmReason);
      });
      expect(fake.writes.single.$2, endsWith('/payout-batches/a1/items/i1/fail'));
      expect(fake.writes.single.$3, {'reason': 'Account closed'});
    });

    testWidgets('batch mark paid needs a 6 character UTR and shows a duplicate UTR', (tester) async {
      final fake = await open(tester, 3, {
        'POST /payout-batches/a1/mark-paid': refuse(409, 'UTR_DUPLICATE', 'That UTR is already used.'),
      }, (fake) async {
        await press(tester, find.byTooltip('Mark Paid with UTR'));
        await tester.enterText(find.widgetWithText(TextField, 'Bank UTR Reference (required)'), '123');
        await press(tester, inDialog('Mark Paid'));
        expect(fake.writes, isEmpty);
        await tester.enterText(find.widgetWithText(TextField, 'Bank UTR Reference (required)'), 'HDFC123456');
        await press(tester, inDialog('Mark Paid'));
      });
      expect((fake.writes.single.$3 as Map)['utrNumber'], 'HDFC123456');
      expect(find.text('Batch not marked paid: That UTR is already used.'), findsOneWidget);
    });

    testWidgets('disabled payout batches say why and switch the button off', (tester) async {
      const why = 'Payout batches are off during the pilot. Pay each request and record its UTR.';
      await open(tester, 3, {'POST /money-hub/payout-batches/create': refuse(409, 'PAYOUT_BATCHES_DISABLED', why)}, (_) async {
        // Tapped directly: ensureVisible would scroll the tab view on to the next tab
        await tester.tap(find.text('Create Batch'));
        await tester.pumpAndSettle();
        await press(tester, inDialog('Generate Batch'));
      });
      expect(find.text(why), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(find.ancestor(of: find.text('Create Batch'), matching: find.bySubtype<ButtonStyleButton>())).onPressed, isNull);
    });

    testWidgets('create batch blocks a short reason', (tester) async {
      final fake = await open(tester, 3, {}, (_) async {
        await press(tester, find.text('Create Batch'));
        await tester.enterText(find.widgetWithText(TextField, 'Reason'), 'abc');
        await press(tester, inDialog('Generate Batch'));
      });
      expect(fake.writes, isEmpty);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('request refund blocks a zero amount', (tester) async {
      final fake = await open(tester, 2, {}, (_) async {
        await press(tester, find.text('Request Refund'));
        await press(tester, inDialog('Submit Request'));
      });
      expect(fake.writes, isEmpty);
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  testWidgets('cash refund owed shows the server text, not the exception dump', (tester) async {
    final fake = FakeApi({'POST /cash-refunds': refuse(400, 'ALREADY_OWED', 'A refund is already recorded.')});
    await fake.run(() async {
      await screen(tester, AdminCashRefundsDialog(repository: AdminMoneyHubRepository()));
      await press(tester, find.textContaining('Record'));
      await tester.enterText(find.widgetWithText(TextField, 'Booking number'), 'FK1');
      await tester.enterText(find.widgetWithText(TextField, 'Amount (₹)'), '10');
      await tester.enterText(find.widgetWithText(TextField, 'Reason'), 'Overpaid cash');
      await press(tester, find.text('Save'));
    });
    expect(find.text('A refund is already recorded.'), findsOneWidget);
  });

  testWidgets('bank change decision asks for a reason and shows the refusal', (tester) async {
    final fake = FakeApi({
      'GET /bank-change-requests': ok([{'id': 'bc1', 'worker_id': 'w1', 'status': 'PENDING'}]),
      'POST /bank-change-requests/bc1/review': (404, {'success': false, 'message': 'not found'}),
    });
    await fake.run(() async {
      await screen(tester, AdminEarningsWithdrawalsView(repository: repo));
      await press(tester, find.text('Bank Changes'));
      await press(tester, find.text('Reject'));
      expect(fake.writes, isEmpty);
      await tester.enterText(reasonField, 'Name differs');
      await press(tester, confirmReason);
    });
    expect(fake.writes.single.$3, {'action': 'REJECT', 'reason': 'Name differs'});
    expect(find.text('Bank change not updated: not found'), findsOneWidget);
  });

  testWidgets('cash settlement shows the refusal in the dialog', (tester) async {
    final fake = FakeApi({
      'GET /cash-collection/summary': ok(<String, Object>{}),
      'GET /cash-collection/workers': ok([
        {'workerId': 'w1', 'workerName': 'Ravi', 'cashInHandPaise': 5000}
      ]),
      'POST /cash-collection/settle': refuse(409, 'IDEMPOTENCY_KEY_REUSED', 'Use a new key.'),
    });
    await fake.run(() async {
      await screen(tester, const AdminCashCollectionView());
      await press(tester, find.text('Settle Cash'));
      final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
      await tester.enterText(fields.at(0), '10');
      await tester.enterText(fields.last, 'Deposit');
      await press(tester, find.text('Confirm Settle'));
    });
    expect(find.text('Settlement failed: Use a new key.'), findsOneWidget);
    expect(find.textContaining('Settled Rs'), findsNothing);
  });

  testWidgets('withdrawal decision that the server refuses says why', (tester) async {
    final fake = FakeApi({
      'GET /admin/withdrawals': ok([
        {'id': 'wd1', 'worker_id': 'w1', 'amount_paise': 100, 'status': 'PENDING'}
      ]),
      'POST /withdrawals/wd1/review': (409, {'success': false, 'message': 'Withdrawal already PAID'}),
    });
    await fake.run(() async {
      await screen(tester, AdminEarningsWithdrawalsView(repository: AdminRepository()));
      await press(tester, find.text('Approve'));
      await tester.enterText(reasonField, 'Checked');
      await press(tester, confirmReason);
    });
    expect((fake.writes.single.$3 as Map)['action'], 'APPROVE');
    expect(find.text('Withdrawal not updated: Withdrawal already PAID'), findsOneWidget);
  });

  for (final (status, button) in [('REQUESTED', 'Approve'), ('PROCESSING', 'Approve'), ('APPROVED', 'Mark Paid')]) {
    testWidgets('$button on a $status payout needs the bank UTR, sends it and shows a refusal', (tester) async {
      final fake = FakeApi({
        'GET /admin/payouts': ok([
          {'id': 'p1', 'status': status, 'amountPaise': 50000, 'workerId': 'w1'},
        ]),
        'PATCH /admin/payouts/p1/status': refuse(403, 'FOUNDER_APPROVAL_REQUIRED', 'Only the founder can mark it paid.'),
      });
      await fake.run(() async {
        await screen(tester, const AdminPaymentsPayoutsView());
        await press(tester, find.byType(Tab).at(1));
        await press(tester, find.text(button));
        await press(tester, confirmReason);
        await tester.enterText(reasonField, '  12345 ');
        await press(tester, confirmReason);
        expect(find.text('Bank UTR: at least 6 characters'), findsOneWidget);
        expect(fake.writes, isEmpty);
        await tester.enterText(reasonField, ' HDFC123456 ');
        await press(tester, confirmReason);
      });
      expect(fake.writes.single.$3, {'status': 'PAID', 'utrNumber': 'HDFC123456'});
      expect(find.text('Payout not updated: Only the founder can mark it paid.'), findsOneWidget);
    });
  }

  testWidgets('bonus reward approval that fails says why', (tester) async {
    final fake = FakeApi({
      'GET /incentives/worker-progress': ok([
        {'id': 'g1', 'workerName': 'Ravi', 'isQualified': true, 'incentiveStatus': 'PENDING', 'currentProgress': 5, 'targetJobs': 5, 'progressPct': 100}
      ]),
      'POST /incentives/approve-reward': refuse(403, 'FORBIDDEN', 'Not your role.'),
    });
    await fake.run(() async {
      await screen(tester, const AdminWorkerIncentivesView());
      await press(tester, find.text('Approve Reward'));
    });
    expect(find.text('Reward not approved: Not your role.'), findsOneWidget);
  });

  test('revoking a key or a membership, and creating a reward program, throw the reason', () async {
    final fake = FakeApi({
      'POST /applications/k1/revoke': refuse(403, 'FORBIDDEN', 'No'),
      'POST /subscribers/m1/revoke': refuse(404, 'NOT_FOUND', 'Gone'),
      'POST /incentives/programs': refuse(400, 'BAD', 'Bad target'),
    });
    await fake.run(() async {
      await expectLater(AdminRepository().revokeApiKey('k1'), refused('No'));
      await expectLater(AdminRepository().revokeMembership('m1'), refused('Gone'));
      await expectLater(
          AdminRepository().createIncentiveProgram(programName: 'P', targetJobs: 1, rewardRupees: 1), refused('Bad target'));
    });
  });

  test('a request that never left is not reported as maybe done; a timeout is', () {
    String text(String code, int status) => adminErrorText(ApiException(code: code, message: 'M.', statusCode: status));
    expect(text('NO_INTERNET', 0), 'M.');
    expect(text('NETWORK_TIMEOUT', 408), contains('may still have gone through'));
  });
}
