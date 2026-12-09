import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_client.dart';

abstract class AdminBaseRepository {
  static VoidCallback? onSessionExpired;
  final ApiClient apiClient = ApiClient();

  void checkSessionExpiry(Object error) {
    if (error is ApiException && error.statusCode == 401) {
      onSessionExpired?.call();
    }
  }

  /// Standard unwrapping of ApiClient results:
  /// Extracts `List<Map<String, dynamic>>` whether returned directly or as `body['data']`.
  List<Map<String, dynamic>> unwrapList(dynamic res) {
    if (res == null) return [];
    if (res is List) {
      return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    if (res is Map && res['data'] is List) {
      return (res['data'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    }
    return [];
  }

  /// Standard unwrapping of single resource map.
  Map<String, dynamic>? unwrapMap(dynamic res) {
    if (res == null) return null;
    if (res is Map) {
      final inner = res['data'];
      if (inner is Map) {
        return Map<String, dynamic>.from(inner);
      }
      return Map<String, dynamic>.from(res);
    }
    return null;
  }

  /// Alias for unwrapMap that throws if null (for create/update operations).
  Map<String, dynamic> unwrapItem(dynamic res) {
    final m = unwrapMap(res);
    if (m == null) throw Exception('API returned null for expected item');
    return m;
  }

  /// Standard GET with pagination & search params
  Future<List<Map<String, dynamic>>> fetchResourceList(
    String endpointUrl, {
    int page = 1,
    int limit = 20,
    String? search,
    Map<String, dynamic>? filters,
  }) async {
    try {
      final uri = Uri.parse(endpointUrl);
      final queryParams = Map<String, String>.from(uri.queryParameters);
      queryParams['page'] = page.toString();
      queryParams['limit'] = limit.toString();
      if (search != null && search.isNotEmpty) {
        queryParams['search'] = search;
      }
      if (filters != null) {
        filters.forEach((k, v) {
          if (v != null && v.toString().isNotEmpty) {
            queryParams[k] = v.toString();
          }
        });
      }

      final fullUrl = uri.replace(queryParameters: queryParams).toString();
      final res = await apiClient.get(fullUrl);
      return unwrapList(res);
    } catch (e) {
      checkSessionExpiry(e);
      debugPrint('AdminBaseRepository: fetchResourceList failed for $endpointUrl: $e');
      rethrow;
    }
  }

  /// Standard POST create resource
  Future<Map<String, dynamic>> createResource(
    String endpointUrl,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await apiClient.post(endpointUrl, body: body);
      final map = unwrapMap(res);
      if (map != null) return map;
      throw Exception('Invalid server response format');
    } catch (e) {
      checkSessionExpiry(e);
      debugPrint('AdminBaseRepository: createResource failed for $endpointUrl: $e');
      rethrow;
    }
  }

  /// Standard PATCH update resource
  Future<Map<String, dynamic>> updateResource(
    String endpointUrl,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await apiClient.patch(endpointUrl, body: body);
      final map = unwrapMap(res);
      if (map != null) return map;
      throw Exception('Invalid server response format');
    } catch (e) {
      checkSessionExpiry(e);
      debugPrint('AdminBaseRepository: updateResource failed for $endpointUrl: $e');
      rethrow;
    }
  }

  /// Standard POST toggle resource status
  Future<Map<String, dynamic>> toggleResource(
    String endpointUrl, {
    String reason = 'Toggled via Admin console',
  }) async {
    try {
      final res = await apiClient.post(endpointUrl, body: {'reason': reason});
      final map = unwrapMap(res);
      if (map != null) return map;
      return {'success': true};
    } catch (e) {
      debugPrint('AdminBaseRepository: toggleResource failed: $e');
      rethrow;
    }
  }

  /// Standard DELETE soft-delete resource
  Future<void> deleteResource(
    String endpointUrl, {
    required String reason,
  }) async {
    try {
      final uri = Uri.parse(endpointUrl);
      final urlWithReason = uri.replace(queryParameters: {'reason': reason}).toString();
      await apiClient.delete(urlWithReason);
    } catch (e) {
      debugPrint('AdminBaseRepository: deleteResource failed: $e');
      rethrow;
    }
  }
}
