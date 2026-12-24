import 'package:flutter/foundation.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_config.dart';

class CustomerSupportTicket {
  final String id;
  final String category;
  final String subject;
  final String description;
  final String? bookingId;
  final String status; // 'OPEN', 'IN_PROGRESS', 'RESOLVED'
  final DateTime createdAt;
  final String? resolutionNote;

  const CustomerSupportTicket({
    required this.id,
    required this.category,
    required this.subject,
    required this.description,
    this.bookingId,
    this.status = 'OPEN',
    required this.createdAt,
    this.resolutionNote,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'category': category,
    'subject': subject,
    'description': description,
    'bookingId': bookingId,
    'status': status,
    'createdAt': createdAt.toIso8601String(),
    'resolutionNote': resolutionNote,
  };

  factory CustomerSupportTicket.fromJson(Map<String, dynamic> json) =>
      CustomerSupportTicket(
        id: (json['id'] as String?) ?? '',
        category: (json['category'] as String?) ?? 'GENERAL',
        subject: (json['subject'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        bookingId: json['bookingId'] as String?,
        status: (json['status'] as String?) ?? 'OPEN',
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
            : DateTime.now(),
        resolutionNote: json['resolutionNote'] as String? ?? json['agentNotes'] as String?,
      );
}

class CustomerSupportRepository {
  CustomerSupportRepository._internal();

  static final CustomerSupportRepository instance =
      CustomerSupportRepository._internal();

  final ValueNotifier<List<CustomerSupportTicket>> ticketsNotifier =
      ValueNotifier<List<CustomerSupportTicket>>([]);

  Future<CustomerSupportTicket> createTicket({
    required String category,
    required String subject,
    required String description,
    String? bookingId,
    String? idempotencyKey,
  }) async {
    final res = await ApiClient().post(
      ApiConfig.customerSupportTickets,
      body: {
        'category': category,
        'subject': subject,
        'description': description,
        'bookingId': ?bookingId,
        // A caller that lets the person retry passes its own key, so the server returns the first ticket
        'idempotencyKey': idempotencyKey ?? 'ticket_${DateTime.now().microsecondsSinceEpoch}',
      },
    ) as Map<String, dynamic>;
    final ticket = CustomerSupportTicket.fromJson(res['ticket'] as Map<String, dynamic>);
    ticketsNotifier.value = [ticket, ...ticketsNotifier.value];
    return ticket;
  }

  Future<List<CustomerSupportTicket>> fetchMyTickets({String? status}) async {
    final url = status == null ? ApiConfig.customerSupportTickets : '${ApiConfig.customerSupportTickets}?status=$status';
    try {
      final res = await ApiClient().get(url) as Map<String, dynamic>;
      ticketsNotifier.value = [
        for (final ticket in res['tickets'] as List) CustomerSupportTicket.fromJson(ticket as Map<String, dynamic>),
      ];
    } catch (e) {
      debugPrint('CustomerSupportRepository: fetchMyTickets failed: $e');
    }
    return ticketsNotifier.value;
  }
}
