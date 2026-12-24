import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminCustomers360Repository extends AdminBaseRepository {
  Future<List<Map<String, dynamic>>> fetchCustomers({
    String? search,
    String? segment,
    bool? isBlocked,
    bool hideTest = true,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360?page=$page&limit=$limit&hideTest=$hideTest';
      if (search != null && search.isNotEmpty) url += '&search=${Uri.encodeComponent(search)}';
      if (segment != null && segment.isNotEmpty) url += '&segment=$segment';
      if (isBlocked != null) url += '&isBlocked=$isBlocked';

      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: fetchCustomers failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchCustomer360(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: fetchCustomer360 failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> revealPii(String id, String reason) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/reveal-pii';
      final res = await apiClient.post(url, body: {'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: revealPii failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateProfile(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id';
      final res = await apiClient.patch(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: updateProfile failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateBlockStatus(
    String id, {
    required bool isBlocked,
    required String reason,
  }) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/block-status';
      final res = await apiClient.post(url, body: {'isBlocked': isBlocked, 'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: updateBlockStatus failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> adjustWallet(
    String id, {
    required String type,
    required int amountPaise,
    required String reason,
  }) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/wallet-adjust';
      final res = await apiClient.post(url, body: {'type': type, 'amountPaise': amountPaise, 'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: adjustWallet failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchNotes(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/notes';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: fetchNotes failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> addNote(String id, String note) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/notes';
      final res = await apiClient.post(url, body: {'note': note});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: addNote failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchDpdp(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/dpdp';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: fetchDpdp failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> exportDpdpData(String id, String reason) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/dpdp/export';
      final res = await apiClient.post(url, body: {'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: exportDpdpData failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createDeleteRequest(
    String id, {
    required String requestType,
    required String reason,
  }) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/dpdp/delete-request';
      final res = await apiClient.post(url, body: {'requestType': requestType, 'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: createDeleteRequest failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSegments() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/segments';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: fetchSegments failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> mergePreview(String sourceId, String targetId) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/merge-preview';
      final res = await apiClient.post(url, body: {'primaryId': targetId, 'duplicateId': sourceId});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: mergePreview failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchFraudFlags(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/fraud-flags';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCustomers360Repository: fetchFraudFlags failed: $e');
      rethrow;
    }
  }

  Future<void> sendNotification(String id, {required String title, required String body, required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/$id/notify';
      await apiClient.post(url, body: {'title': title, 'body': body, 'reason': reason});
    } catch (e) {
      debugPrint('AdminCustomers360Repository: sendNotification failed: $e');
      rethrow;
    }
  }

  Future<String> exportCsv({String? segment, bool? isBlocked}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/customers-360/export?format=csv';
      if (segment != null && segment.isNotEmpty) url += '&segment=$segment';
      if (isBlocked != null) url += '&isBlocked=$isBlocked';
      final res = await apiClient.get(url);
      return res.toString(); // a text/csv reply arrives as the file itself
    } catch (e) {
      debugPrint('AdminCustomers360Repository: exportCsv failed: $e');
      rethrow;
    }
  }
}
