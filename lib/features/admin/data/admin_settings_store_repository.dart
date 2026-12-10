import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminSettingsStoreRepository extends AdminBaseRepository {
  AdminSettingsStoreRepository._internal();
  static final AdminSettingsStoreRepository instance = AdminSettingsStoreRepository._internal();
  factory AdminSettingsStoreRepository() => instance;

  Future<List<Map<String, dynamic>>> fetchSettings({String? namespace}) async {
    var url = '${ApiConfig.baseUrl}/api/v1/admin/settings-store';
    if (namespace != null && namespace.isNotEmpty) {
      url += '?namespace=${Uri.encodeComponent(namespace)}';
    }
    return fetchResourceList(url);
  }

  Future<Map<String, dynamic>?> fetchSetting(String namespace, String key) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/settings-store/$namespace/$key';
      final res = await apiClient.get(url);
      return unwrapMap(res);
    } catch (e) {
      debugPrint('AdminSettingsStoreRepository: fetchSetting failed: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> saveDraft({
    required String namespace,
    required String key,
    required dynamic draftValue,
    String? description,
    required String reason,
  }) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/settings-store/draft';
    return createResource(url, {
      'namespace': namespace,
      'key': key,
      'draftValue': draftValue,
      'description': ?description,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> publishSetting(String id, {required String reason}) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/settings-store/$id/publish';
    return createResource(url, {'reason': reason});
  }

  Future<Map<String, dynamic>> rollbackSetting(String id, {required int targetVersion, required String reason}) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/settings-store/$id/rollback';
    return createResource(url, {
      'targetVersion': targetVersion,
      'reason': reason,
    });
  }

  Future<List<Map<String, dynamic>>> fetchHistory(String id) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/settings-store/$id/history';
    return fetchResourceList(url);
  }
}
