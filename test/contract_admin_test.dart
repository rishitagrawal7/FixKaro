import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_support_safety_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_approval_engine_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_refunds_dialog.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_feature_flags_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_kyc_review_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_operations_alerts_panel.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_support_inbox_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_youpi_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The admin app against the shapes the backend routes send (test/fixtures/contract/admin).
Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/contract/admin/$name.json').readAsStringSync()) as Map<String, dynamic>;

/// GET path suffix to fixture name.
const routes = {
  '/money-hub/overview': 'money_overview',
  '/money-hub/payments': 'money_payments',
  '/money-hub/refunds': 'money_refunds',
  '/money-hub/payout-batches': 'money_payout_batches',
  '/money-hub/adjustments': 'money_adjustments',
  '/money-hub/ledger': 'money_ledger',
  '/money-hub/invoices': 'money_invoices',
  '/money-hub/pnl': 'money_pnl',
  '/money-hub/settings': 'money_settings',
  '/money-hub/commissions': 'money_commissions',
  '/money-hub/reconciliation': 'money_reconciliation',
  '/money-hub/cash-refunds': 'money_cash_refunds',
  '/youpi/overview': 'youpi_overview',
  '/approvals/requests': 'approvals_requests',
  '/admin/bookings-center': 'bookings_center_list',
  '/admin/bookings-center/00000000-0000-4000-8000-000000000101': 'bookings_center_detail',
  '/admin/alerts': 'ops_alerts',
  '/kyc/review-queue': 'kyc_review_queue',
  '/support-safety/tickets': 'support_tickets',
  '/admin/feature-flags': 'feature_flags',
  '/admin/me': 'admin_me',
};

/// Serves the fixtures; [edit] changes one before it is sent. Records what was written.
class Server {
  Server([this.edit = const {}]);
  final Map<String, void Function(dynamic data)> edit;
  final sent = <String, Object?>{};

