// test/item5_failed_refunds_test.dart
//
// Item 5 – Failed Refunds: dashboard alert/count + list view with Retry button.
// Renders AdminMoneyHubView with a mock money-hub repo that returns one FAILED refund.
// (AdminRepository is the real singleton; its cash/coupon fetches will fail safely
//  since the view catches errors with catchError.)
//
// Verifies:
//   1. The 'Failed' filter chip is present in the Refunds tab.
//   2. The alert banner appears (failedCount > 0).
//   3. The FAILED refund row is visible.
//   4. The Retry button is rendered for the FAILED refund.
//   5. After tapping Retry the repo method is called (retryCallCount == 1).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';

// ── Minimal mock repo – only overrides money-hub methods ──────────────────────

class _MockMoneyHubRepo extends AdminMoneyHubRepository {
  int retryCallCount = 0;

  @override
  Future<Map<String, dynamic>> fetchOverview({String range = '30d'}) async => {
        'grossBookingValuePaise': 0,
        'collectedOnlinePaise': 0,
        'codCollectedPaise': 0,
        'discountsGivenPaise': 0,
        'refundsPaise': 0,
        'commissionEarnedPaise': 0,
        'workerPayoutsDuePaise': 0,
        'cashInHandWorkersPaise': 0,
        'platformMarginPaise': 0,
        'alerts': <String, dynamic>{
          'failedPayments': 0,
          'stuckPayments': 0,
          'cashOverLimit': 0,
          'refundsPendingApproval': 0,
          'payoutBatchesPending': 0,
        },
        'trend': <dynamic>[],
      };

  @override
  Future<List<Map<String, dynamic>>> fetchCommissions() async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchPayoutBatches() async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchRefunds({String? status}) async => [
        {
          'id': 'rfd-failed-01',
          'paymentId': 'pay-failed-01',
          'bookingId': 'bkg-failed-01',
          'amountPaise': 25000,
          'reason': 'Gateway timeout',
          'status': 'FAILED',
        },
      ];

  @override
  Future<Map<String, dynamic>> retryRefund(String paymentId,
      {required int amountPaise,
      String reason = 'Admin retry of failed refund'}) async {
    retryCallCount++;
    return {'success': true, 'refundId': 'rfd-new-01'};
  }

  @override
  Future<Map<String, dynamic>> approveRefund(String id,
          {required String decision, required String reason}) async =>
      {};

  @override
  Future<Map<String, dynamic>> fetchReconciliation({String? status}) async =>
      {};

  @override
  Future<Map<String, dynamic>> fetchPnl({String? date}) async => {};

  @override
  Future<Map<String, dynamic>> fetchLedger({String? bookingId}) async => {};

  @override
  Future<List<Map<String, dynamic>>> fetchPayments(
          {String? status, String? search, String? mode}) async =>
      [];

  @override
  Future<Map<String, dynamic>> fetchSettings() async => {};

  @override
  Future<List<Map<String, dynamic>>> fetchInvoices({String? status}) async =>
      [];

  @override
  Future<List<Map<String, dynamic>>> fetchAdjustments(
          {String? workerId, String? type}) async =>
      [];

  @override
  Future<Map<String, dynamic>> markPaymentPaid(String id,
          {required String reason, String? idempotencyKey}) async =>
      {};

  @override
  Future<Map<String, dynamic>> markPaymentFailed(String id,
          {required String reason, String? idempotencyKey}) async =>
      {};

  @override
  Future<Map<String, dynamic>> verifyPaymentGateway(String id) async => {};

  @override
  Future<Map<String, dynamic>> markPayoutPaid(String id,
          {required String utrNumber, required String reason}) async =>
      {};

  @override
  Future<Map<String, dynamic>> approvePayoutBatch(String id,
          String reason) async =>
      {};

  @override
  Future<Map<String, dynamic>> createPayoutBatch(
          Map<String, dynamic> data) async =>
      {};

  @override
  Future<Map<String, dynamic>> createCommission(
          Map<String, dynamic> data) async =>
      {};

  @override
  Future<Map<String, dynamic>> updateCommission(
          String id, Map<String, dynamic> data) async =>
      {};

  @override
  Future<Map<String, dynamic>> simulateCommission(
          {required double ratePercent, String scope = 'GLOBAL'}) async =>
      {};

  @override
  Future<Map<String, dynamic>> updateSettings(
          Map<String, dynamic> data) async =>
      {};

  @override
  Future<Map<String, dynamic>> issueCreditNote(String invoiceId,
          {int? amountPaise, String? reason}) async =>
      {};

  @override
  Future<Map<String, dynamic>> regenerateInvoicePdf(
          String invoiceId) async =>
      {};

  @override
  Future<Map<String, dynamic>> markInvoiceSent(String invoiceId) async =>
      {};

  @override
  Future<Map<String, dynamic>> requestRefund(
          Map<String, dynamic> data) async =>
      {};
}

// ── Widget helper ──────────────────────────────────────────────────────────────

Widget _buildApp(_MockMoneyHubRepo repo) {
  AdminMoneyHubRepository.instance = repo;
  return MaterialApp(
    home: Scaffold(
      body: AdminMoneyHubView(
        initialTab: 2, // Refunds tab (0-indexed: overview=0, payments=1, refunds=2)
        repository: repo,
      ),
    ),
  );
}

// ── Tests ──────────────────────────────────────────────────────────────────────

void main() {
  group('Item 5 – Failed Refunds UI', () {
    testWidgets('Refunds tab: Failed filter chip is present', (tester) async {
      final repo = _MockMoneyHubRepo();
      await tester.pumpWidget(_buildApp(repo));
      await tester.pumpAndSettle();

      expect(find.text('Failed'), findsAtLeastNWidgets(1));
    });

    testWidgets('Refunds tab: alert banner shows when FAILED refund exists',
        (tester) async {
      final repo = _MockMoneyHubRepo();
      await tester.pumpWidget(_buildApp(repo));
      await tester.pumpAndSettle();

      // Alert banner text: "1 FAILED refund requires admin retry."
      expect(find.textContaining('FAILED refund'), findsAtLeastNWidgets(1));
    });

    testWidgets('Refunds tab: FAILED refund row is visible', (tester) async {
      final repo = _MockMoneyHubRepo();
      await tester.pumpWidget(_buildApp(repo));
      await tester.pumpAndSettle();

      // The refund row subtitle contains "Status: FAILED"
      expect(find.textContaining('FAILED'), findsAtLeastNWidgets(1));
    });

    testWidgets('Refunds tab: Retry button rendered for FAILED refund',
        (tester) async {
      final repo = _MockMoneyHubRepo();
      await tester.pumpWidget(_buildApp(repo));
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsAtLeastNWidgets(1));
    });

    testWidgets('Retry button tap calls retryRefund on repo', (tester) async {
      final repo = _MockMoneyHubRepo();
      await tester.pumpWidget(_buildApp(repo));
      await tester.pumpAndSettle();

      final retryBtn = find.text('Retry');
      expect(retryBtn, findsAtLeastNWidgets(1));

      await tester.tap(retryBtn.first);
      await tester.pumpAndSettle();

      expect(repo.retryCallCount, 1);
    });
  });
}
