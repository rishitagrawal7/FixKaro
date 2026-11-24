import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminAppConfigRepository extends AdminBaseRepository {
  AdminAppConfigRepository();
  static AdminAppConfigRepository instance = AdminAppConfigRepository();

  Future<List<Map<String, dynamic>>> fetchAppConfigs() async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/app-configs';
    return fetchResourceList(url);
  }

  Future<Map<String, dynamic>?> fetchAppConfig(String appTarget) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/app-configs/${appTarget.toUpperCase()}';
    final res = await apiClient.get(url);
    final map = unwrapMap(res);
    if (map == null) {
      throw Exception('Invalid response format received from server');
    }
    return map;
  }

  Future<Map<String, dynamic>> saveDraftConfig({
    required String appTarget,
    required Map<String, dynamic> draftConfig,
    required String reason,
  }) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/app-configs/${appTarget.toUpperCase()}/draft';
    return createResource(url, {
      'draftConfig': draftConfig,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> publishConfig({
    required String appTarget,
    required String reason,
  }) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/app-configs/${appTarget.toUpperCase()}/publish';
    return createResource(url, {'reason': reason});
  }

  Future<Map<String, dynamic>> rollbackConfig({
    required String appTarget,
    required int targetVersion,
    required String reason,
  }) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/app-configs/${appTarget.toUpperCase()}/rollback';
    return createResource(url, {
      'targetVersion': targetVersion,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> resetDefaults({
    required String reason,
  }) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/app-configs/reset-defaults';
    return createResource(url, {
      'reason': reason,
    });
  }
}
