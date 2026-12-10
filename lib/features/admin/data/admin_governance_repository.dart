import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminGovernanceRepository extends AdminBaseRepository {
  Future<List<Map<String, dynamic>>> fetchRoles() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/roles';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchRoles failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createRole(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/roles';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: createRole failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateRole(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/roles/$id';
      final res = await apiClient.patch(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: updateRole failed: $e');
      rethrow;
    }
  }

  Future<void> deleteRole(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/roles/$id';
      await apiClient.delete(url);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: deleteRole failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSessions() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/sessions';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchSessions failed: $e');
      rethrow;
    }
  }

  Future<void> terminateSession(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/sessions/$id';
      await apiClient.delete(url);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: terminateSession failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchLoginHistory({int page = 1, int limit = 20}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/login-history?page=$page&limit=$limit';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchLoginHistory failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchIpAllowlist() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/ip-allowlist';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchIpAllowlist failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> addIpAllowlist(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/ip-allowlist';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: addIpAllowlist failed: $e');
      rethrow;
    }
  }

  Future<void> removeIpAllowlist(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/ip-allowlist/$id';
      await apiClient.delete(url);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: removeIpAllowlist failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchApprovals({String? status}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/governance/approvals';
      if (status != null && status.isNotEmpty) {
        url += '?status=$status';
      }
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchApprovals failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createApproval(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/approvals';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: createApproval failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> reviewApproval(String id, {required String decision, String? note}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/approvals/$id/review';
      final res = await apiClient.post(url, body: {
        'decision': decision,
        'note': ?note,
      });
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: reviewApproval failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPiiLogs({int page = 1, int limit = 20}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/pii-logs?page=$page&limit=$limit';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchPiiLogs failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchTotpStatus() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/totp/status';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchTotpStatus failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> setupTotp() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/totp/setup';
      final res = await apiClient.post(url, body: {});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: setupTotp failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> verifyTotp(String token) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/totp/verify';
      final res = await apiClient.post(url, body: {'token': token});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: verifyTotp failed: $e');
      rethrow;
    }
  }

  /// [code] is a current authenticator code; the server requires it to turn 2FA off.
  Future<void> disableTotp({String code = ''}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/totp';
      await apiClient.delete(url, body: {'token': code});
    } catch (e) {
      debugPrint('AdminGovernanceRepository: disableTotp failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchProductionChecklist() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/production-checklist';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchProductionChecklist failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchExportLogs() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/export-logs';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchExportLogs failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchDevices() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/devices';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminGovernanceRepository: fetchDevices failed: $e');
      rethrow;
    }
  }

  Future<void> resetAdminTotp(String userId, {required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/governance/totp/$userId/reset';
      await apiClient.post(url, body: {'reason': reason});
    } catch (e) {
      debugPrint('AdminGovernanceRepository: resetAdminTotp failed: $e');
      rethrow;
    }
  }
}
