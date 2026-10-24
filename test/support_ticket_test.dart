import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/customer_web/data/support_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CustomerSupportTicket model tests', () {
    test('toJson and fromJson correctly round-trip', () {
      final now = DateTime.now();
      final ticket = CustomerSupportTicket(
        id: 'TKT-TEST-001',
        category: 'BILLING',
        subject: 'Overcharged fee',
        description: 'Need invoice correction',
        bookingId: 'bk-12345',
        status: 'OPEN',
        createdAt: now,
        resolutionNote: 'Checking with billing team',
      );

      final json = ticket.toJson();
      expect(json['id'], 'TKT-TEST-001');
      expect(json['category'], 'BILLING');
      expect(json['subject'], 'Overcharged fee');
      expect(json['description'], 'Need invoice correction');
      expect(json['bookingId'], 'bk-12345');
      expect(json['status'], 'OPEN');
      expect(json['resolutionNote'], 'Checking with billing team');

      final reconstructed = CustomerSupportTicket.fromJson(json);
      expect(reconstructed.id, ticket.id);
      expect(reconstructed.category, ticket.category);
      expect(reconstructed.subject, ticket.subject);
      expect(reconstructed.description, ticket.description);
      expect(reconstructed.bookingId, ticket.bookingId);
      expect(reconstructed.status, ticket.status);
      expect(reconstructed.resolutionNote, ticket.resolutionNote);
    });

    test('fromJson handles snake_case agentNotes fallback', () {
      final json = {
        'id': 'TKT-999',
        'category': 'TECHNICAL',
        'subject': 'App crashed',
        'description': 'Details',
        'status': 'RESOLVED',
        'agentNotes': 'Resolved via hotfix',
        'created_at': DateTime.now().toIso8601String(),
      };

      final ticket = CustomerSupportTicket.fromJson(json);
      expect(ticket.id, 'TKT-999');
      expect(ticket.category, 'TECHNICAL');
      expect(ticket.resolutionNote, 'Resolved via hotfix');
    });
  });

  group('CustomerSupportRepository tests', () {
    test('createTicket creates ticket with fallback and notifies listeners', () async {
      final repo = CustomerSupportRepository.instance;
      final initialCount = repo.ticketsNotifier.value.length;

      final ticket = await repo.createTicket(
        category: 'Quality & Warranty',
        subject: 'Plumbing leak after service',
        description: 'Water tap leaking 2 days after installation',
        bookingId: 'bk-test-888',
      );

      expect(ticket.id.isNotEmpty, true);
      expect(ticket.category, 'Quality & Warranty');
      expect(ticket.subject, 'Plumbing leak after service');
      expect(ticket.description, 'Water tap leaking 2 days after installation');
      expect(ticket.bookingId, 'bk-test-888');
      expect(ticket.status, 'OPEN');

      expect(repo.ticketsNotifier.value.length, initialCount + 1);
      expect(repo.ticketsNotifier.value.first.id, ticket.id);
    });

    test('fetchMyTickets returns cached/stored tickets on fallback', () async {
      final repo = CustomerSupportRepository.instance;
      final tickets = await repo.fetchMyTickets();
      expect(tickets.isNotEmpty, true);
    });
  });
}
