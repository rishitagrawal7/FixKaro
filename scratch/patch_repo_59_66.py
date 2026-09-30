import os

repo_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\data\admin_repository.dart"

new_repo_methods = '''
  // Index 59: Contract Management
  Future<List<Map<String, dynamic>>> fetchContracts() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/contracts');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchContracts failed: $e');
    }
    return [];
  }

  Future<bool> createContract({required String title, required String contractType, required String entityName, String? termsSummary, String? documentRef}) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/contracts', body: {
        'title': title,
        'contractType': contractType,
        'entityName': entityName,
        'termsSummary': termsSummary,
        'documentRef': documentRef,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createContract failed: $e');
      return false;
    }
  }

  Future<bool> createContractVersion(String id, {required String termsSummary, String? documentRef}) async {
    try {
      final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/contracts/$id/version', body: {
        'termsSummary': termsSummary,
        'documentRef': documentRef,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createContractVersion failed: $e');
      return false;
    }
  }

  // Index 60: Developer & API Partner Portal
  Future<List<Map<String, dynamic>>> fetchApiApplications() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/developer/applications');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchApiApplications failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> createApiApplication({required String clientName, required String ownerEmail, String? environment, List<String>? scopes, int? rateLimitRpm}) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/developer/applications', body: {
        'clientName': clientName,
        'ownerEmail': ownerEmail,
        'environment': environment,
        'scopes': scopes,
        'rateLimitRpm': rateLimitRpm,
      });
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: createApiApplication failed: $e');
    }
    return null;
  }

  Future<bool> revokeApiKey(String id) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/developer/applications/$id/revoke-key', body: {});
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: revokeApiKey failed: $e');
      return false;
    }
  }

  // Index 61: Accessibility & Localization
  Future<Map<String, dynamic>?> fetchLocalizationDashboard() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/localization/dashboard');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchLocalizationDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchTranslationKeys() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/localization/keys');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTranslationKeys failed: $e');
    }
    return [];
  }

  Future<bool> addOrUpdateTranslationKey({required String key, required String language, required String value}) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/localization/keys', body: {
        'key': key,
        'language': language,
        'value': value,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: addOrUpdateTranslationKey failed: $e');
      return false;
    }
  }

  // Index 62: Referral & Growth Engine
  Future<Map<String, dynamic>?> fetchReferralConfig() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/referrals/program-config');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReferralConfig failed: $e');
    }
    return null;
  }

  Future<bool> updateReferralConfig(Map<String, dynamic> updates) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/referrals/program-config', body: updates);
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateReferralConfig failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchReferralAnalytics() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/referrals/analytics');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReferralAnalytics failed: $e');
    }
    return null;
  }

  // Index 63: AMC & Service Subscriptions
  Future<List<Map<String, dynamic>>> fetchAmcPlans() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/subscriptions/plans');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAmcPlans failed: $e');
    }
    return [];
  }

  Future<bool> createAmcPlan({required String name, required int pricePaise, int? includedVisits, String? benefitsSummary}) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/subscriptions/plans', body: {
        'name': name,
        'pricePaise': pricePaise,
        'includedVisits': includedVisits,
        'benefitsSummary': benefitsSummary,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createAmcPlan failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchAmcSubscriptions() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/subscriptions/customer-records');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAmcSubscriptions failed: $e');
    }
    return [];
  }

  // Index 64: Marketplace Intelligence
  Future<Map<String, dynamic>?> fetchMarketplaceIntelligence() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/marketplace/intelligence');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchMarketplaceIntelligence failed: $e');
    }
    return null;
  }

  // Index 65: Platform Trust & Verification
  Future<Map<String, dynamic>?> fetchTrustDashboard() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/trust/dashboard');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTrustDashboard failed: $e');
    }
    return null;
  }

  // Index 66: Release Governance
  Future<List<Map<String, dynamic>>> fetchReleases() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/releases');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReleases failed: $e');
    }
    return [];
  }

  Future<bool> createReleaseRecord({required String appName, required String version, String? environment, String? notes}) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/releases', body: {
        'appName': appName,
        'version': version,
        'environment': environment,
        'notes': notes,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createReleaseRecord failed: $e');
      return false;
    }
  }

  Future<bool> updateReleaseStatus(String id, {required String status, String? rollbackReference}) async {
    try {
      final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/releases/$id/status', body: {
        'status': status,
        'rollbackReference': rollbackReference,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateReleaseStatus failed: $e');
      return false;
    }
  }
'''

with open(repo_path, 'r', encoding='utf-8') as f:
    content = f.read()

if 'fetchContracts' not in content:
    last_brace_idx = content.rfind('}')
    patched = content[:last_brace_idx] + new_repo_methods + "\n}\n"
    with open(repo_path, 'w', encoding='utf-8') as f:
        f.write(patched)
    print("Successfully patched admin_repository.dart for Index 59-66!")
else:
    print("admin_repository.dart already contains Index 59-66 methods.")
