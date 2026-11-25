import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminCommunicationsRepository extends AdminBaseRepository {
  Future<List<Map<String, dynamic>>> fetchCampaigns({String? status, String? targetAudience}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/communications/campaigns';
      final params = <String>[];
      if (status != null && status.isNotEmpty) params.add('status=$status');
      if (targetAudience != null && targetAudience.isNotEmpty) params.add('targetAudience=$targetAudience');
      if (params.isNotEmpty) url += '?${params.join('&')}';

      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: fetchCampaigns failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchCampaign(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/campaigns/$id';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: fetchCampaign failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createCampaign(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/campaigns';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: createCampaign failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> sendCampaign(String id, String reason) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/campaigns/$id/send';
      final res = await apiClient.post(url, body: {'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: sendCampaign failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> testSend({
    required String channel,
    required String recipient,
    required String messageBody,
    required String reason,
  }) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/test-send';
      final res = await apiClient.post(url, body: {
        'channel': channel,
        'recipient': recipient,
        'messageBody': messageBody,
        'reason': reason,
      });
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: testSend failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchDeliveryLogs({String? channel, String? status}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/communications/delivery-logs';
      final params = <String>[];
      if (channel != null) params.add('channel=$channel');
      if (status != null) params.add('status=$status');
      if (params.isNotEmpty) url += '?${params.join('&')}';

      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: fetchDeliveryLogs failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchProviders() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/providers';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: fetchProviders failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateProvider(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/providers';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: updateProvider failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchTemplates() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/templates';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: fetchTemplates failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateTemplate(String key, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/templates/$key';
      final res = await apiClient.patch(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: updateTemplate failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> previewTemplate(String key, Map<String, dynamic> variables) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/templates/$key/preview';
      final res = await apiClient.post(url, body: {'variables': variables});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: previewTemplate failed: $e');
      rethrow;
    }
  }

  Future<void> retryDeliveryLog(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/communications/delivery-logs/$id/retry';
      await apiClient.post(url, body: {});
    } catch (e) {
      debugPrint('AdminCommunicationsRepository: retryDeliveryLog failed: $e');
      rethrow;
    }
  }
}
