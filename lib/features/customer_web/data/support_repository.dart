import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../../core/services/storage_service.dart';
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
        id: json['id'] as String,
        category: json['category'] as String,
        subject: json['subject'] as String,
        description: json['description'] as String,
        bookingId: json['bookingId'] as String?,
        status: (json['status'] as String?) ?? 'OPEN',
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
            : DateTime.now(),
        resolutionNote: json['resolutionNote'] as String?,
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

    // Trigger real customer notification
    NotificationRepository.instance.addNotification(
      title: 'Support Ticket #${ticket.id} Created',
      body:
          'Your support ticket for "${ticket.subject}" has been received. Our resolution desk will reply shortly.',
      type: 'support',
    );

    return ticket;
  }
}
