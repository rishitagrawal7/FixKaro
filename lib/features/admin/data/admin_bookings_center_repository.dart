import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminBookingsCenterRepository extends AdminBaseRepository {
  Future<List<Map<String, dynamic>>> fetchBookings({
    String? status,
    String? area,
    String? search,
    String? workerId,
    String? couponCode,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center?page=$page&limit=$limit';
      if (status != null && status.isNotEmpty) url += '&status=$status';
      if (area != null && area.isNotEmpty) url += '&area=${Uri.encodeComponent(area)}';
      if (search != null && search.isNotEmpty) url += '&search=${Uri.encodeComponent(search)}';
      if (workerId != null && workerId.isNotEmpty) url += '&workerId=$workerId';
      if (couponCode != null && couponCode.isNotEmpty) url += '&couponCode=$couponCode';

      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: fetchBookings failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchBookingDetails(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id';
      final res = await apiClient.get(url);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: fetchBookingDetails failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createOnBehalf(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/create-on-behalf';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: createOnBehalf failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> rescheduleBooking(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/reschedule';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: rescheduleBooking failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> reassignWorker(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/reassign';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: reassignWorker failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> cancelBooking(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/cancel';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: cancelBooking failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> forceStatus(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/force-status';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: forceStatus failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> adjustPrice(String id, Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/price-adjust';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: adjustPrice failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchNotes(String id) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/notes';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: fetchNotes failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> addNote(String id, String note) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/notes';
      final res = await apiClient.post(url, body: {'note': note});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: addNote failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> bulkActions(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/bulk-actions';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: bulkActions failed: $e');
      rethrow;
    }
  }

  /// Fetch active, KYC-approved workers for the reassign picker.
  /// Optional [serviceId] and [pincode] to filter by area/service.
  Future<List<Map<String, dynamic>>> fetchAvailableWorkers({
    String? serviceId,
    String? pincode,
    String? search,
  }) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/workers?verificationStatus=VERIFIED&isActive=true&limit=100';
      if (search != null && search.isNotEmpty) url += '&search=${Uri.encodeComponent(search)}';
      if (pincode != null && pincode.isNotEmpty) url += '&pincode=${Uri.encodeComponent(pincode)}';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: fetchAvailableWorkers failed: $e');
      return [];
    }
  }
}
