import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminMoneyHubRepository extends AdminBaseRepository {
  static AdminMoneyHubRepository _instance = AdminMoneyHubRepository();
  static AdminMoneyHubRepository get instance => _instance;
  static set instance(AdminMoneyHubRepository repo) => _instance = repo;
  /// These lists come 20 to a page unless asked (100 at most): read every page.
  Future<List<Map<String, dynamic>>> _allPages(String url) async {
    final join = url.contains('?') ? '&' : '?';
    final all = <Map<String, dynamic>>[];
    for (var page = 1;; page++) {
      final rows = unwrapList(await apiClient.get('$url${join}page=$page&limit=100'));
      all.addAll(rows);
      if (rows.length < 100) return all;
    }
  }

  Future<List<Map<String, dynamic>>> fetchCommissions() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/commissions';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchCommissions failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createCommission(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/commissions';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: createCommission failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateCommission(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/commissions/$id';
      final res = await apiClient.patch(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: updateCommission failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchRefunds({String? status}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/refunds';
      if (status != null && status.isNotEmpty) url += '?status=$status';
      return await _allPages(url);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchRefunds failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchCashRefunds() async =>
      unwrapList(await apiClient.get('${ApiConfig.baseUrl}/api/v1/admin/money-hub/cash-refunds'));

  Future<void> recordCashRefund(Map<String, dynamic> data) async {
    await apiClient.post('${ApiConfig.baseUrl}/api/v1/admin/money-hub/cash-refunds', body: data);
  }

  Future<void> markCashRefundPaid(String id, Map<String, dynamic> data) async {
    await apiClient.post('${ApiConfig.baseUrl}/api/v1/admin/money-hub/cash-refunds/$id/paid', body: data);
  }

  static String get _youpi => '${ApiConfig.baseUrl}/api/v1/admin/money-hub/youpi';

  Future<Map<String, dynamic>> fetchYoupiOverview() async => _data(await apiClient.get('$_youpi/overview'));

  Future<void> killYoupi() async {
    await apiClient.post('$_youpi/kill-switch', body: {});
  }

  Future<void> confirmYoupiPayment(String paymentId, Map<String, dynamic> data) async {
    await apiClient.post('${ApiConfig.baseUrl}/api/v1/admin/payments/youpi/$paymentId/confirm', body: data);
  }

  Future<Map<String, dynamic>> uploadYoupiStatement(String csv) async => _data(await apiClient.post('$_youpi/statement', body: {'csv': csv}));

  Future<Map<String, dynamic>> fetchYoupiReport(String date) async => _data(await apiClient.get('$_youpi/report?date=$date'));

  /// ApiClient already hands back `data`; a raw {data: {...}} envelope is accepted too.
  static Map<String, dynamic> _data(dynamic res) {
    final data = res is Map && res['data'] is Map ? res['data'] : res;
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<String> fetchDailyMetricsCsv() async {
    final res = await apiClient.get('${ApiConfig.baseUrl}/api/v1/admin/reports/daily-metrics');
    if (res is! String) throw Exception('The server did not send a CSV file');
    return res;
  }

  Future<Map<String, dynamic>> requestRefund(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/refunds/request';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: requestRefund failed: $e');
      rethrow;
    }
  }

  /// Sends a FAILED refund again, as the same refund so it cannot be paid twice.
  Future<Map<String, dynamic>> retryRefund(String refundId) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/refunds/$refundId/retry';
      final res = await apiClient.post(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: retryRefund failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> approveRefund(String id, {required String decision, required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/refunds/$id/approve';
      final res = await apiClient.post(url, body: {'decision': decision, 'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: approveRefund failed: $e');
      rethrow;
    }
  }

  /// Asks the gateway again about a refund it never confirmed; it cannot pay twice.
  Future<void> reconcileRefund(String refundId) async {
    await apiClient.post('${ApiConfig.baseUrl}/api/v1/admin/money-hub/refunds/$refundId/reconcile');
  }

  /// Every worker on the server, a page (50 at most) at a time.
  Future<List<Map<String, dynamic>>> fetchWorkerChoices() async {
    final all = <Map<String, dynamic>>[];
    for (var page = 1;; page++) {
      final rows = unwrapList(await apiClient.get('${ApiConfig.baseUrl}/api/v1/admin/workers?page=$page&limit=50'));
      all.addAll(rows);
      if (rows.length < 50) return all;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPayoutBatches() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/payout-batches';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchPayoutBatches failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createPayoutBatch(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/payout-batches/create';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: createPayoutBatch failed: $e');
      rethrow;
    }
  }

  Future<void> rejectPayoutBatch(String id, String reason) async {
    await apiClient.post('${ApiConfig.baseUrl}/api/v1/admin/money-hub/payout-batches/$id/reject', body: {'reason': reason});
  }

  /// The bank refused this one transfer: its money goes back to the worker's balance.
  Future<void> failPayoutItem(String batchId, String itemId, String reason) async {
    await apiClient.post('${ApiConfig.baseUrl}/api/v1/admin/money-hub/payout-batches/$batchId/items/$itemId/fail', body: {'reason': reason});
  }

  /// The bank transfer file for an approved batch.
  Future<String> fetchPayoutBankCsv(String id) async {
    final res = await apiClient.get('${ApiConfig.baseUrl}/api/v1/admin/money-hub/payout-batches/$id/bank-csv');
    if (res is! String) throw Exception('The server did not send a bank file');
    return res;
  }

  Future<Map<String, dynamic>> approvePayoutBatch(String id, String reason) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/payout-batches/$id/approve';
      final res = await apiClient.post(url, body: {'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: approvePayoutBatch failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> markPayoutPaid(String id, {required String utrNumber, required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/payout-batches/$id/mark-paid';
      final res = await apiClient.post(url, body: {'utrNumber': utrNumber, 'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: markPayoutPaid failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchReconciliation({String? status}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/reconciliation';
      if (status != null && status.isNotEmpty) url += '?status=$status';
      // The reply's `data` is the list itself; its `summary` sibling is dropped by ApiClient, so it is
      // counted here the same way. 'rec_sample_*' rows are made up by the server when it has none.
      final rows = unwrapList(await apiClient.get(url))
          .where((r) => !'${r['id']}'.startsWith('rec_sample_'))
          .toList();
      return {
        'data': rows,
        'summary': {
          'totalChecked': rows.length,
          'matchedCount': rows.where((r) => r['status'] == 'MATCHED').length,
          'discrepancyCount': rows.where((r) => r['status'] == 'DISCREPANCY').length,
        },
      };
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchReconciliation failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> syncReconciliation(String reason) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/reconciliation/sync';
      final res = await apiClient.post(url, body: {'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: syncReconciliation failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchPnl({String? date}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/pnl';
      if (date != null) url += '?date=$date';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchPnl failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchInvoices({String? status}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/invoices';
      if (status != null && status.isNotEmpty) url += '?status=$status';
      return await _allPages(url);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchInvoices failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchOverview({String range = '30d'}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/overview?range=$range';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchOverview failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchLedger({String? bookingId}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/ledger?limit=200';
      if (bookingId != null && bookingId.isNotEmpty) url += '&bookingId=$bookingId';
      // The totals cover the whole ledger; the entries come a page at a time
      final entries = <dynamic>[];
      for (var page = 1;; page++) {
        final ledger = unwrapItem(await apiClient.get('$url&page=$page'));
        final rows = ledger['entries'] as List? ?? const [];
        entries.addAll(rows);
        if (rows.length < 200) return {...ledger, 'entries': entries};
      }
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchLedger failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPayments({String? status, String? search, String? mode}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/payments';
      final params = <String>[];
      if (status != null && status.isNotEmpty) params.add('status=$status');
      if (search != null && search.isNotEmpty) params.add('search=${Uri.encodeComponent(search)}');
      if (mode != null && mode.isNotEmpty) params.add('mode=$mode');
      if (params.isNotEmpty) url += '?${params.join('&')}';
      return await _allPages(url);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchPayments failed: $e');
      rethrow;
    }
  }

  /// The same key until the server answers, so a retry after a lost answer is not a second mark.
  String _paymentKey(String what, String id, String reason) => _adjustmentKeys.putIfAbsent(
      '$what|$id|$reason', () => 'idem_pay_${what}_${id}_${DateTime.now().microsecondsSinceEpoch}');

  Future<Map<String, dynamic>> markPaymentPaid(String id, {required String reason, String? idempotencyKey}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/payments/$id/mark-paid';
      final res = await apiClient.post(url, body: {
        'reason': reason,
        'idempotencyKey': idempotencyKey ?? _paymentKey('paid', id, reason),
      });
      _adjustmentKeys.remove('paid|$id|$reason');
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: markPaymentPaid failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> markPaymentFailed(String id, {required String reason, String? idempotencyKey}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/payments/$id/mark-failed';
      final res = await apiClient.post(url, body: {
        'reason': reason,
        'idempotencyKey': idempotencyKey ?? _paymentKey('fail', id, reason),
      });
      _adjustmentKeys.remove('fail|$id|$reason');
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: markPaymentFailed failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> verifyPaymentGateway(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/payments/$id/verify-gateway';
      final res = await apiClient.post(url, body: {});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: verifyPaymentGateway failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchAdjustments({String? workerId, String? type}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/adjustments';
      final params = <String>[];
      if (workerId != null && workerId.isNotEmpty) params.add('workerId=$workerId');
      if (type != null && type.isNotEmpty) params.add('type=$type');
      if (params.isNotEmpty) url += '?${params.join('&')}';
      return await _allPages(url);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchAdjustments failed: $e');
      rethrow;
    }
  }

  /// One key per bonus or penalty until the server answers, so a retry after a lost reply cannot post it twice.
  static final Map<String, String> _adjustmentKeys = {};

  Future<Map<String, dynamic>> createAdjustment({
    required String workerId,
    required String workerName,
    required String type,
    required int amountPaise,
    required String reasonCode,
    required String reason,
    String? idempotencyKey,
  }) async {
    final what = '$workerId|$type|$amountPaise|$reasonCode|$reason';
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/adjustments';
      final res = await apiClient.post(url, body: {
        'workerId': workerId,
        'workerName': workerName,
        'type': type,
        'amountPaise': amountPaise,
        'reasonCode': reasonCode,
        'reason': reason,
        'idempotencyKey': idempotencyKey ?? _adjustmentKeys.putIfAbsent(what, () => 'idem_adj_${workerId}_${DateTime.now().microsecondsSinceEpoch}'),
      });
      _adjustmentKeys.remove(what);
      return unwrapItem(res);
    } catch (e) {
      // Only "already recorded" (409) ends it. After any other refusal an earlier lost try may still have
      // saved, so the key is kept; the server stores a key only when it saves.
      if (e is ApiException && e.statusCode == 409) _adjustmentKeys.remove(what);
      debugPrint('AdminMoneyHubRepository: createAdjustment failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> simulateCommission({required double ratePercent, String scope = 'GLOBAL'}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/commissions/simulate';
      final res = await apiClient.post(url, body: {
        'ratePercent': ratePercent,
        'scope': scope,
      });
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: simulateCommission failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchSettings() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/settings';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: fetchSettings failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/settings';
      final res = await apiClient.patch(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: updateSettings failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> issueCreditNote(String invoiceId, {int? amountPaise, String? reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/invoices/$invoiceId/credit-note';
      final res = await apiClient.post(url, body: {
        'amountPaise': ?amountPaise,
        'reason': ?reason,
      });
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: issueCreditNote failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> regenerateInvoicePdf(String invoiceId) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/invoices/$invoiceId/regenerate-pdf';
      final res = await apiClient.post(url, body: {});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: regenerateInvoicePdf failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> markInvoiceSent(String invoiceId) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/money-hub/invoices/$invoiceId/mark-sent';
      final res = await apiClient.patch(url, body: {});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminMoneyHubRepository: markInvoiceSent failed: $e');
      rethrow;
    }
  }
}
