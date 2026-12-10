import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminCatalogRepository extends AdminBaseRepository {
  // Categories
  Future<List<Map<String, dynamic>>> fetchCategories() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/categories';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: fetchCategories failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createCategory(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/categories';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: createCategory failed: $e');
      rethrow;
    }
  }

  // Services
  Future<List<Map<String, dynamic>>> fetchServices({String? categoryId, String? search}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/services';
      final params = <String>[];
      if (categoryId != null && categoryId.isNotEmpty) params.add('categoryId=$categoryId');
      if (search != null && search.isNotEmpty) params.add('search=${Uri.encodeComponent(search)}');
      if (params.isNotEmpty) url += '?${params.join('&')}';

      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: fetchServices failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createService(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/services';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: createService failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateService(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/services/$id';
      final res = await apiClient.patch(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: updateService failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPriceHistory(String serviceId) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/services/$serviceId/price-history';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: fetchPriceHistory failed: $e');
      rethrow;
    }
  }

  // Add-ons
  Future<List<Map<String, dynamic>>> fetchAddons({String? serviceId}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/addons';
      if (serviceId != null && serviceId.isNotEmpty) url += '?serviceId=$serviceId';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: fetchAddons failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createAddon(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/addons';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: createAddon failed: $e');
      rethrow;
    }
  }

  // Area Prices
  Future<List<Map<String, dynamic>>> fetchAreaPrices({String? serviceId, String? pincode}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/area-prices';
      final params = <String>[];
      if (serviceId != null) params.add('serviceId=$serviceId');
      if (pincode != null) params.add('pincode=$pincode');
      if (params.isNotEmpty) url += '?${params.join('&')}';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: fetchAreaPrices failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> setAreaPrice(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/area-prices';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: setAreaPrice failed: $e');
      rethrow;
    }
  }

  // Surge Rules
  Future<List<Map<String, dynamic>>> fetchSurgeRules() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/pricing/surge-rules';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: fetchSurgeRules failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createSurgeRule(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/pricing/surge-rules';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: createSurgeRule failed: $e');
      rethrow;
    }
  }

  // Slots & Blackout Dates
  Future<List<Map<String, dynamic>>> fetchSlots() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/slots';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: fetchSlots failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchBlackoutDates() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/catalog/blackout-dates';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: fetchBlackoutDates failed: $e');
      rethrow;
    }
  }

  // Customer Price Quote Preview
  Future<Map<String, dynamic>> calculatePriceQuote(Map<String, dynamic> payload) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/pricing/quote';
      final res = await apiClient.post(url, body: payload);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminCatalogRepository: calculatePriceQuote failed: $e');
      rethrow;
    }
  }
}
