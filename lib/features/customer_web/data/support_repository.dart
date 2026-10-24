import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_config.dart';
import '../../profile/data/notification_repository.dart';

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
  CustomerSupportRepository._internal() {
    _loadFromStorage();
  }

  static final CustomerSupportRepository instance =
      CustomerSupportRepository._internal();

  static const String _storageKey = 'customer_support_tickets_v1';

  final ValueNotifier<List<CustomerSupportTicket>> ticketsNotifier =
      ValueNotifier<List<CustomerSupportTicket>>([]);

  void _loadFromStorage() {
    try {
      final raw = FixKaroStorageService.instance.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
        ticketsNotifier.value = decoded
            .map((e) => CustomerSupportTicket.fromJson(e as Map<String, dynamic>))
            .toList();
      } else {
        // Seed default initial ticket for sample customer guidance
        ticketsNotifier.value = [
          CustomerSupportTicket(
            id: 'TKT-10824',
            category: 'Quality & Warranty',
            subject: 'FixKaro 30-Day Service Guarantee Registered',
            description: 'Comprehensive warranty protection activated for all your completed home repairs.',
            status: 'RESOLVED',
            createdAt: DateTime.now().subtract(const Duration(days: 2)),
            resolutionNote: 'Warranty active across electrical, plumbing, carpentry, and AC service categories.',
          ),
        ];
      }
    } catch (_) {
      ticketsNotifier.value = [];
    }
  }

  Future<void> _saveToStorage() async {
    try {
      final encoded = jsonEncode(
        ticketsNotifier.value.map((t) => t.toJson()).toList(),
      );
      await FixKaroStorageService.instance.setString(_storageKey, encoded);
    } catch (_) {}
  }

  Future<CustomerSupportTicket> createTicket({
    required String category,
    required String subject,
    required String description,
    String? bookingId,
  }) async {
    // Try backend API first
    try {
      final idempotencyKey = 'ticket_${DateTime.now().millisecondsSinceEpoch}';
      final res = await ApiClient.instance.post(
        ApiConfig.customerSupportTickets,
        body: {
          'category': category,
          'subject': subject,
          'description': description,
          if (bookingId != null) 'bookingId': bookingId, // ignore: use_null_aware_elements
          'idempotencyKey': idempotencyKey,
        },
      );
      if (res != null) {
        Map<String, dynamic> data = {};
        if (res is Map<String, dynamic>) {
          data = res['data'] is Map<String, dynamic> ? res['data'] as Map<String, dynamic> : res;
        } else if (res is String) {
          final decoded = jsonDecode(res) as Map<String, dynamic>;
          data = decoded['data'] is Map<String, dynamic> ? decoded['data'] as Map<String, dynamic> : decoded;
        }
        final ticketJson = (data['ticket'] is Map<String, dynamic>) ? data['ticket'] as Map<String, dynamic> : data;
        if (ticketJson.isNotEmpty && ticketJson['id'] != null) {
          final ticket = CustomerSupportTicket.fromJson({
            ...ticketJson,
            'createdAt': ticketJson['createdAt'] ?? ticketJson['created_at'],
            'resolutionNote': ticketJson['agentNotes'] ?? ticketJson['resolutionNote'],
          });
          // Update local cache
          final current = List<CustomerSupportTicket>.from(ticketsNotifier.value);
          current.insert(0, ticket);
          ticketsNotifier.value = current;
          await _saveToStorage();
          NotificationRepository.instance.addNotification(
            title: 'Support Ticket Created',
            body: 'Ticket for "${ticket.subject}" received. Our team will respond shortly.',
            type: 'support',
          );
          return ticket;
        }
      }
    } catch (_) {
      // Fall through to local fallback
    }

    // Local fallback (offline / auth not available)
    final ticket = CustomerSupportTicket(
      id: 'TKT-${DateTime.now().millisecondsSinceEpoch % 1000000}',
      category: category,
      subject: subject,
      description: description,
      bookingId: bookingId,
      status: 'OPEN',
      createdAt: DateTime.now(),
    );
    final current = List<CustomerSupportTicket>.from(ticketsNotifier.value);
    current.insert(0, ticket);
    ticketsNotifier.value = current;
    await _saveToStorage();
    NotificationRepository.instance.addNotification(
      title: 'Support Ticket #${ticket.id} Created',
      body: 'Your support ticket for "${ticket.subject}" has been received.',
      type: 'support',
    );
    return ticket;
  }

  Future<List<CustomerSupportTicket>> fetchMyTickets({String? status}) async {
    try {
      final uri = status != null
          ? '${ApiConfig.customerSupportTickets}?status=$status'
          : ApiConfig.customerSupportTickets;
      final res = await ApiClient.instance.get(uri);
      if (res != null) {
        Map<String, dynamic> data = {};
        if (res is Map<String, dynamic>) {
          data = res['data'] is Map<String, dynamic> ? res['data'] as Map<String, dynamic> : res;
        } else if (res is String) {
          final decoded = jsonDecode(res) as Map<String, dynamic>;
          data = decoded['data'] is Map<String, dynamic> ? decoded['data'] as Map<String, dynamic> : decoded;
        }
        final ticketsList = data['tickets'] as List<dynamic>?;
        if (ticketsList != null) {
          final tickets = ticketsList
              .map((e) => CustomerSupportTicket.fromJson({
                    ...(e as Map<String, dynamic>),
                    'createdAt': e['createdAt'] ?? e['created_at'],
                    'resolutionNote': e['agentNotes'] ?? e['resolutionNote'],
                  }))
              .toList();
          ticketsNotifier.value = tickets;
          await _saveToStorage();
          return tickets;
        }
      }
    } catch (_) {}
    return ticketsNotifier.value;
  }
}
