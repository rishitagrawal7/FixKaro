import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminAnalyticsRepository extends AdminBaseRepository {
  Future<Map<String, dynamic>> fetchDashboardKpis() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/dashboard-kpis';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: fetchDashboardKpis failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchFunnel() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/funnel';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: fetchFunnel failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchCancellationReasons() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/cancellation-reasons';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: fetchCancellationReasons failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchWorkerUtilization() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/worker-utilization';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: fetchWorkerUtilization failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchRepeatRate() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/repeat-rate';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: fetchRepeatRate failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchMarginAnalysis() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/margin-analysis';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: fetchMarginAnalysis failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSavedReports() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/saved-reports';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: fetchSavedReports failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createSavedReport(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/saved-reports';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: createSavedReport failed: $e');
      rethrow;
    }
  }

  Future<void> deleteSavedReport(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/analytics/saved-reports/$id';
      await apiClient.delete(url);
    } catch (e) {
      debugPrint('AdminAnalyticsRepository: deleteSavedReport failed: $e');
      rethrow;
    }
  }
}
