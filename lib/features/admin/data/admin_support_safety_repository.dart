import 'package:flutter/foundation.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'admin_base_repository.dart';

class AdminSupportSafetyRepository extends AdminBaseRepository {
  Future<List<Map<String, dynamic>>> fetchTickets({String? status, String? priority, String? category, bool? isEscalated, int page = 1}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/tickets';
      final params = <String>[];
      if (status != null && status.isNotEmpty) params.add('status=$status');
      if (priority != null && priority.isNotEmpty) params.add('priority=$priority');
      if (category != null && category.isNotEmpty) params.add('category=$category');
      if (isEscalated != null) params.add('isEscalated=$isEscalated');
      if (page > 1) params.add('page=$page');
      if (params.isNotEmpty) url += '?${params.join('&')}';

      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: fetchTickets failed: $e');
      rethrow;
    }
  }

  Future<void> logComplaint(Map<String, dynamic> complaint) async {
    await apiClient.post('${ApiConfig.baseUrl}/api/v1/admin/support/complaints', body: complaint);
  }

  Future<Map<String, dynamic>> assignTicket(String id, {required String assignedTo, String? assignedToName, required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/tickets/$id/assign';
      final res = await apiClient.post(url, body: {
        'assignedTo': assignedTo,
        if (assignedToName != null) 'assignedToName': assignedToName,
        'reason': reason,
      });
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: assignTicket failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> escalateTicket(String id, {required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/tickets/$id/escalate';
      final res = await apiClient.post(url, body: {'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: escalateTicket failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> resolveTicket(String id, {required String agentNotes, required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/tickets/$id/resolve';
      final res = await apiClient.post(url, body: {'agentNotes': agentNotes, 'reason': reason});
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: resolveTicket failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchCannedReplies({String? category}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/canned-replies';
      if (category != null) url += '?category=$category';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: fetchCannedReplies failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createCannedReply(Map<String, dynamic> data) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/canned-replies';
      final res = await apiClient.post(url, body: data);
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: createCannedReply failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchDisputes() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/disputes';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: fetchDisputes failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> resolveDispute(String id, {required String resolutionNotes, int compensationPaise = 0, required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/disputes/$id/resolve';
      final res = await apiClient.post(url, body: {
        'resolutionNotes': resolutionNotes,
        'compensationPaise': compensationPaise,
        'reason': reason,
      });
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: resolveDispute failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSosIncidents() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/sos-incidents';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: fetchSosIncidents failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> respondSosIncident(String id, {required String status, String? assignedResponder, String? timelineNotes, required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/sos-incidents/$id/respond';
      final res = await apiClient.post(url, body: {
        'status': status,
        // Left out when blank: the server rejects null
        'assignedResponder': ?assignedResponder,
        'timelineNotes': ?timelineNotes,
        'reason': reason,
      });
      return unwrapItem(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: respondSosIncident failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchFraudCases() async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/fraud-cases';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: fetchFraudCases failed: $e');
      rethrow;
    }
  }

  Future<void> fraudCaseAction(String id, {required String status, required String reason}) async {
    await apiClient.post(
      '${ApiConfig.baseUrl}/api/v1/admin/support-safety/fraud-cases/$id/action',
      body: {'status': status, 'reason': reason},
    );
  }

  Future<List<Map<String, dynamic>>> fetchChatMessages({bool flaggedOnly = false}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/chat-moderation';
      if (flaggedOnly) url += '?flaggedOnly=true';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: fetchChatMessages failed: $e');
      rethrow;
    }
  }

  Future<void> bulkAction({required List<String> ticketIds, required String action, String? assignedTo, required String reason}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/tickets/bulk';
      await apiClient.post(url, body: {
        'ticketIds': ticketIds,
        'action': action.toUpperCase(),
        if (assignedTo != null) 'assignedToId': assignedTo,
        'reason': reason,
      });
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: bulkAction failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchReviews({String? status}) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/support-safety/reviews';
      if (status != null) url += '?status=$status';
      final res = await apiClient.get(url);
      return unwrapList(res);
    } catch (e) {
      debugPrint('AdminSupportSafetyRepository: fetchReviews failed: $e');
      rethrow;
    }
  }
}
