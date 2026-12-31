import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminBookingsCenterRepository extends AdminBaseRepository {
  static AdminBookingsCenterRepository instance = AdminBookingsCenterRepository();

  Future<List<Map<String, dynamic>>> fetchBookings({
    String? status,
    String? area,
    String? search,
    String? workerId,
    String? couponCode,
    String? paymentMode,
    String? source,
    String? slaState,
    bool hideTest = true,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center?page=$page&limit=$limit&hideTest=$hideTest';
      if (status != null && status.isNotEmpty) url += '&status=$status';
      if (area != null && area.isNotEmpty) url += '&area=${Uri.encodeComponent(area)}';
      if (search != null && search.isNotEmpty) url += '&search=${Uri.encodeComponent(search)}';
      if (workerId != null && workerId.isNotEmpty) url += '&workerId=$workerId';
      if (couponCode != null && couponCode.isNotEmpty) url += '&couponCode=$couponCode';
      if (paymentMode != null && paymentMode.isNotEmpty) url += '&paymentMode=$paymentMode';
      if (source != null && source.isNotEmpty) url += '&source=$source';
      if (slaState != null && slaState.isNotEmpty) url += '&slaState=$slaState';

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

  /// Cancels that got no answer, by booking id, with the refund each one expected. Kept here, not in
  /// the dialog, so that a retry can finish the job even after the dialog or screen was closed.
  final Map<String, int> unansweredCancels = {};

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

  /// Credits the worker on [bookingId]. Over the founder limit the reply says `pendingApproval`;
  /// a refusal throws with the server's reason.
  Future<Map<String, dynamic>> creditWorkerCompensation({
    required String bookingId,
    required String workerId,
    required int amountPaise,
    required String reason,
  }) async {
    final res = await apiClient.post(ApiConfig.adminFinancialAdjustments, body: {
      'bookingId': bookingId,
      'workerId': workerId,
      'type': 'WORKER_EARNING_ADJUSTMENT',
      'amountPaise': amountPaise,
      'reason': reason,
      // One cancellation pays one compensation
      'idempotencyKey': 'comp:$bookingId',
    });
    return unwrapItem(res);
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

  /// Top 50 capable workers; [search] (name or phone) is matched by the server so a
  /// worker ranked below them can still be found.
  Future<List<Map<String, dynamic>>> fetchEligibleWorkers(String bookingId, {String? search}) async {
    try {
      final q = search?.trim() ?? '';
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/eligible-workers/$bookingId'
          '${q.isEmpty ? '' : '?search=${Uri.encodeQueryComponent(q)}'}';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminBookingsCenterRepository: fetchEligibleWorkers failed: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchPresets() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/presets';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>> savePreset(String name, Map<String, dynamic> filters) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/presets';
    final res = await apiClient.post(url, body: {'name': name, 'filters': filters});
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> redoBooking(String id, String reason) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/redo';
    final res = await apiClient.post(url, body: {'reason': reason});
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> escalateBooking(String id, String reason) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/escalate';
    final res = await apiClient.post(url, body: {'reason': reason});
    return unwrapItem(res);
  }

  Future<Map<String, dynamic>> markPaid(String id, String reason, String idempotencyKey) async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/$id/mark-paid';
    final res = await apiClient.post(url, body: {'reason': reason, 'idempotencyKey': idempotencyKey});
    return unwrapItem(res);
  }

  Future<String> exportCsv() async {
    final url = '${ApiConfig.baseUrl}/api/v1/admin/bookings-center/export';
    final res = await apiClient.get(url);
    if (res is! String) throw Exception('The server did not send a file');
    return res;
  }
}
