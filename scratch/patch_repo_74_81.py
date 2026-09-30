import os

repo_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\data\admin_repository.dart"

new_repo_methods = '''
  // Steps 74-81 Admin Features
  Future<List<Map<String, dynamic>>> fetchUnifiedOpsQueue() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/operations/queue/unified');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchUnifiedOpsQueue failed: $e');
    }
    return [];
  }

  Future<bool> createBookingDispute(String bookingId, {required String reason, List<String>? evidence}) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/bookings/$bookingId/disputes/create', body: {
        'reason': reason,
        'evidence': evidence ?? [],
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createBookingDispute failed: $e');
      return false;
    }
  }

  Future<bool> addBookingInternalNote(String bookingId, {required String content}) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/bookings/$bookingId/notes', body: {
        'content': content,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: addBookingInternalNote failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchWorkerPerformanceAnalytics(String workerId) async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/workers/$workerId/analytics-deep');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWorkerPerformanceAnalytics failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchWorkerDocuments(String workerId) async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/workers/$workerId/documents-mgmt');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWorkerDocuments failed: $e');
    }
    return [];
  }

  Future<bool> updateWorkerDocumentStatus(String docId, {required String status, String? rejectionReason}) async {
    try {
      final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/workers/documents/$docId/status', body: {
        'status': status,
        'rejectionReason': rejectionReason,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateWorkerDocumentStatus failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchAdvancedCatalog() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/catalog/advanced-ops');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdvancedCatalog failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchServiceMediaAssets(String serviceId) async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId/media-assets');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServiceMediaAssets failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchFinanceReconciliation() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/finance/reconciliation-audit');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchFinanceReconciliation failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchOfferCampaigns() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/offers/campaigns-ops');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchOfferCampaigns failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchKycOpsDashboard() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/kyc/ops-dashboard');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchKycOpsDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchAdvancedKpiDashboard() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/kpis/operational-dashboard');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdvancedKpiDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchSecurityEventsMonitor() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/security/events-monitor');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSecurityEventsMonitor failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchNotificationTemplates() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/notifications/templates-mgmt');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchNotificationTemplates failed: $e');
    }
    return [];
  }
'''

with open(repo_path, 'r', encoding='utf-8') as f:
    content = f.read()

if 'fetchUnifiedOpsQueue' not in content:
    last_brace_idx = content.rfind('}')
    patched = content[:last_brace_idx] + new_repo_methods + "\n}\n"
    with open(repo_path, 'w', encoding='utf-8') as f:
        f.write(patched)
    print("Successfully patched admin_repository.dart!")
else:
    print("admin_repository.dart already patched.")
