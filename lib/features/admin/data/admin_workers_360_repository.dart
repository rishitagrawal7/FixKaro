import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminWorkers360Repository extends AdminBaseRepository {
  static AdminWorkers360Repository instance = AdminWorkers360Repository();

  Future<List<Map<String, dynamic>>> fetchWorkers({
    String? search,
    String? accountStatus,
    String? tier,
    bool? cashOverLimit,
    bool hideTest = true,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360?page=$page&limit=$limit&hideTest=$hideTest';
      if (search != null && search.isNotEmpty) url += '&search=${Uri.encodeComponent(search)}';
      if (accountStatus != null && accountStatus.isNotEmpty) url += '&accountStatus=$accountStatus';
      if (tier != null && tier.isNotEmpty) url += '&tier=$tier';
      if (cashOverLimit == true) url += '&cashOverLimit=true';

      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: fetchWorkers failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchWorker360(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$id';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: fetchWorker360 failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateProfile(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$id';
      final res = await apiClient.patch(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: updateProfile failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateStatus(String id, String accountStatus, String reason) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$id/status';
      final res = await apiClient.post(url, body: {'accountStatus': accountStatus, 'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: updateStatus failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> reviewKyc(String workerId, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$workerId/kyc/review';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: reviewKyc failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPenaltiesBonuses(String workerId) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$workerId/penalties-bonuses';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: fetchPenaltiesBonuses failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> addPenaltyBonus(String workerId, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$workerId/penalties-bonuses';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: addPenaltyBonus failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchAppControls() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/app-controls';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: fetchAppControls failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateAppControls(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/app-controls';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminWorkers360Repository: updateAppControls failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> revealPii(String id, String reason) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$id/reveal-pii';
    final res = await apiClient.post(url, body: {'reason': reason});
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> fetchOnboardingFunnel() async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/onboarding-funnel';
    final res = await apiClient.get(url);
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> fetchLeaderboard() async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/leaderboard';
    final res = await apiClient.get(url);
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> setPayoutHold(String id, bool hold, String reason) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$id/payout-hold';
    final res = await apiClient.post(url, body: {'hold': hold, 'reason': reason});
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> forceLogout(String id, String reason) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$id/force-logout';
    final res = await apiClient.post(url, body: {'reason': reason});
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> resetDevice(String id, String reason) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$id/reset-device';
    final res = await apiClient.post(url, body: {'reason': reason});
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> nudgeWorker(String id) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/$id/nudge';
    final res = await apiClient.post(url, body: {});
    return unwrapItem(res);
  }

  Future<String> exportCsv() async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/workers-360/export';
    final res = await apiClient.get(url);
    return res.toString();
  }
}