  Future<T> run<T>(Future<T> Function() body) => http.runWithClient(body, () => MockClient((request) async {
        final path = request.url.path;
        Object answer = {'success': true, 'data': <Object>[]};
        if (request.method != 'GET') {
          sent['${request.method} ${path.split('/api/v1').last}'] =
              request.body.isEmpty ? null : jsonDecode(request.body);
          answer = path.endsWith('/process')
              ? fixture('approval_process')
              : path.endsWith('/price-adjust')
                  ? fixture('booking_price_adjust')
                  : {'success': true, 'data': <String, Object>{}};
        } else {
          for (final route in routes.entries) {
            if (path.endsWith(route.key)) {
              final json = fixture(route.value);
              edit[route.value]?.call(json['data']);
              answer = json;
            }
          }
        }
        return http.Response.bytes(utf8.encode(jsonEncode(answer)), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }));
}

Future<void> pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1600, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

Future<void> hub(WidgetTester tester, int tab, {Map<String, void Function(dynamic)> edit = const {}}) =>
    Server(edit).run(() => pump(
        tester, AdminMoneyHubView(key: UniqueKey(), initialTab: tab, repository: AdminMoneyHubRepository())));

Finder has(String text) => find.textContaining(text, findRichText: true);

void main() {
  group('money hub reads the server fields', () {
    final tabs = <String, (int, List<String>)>{
      'overview': (0, ['Rs 12500.50', 'Rs 8200.00', 'Failed Payments: 2', 'Stuck Payments: 1', 'Pending Refunds: 3']),
      'payments': (1, ['Rs 499.00 — order_1', 'Gateway ID: pay_1', 'Gateway ID: —']),
      'refunds': (2, ['Rs 149.00', 'PENDING_APPROVAL', '1 FAILED refund']),
      'payout batches': (3, ['PB-1766222000000 — Rs 900.00', 'Ravi Kumar: Rs 900.00', 'UTR: Pending']),
      'adjustments': (5, ['Ravi Kumar — Rs 50.00 (BONUS)', 'QUALITY: Great work']),
      'commissions': (6, ['GLOBAL Commission — 15%']),
      'reconciliation': (8, ['Expected: Rs 499.00', 'Captured: Rs 399.00', 'Short capture']),
      'p&l': (9, ['Rs 351.00', 'Rs 2500.00', 'Rs 149.00', 'Margin on net revenue: 14.04%']),
      'invoices': (10, ['INV-2026-0007 — Rs 499.00', 'Meena Sharma', 'CGST+SGST: Rs 76.12']),
    };
    for (final MapEntry(key: name, value: (tab, texts)) in tabs.entries) {
      testWidgets(name, (tester) async {
        await hub(tester, tab);
        for (final t in texts) {
          expect(has(t), findsWidgets, reason: t);
        }
      });
    }

    testWidgets('saved limits come from the server', (tester) async {
      await hub(tester, 11);
      for (final t in ['1500.0', '40000.0', '3000.0']) {
        expect(find.text(t), findsOneWidget);
      }
    });
  });

  group('a missing money field is never shown as an amount', () {
    testWidgets('overview', (tester) async {
      await hub(tester, 0, edit: {
        'money_overview': (d) => d
          ..remove('grossBookingValuePaise')
          ..remove('alerts'),
      });
      expect(has('Rs —'), findsOneWidget);
      expect(has('Failed Payments: —'), findsOneWidget);
    });

    testWidgets('P&L', (tester) async {
      await hub(tester, 9, edit: {'money_pnl': (d) => (d as Map).clear()});
      expect(has('Rs 0.00'), findsNothing);
      expect(has('Rs —'), findsWidgets);
    });

    testWidgets('settings are left blank and Save sends nothing', (tester) async {
      final server = Server({'money_settings': (d) => (d as Map).clear()});
      await server.run(() async {
        await pump(tester, AdminMoneyHubView(initialTab: 11, repository: AdminMoneyHubRepository()));
        expect(find.text('2000.0'), findsNothing);
        await tester.tap(find.text('Save Financial Controls'));
        await tester.pumpAndSettle();
      });
      expect(server.sent, isEmpty);
    });

    testWidgets('invoice tax and refund amount', (tester) async {
      await hub(tester, 10, edit: {'money_invoices': (d) => d[0].remove('cgstAmountPaise')});
      expect(has('CGST+SGST: Rs —'), findsOneWidget);
      await hub(tester, 2, edit: {'money_refunds': (d) => d[0].remove('amountPaise')});
      expect(has('Rs —'), findsOneWidget);
    });

    testWidgets('cash refunds', (tester) async {
      await Server().run(() => pump(tester, AdminCashRefundsDialog(repository: AdminMoneyHubRepository())));
      expect(has('₹250.50 · FK-1001'), findsOneWidget);
      await Server({'money_cash_refunds': (d) => d[0].remove('amountPaise')})
          .run(() => pump(tester, AdminCashRefundsDialog(key: UniqueKey(), repository: AdminMoneyHubRepository())));
      expect(has('₹— · FK-1001'), findsOneWidget);
    });

    testWidgets('UPI desk', (tester) async {
      await Server({'youpi_overview': (d) => d.remove('usedTodayPaise')})
          .run(() => pump(tester, AdminYoupiDialog(repository: AdminMoneyHubRepository())));
      expect(has('Used today ₹— of ₹20000.00'), findsOneWidget);
      expect(has('₹499.01 · FK-1002'), findsOneWidget);
    });
  });

  group('a status the app does not know does not crash', () {
    testWidgets('money lists', (tester) async {
      for (final (tab, name) in [(1, 'money_payments'), (2, 'money_refunds'), (3, 'money_payout_batches')]) {
        await hub(tester, tab, edit: {name: (d) => d[0]['status'] = 'SOMETHING_NEW'});
        expect(tester.takeException(), isNull);
        expect(has('SOMETHING_NEW'), findsWidgets, reason: name);
      }
    });
  });

  group('approvals', () {
    Future<void> open(WidgetTester tester, [void Function(dynamic)? edit]) => Server({
          'approvals_requests': ?edit,
        }).run(() => pump(tester, const AdminApprovalEngineView()));

    testWidgets('the paise figure is the amount shown', (tester) async {
      await open(tester);
      expect(has('Amount: ₹2500'), findsOneWidget);
    });

    test('price changes use diffPaise, unsigned', () {
      final rows = fixture('approvals_requests')['data'] as List;
      expect(approvalDisplayRupees(rows[1] as Map<String, dynamic>), 125.5);
      expect(approvalAmountProblem(rows[1] as Map<String, dynamic>), isNull);
    });

    testWidgets('no amount shows a dash and cannot be approved', (tester) async {
      await open(tester, (d) => d[0].remove('amountPaise'));
      expect(has('Amount: —'), findsOneWidget);
      expect(has('₹0'), findsNothing);
      expect(find.byKey(const Key('approval_amount_blocked_APR-ADJ-1')), findsOneWidget);
    });

    test('decision body and reply', () async {
      final server = Server();
      final repo = AdminRepository.instance;
      final status = await server.run(() => repo.processApprovalRequest('APR-ADJ-1', decision: 'APPROVED'));
      expect(server.sent['POST /admin/approvals/requests/APR-ADJ-1/process'],
          {'decision': 'APPROVED', 'rejectionReason': null});
      expect(status, 'APPROVED_PENDING');
      expect(repo.lastApprovalNextStep, 'Do not pay this refund by hand.');
    });
  });

  group('bookings center', () {
    testWidgets('list and money tab', (tester) async {
      await Server().run(() async {
        await pump(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
        expect(has('FK-1001'), findsOneWidget);
        expect(has('Meena Sharma • Total: Rs 499'), findsOneWidget);
        expect(has('SLA: BREACHED'), findsOneWidget);
        await tester.tap(has('FK-1001'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Money'));
        await tester.pumpAndSettle();
        expect(has('Booking Total: Rs 499'), findsOneWidget);
        expect(has('Total Paid: Rs 499'), findsOneWidget);
      });
    });

    testWidgets('missing total and unknown status are safe', (tester) async {
      await Server({
        'bookings_center_list': (d) => d[0]
          ..remove('totalRupees')
          ..['status'] = 'SOMETHING_NEW',
      }).run(() => pump(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository())));
      expect(has('Total: Rs —'), findsOneWidget);
      expect(has('SOMETHING_NEW'), findsOneWidget);
    });

    test('price adjust sends paise and reads the reply', () async {
      final server = Server();
      final res = await server.run(() => AdminBookingsCenterRepository()
          .adjustPrice('b1', {'adjustedTotalPaise': 59900, 'reason': 'Extra work'}));
      expect(server.sent['POST /admin/bookings-center/b1/price-adjust'],
          {'adjustedTotalPaise': 59900, 'reason': 'Extra work'});
      expect(res['adjustedTotalPaise'], 59900);
      expect(res['status'], 'PENDING');
    });
  });

  test('money request bodies match the route validators', () async {
    final server = Server();
    await server.run(() async {
      final repo = AdminMoneyHubRepository();
      await repo.requestRefund({'bookingId': 'FK-1001', 'amountPaise': 100, 'reason': 'Damaged'});
      await repo.approveRefund('r1', decision: 'APPROVE', reason: 'Checked');
      await repo.approvePayoutBatch('p1', 'Checked');
      await repo.markPayoutPaid('p1', utrNumber: 'UTR123', reason: 'Bank paid');
      await repo.createAdjustment(
          workerId: 'w1', workerName: 'Ravi', type: 'PENALTY', amountPaise: 100, reasonCode: 'LATE', reason: 'Came late', idempotencyKey: 'k1');
      await repo.issueCreditNote('i1', amountPaise: 100, reason: 'Short service');
    });
    expect(server.sent, {
      'POST /admin/money-hub/refunds/request': {'bookingId': 'FK-1001', 'amountPaise': 100, 'reason': 'Damaged'},
      'POST /admin/money-hub/refunds/r1/approve': {'decision': 'APPROVE', 'reason': 'Checked'},
      'POST /admin/money-hub/payout-batches/p1/approve': {'reason': 'Checked'},
      'POST /admin/money-hub/payout-batches/p1/mark-paid': {'utrNumber': 'UTR123', 'reason': 'Bank paid'},
      'POST /admin/money-hub/adjustments': {
        'workerId': 'w1', 'workerName': 'Ravi', 'type': 'PENALTY', 'amountPaise': 100,
        'reasonCode': 'LATE', 'reason': 'Came late', 'idempotencyKey': 'k1',
      },
      'POST /admin/money-hub/invoices/i1/credit-note': {'amountPaise': 100, 'reason': 'Short service'},
    });
  });

  group('alerts, KYC, support, flags, admin context', () {
    testWidgets('server alerts', (tester) async {
      await Server({
        'money_overview': (d) => d['alerts']['stuckPayments'] = 0,
        'ops_alerts': (d) => d['alerts'][1]['type'] = 'SOMETHING_NEW',
      }).run(() => pump(tester, const SingleChildScrollView(child: AdminOperationsAlertsPanel())));
      expect(has('Refund Failed (₹149.00)'), findsOneWidget);
      expect(has('Pending KYC > 24 Hours'), findsOneWidget);
    });

    testWidgets('KYC queue with a null number and an unknown status', (tester) async {
      await Server({'kyc_review_queue': (d) => d[1]['verificationStatus'] = 'SOMETHING_NEW'})
          .run(() => pump(tester, const AdminKycReviewView()));
      expect(has('••••••••9012'), findsWidgets);
      expect(has('SOMETHING_NEW'), findsWidgets);
    });

    test('KYC decision body: the route takes VERIFIED or REJECTED', () async {
      final server = Server();
      await server.run(() => AdminRepository.instance.verifyKycDocument('d1', status: 'REJECTED', rejectionReason: 'Blurred'));
      expect(server.sent['PATCH /admin/kyc/d1'], {'status': 'REJECTED', 'rejectionReason': 'Blurred'});
    });

    testWidgets('support inbox with null booking and SLA', (tester) async {
      await Server().run(() => pump(tester, const AdminSupportInboxView()));
      expect(has('Charged twice'), findsWidgets);
      expect(has('via PHONE'), findsOneWidget);
    });

    test('support request bodies', () async {
      final server = Server();
      await server.run(() async {
        final repo = AdminSupportSafetyRepository();
        await repo.assignTicket('t1', assignedTo: 'agent', reason: 'Billing');
        await repo.escalateTicket('t1', reason: 'Urgent');
        await repo.resolveTicket('t1', agentNotes: 'Refunded', reason: 'Sorted');
        await repo.bulkAction(ticketIds: ['t1'], action: 'assign', assignedTo: 'agent', reason: 'Shift');
      });
      expect(server.sent, {
        'POST /admin/support-safety/tickets/t1/assign': {'assignedTo': 'agent', 'reason': 'Billing'},
        'POST /admin/support-safety/tickets/t1/escalate': {'reason': 'Urgent'},
        'POST /admin/support-safety/tickets/t1/resolve': {'agentNotes': 'Refunded', 'reason': 'Sorted'},
        'POST /admin/support-safety/tickets/bulk': {
          'ticketIds': ['t1'], 'action': 'ASSIGN', 'assignedToId': 'agent', 'reason': 'Shift',
        },
      });
    });

    testWidgets('feature flags', (tester) async {
      await Server().run(() => pump(tester, const AdminFeatureFlagsView()));
      expect(has('YouPI UPI (pilot)'), findsWidgets);
    });

    test('admin context', () async {
      final context = await Server().run(() => AdminRepository.instance.fetchMyAdminContext());
      expect(context!.role, 'STAFF');
      expect(context.isSuperAdmin, isFalse);
      expect(context.permissions, ['payments:view']);
    });
  });
}
