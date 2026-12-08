import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/customer_web/data/support_repository.dart';
import 'package:fixkaro_app/core/network/api_client.dart';

import 'support/fake_server.dart';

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

  group('CustomerSupportRepository', () {
    const ticket = {
      'id': 'TKT-1', 'category': 'QUALITY', 'subject': 'Leak', 'description': 'Still leaking', 'status': 'OPEN',
      'createdAt': '2026-12-08T10:00:00.000Z',
    };
    final repo = CustomerSupportRepository.instance;

    test('a ticket is shown once the server has it', () => withServer({
          '/support/tickets': {'ticket': ticket},
        }, () async {
          final created = await repo.createTicket(category: 'QUALITY', subject: 'Leak', description: 'Still leaking');
          expect(created.id, 'TKT-1');
          expect(repo.ticketsNotifier.value.first.id, 'TKT-1');
        }));

    test('lists the tickets on the server', () => withServer({
          '/support/tickets': {'tickets': [ticket], 'total': 1},
        }, () async {
          expect((await repo.fetchMyTickets()).single.subject, 'Leak');
        }));

    test('a ticket that was not sent is an error, not a success', () => withServer({}, () async {
          await expectLater(
            repo.createTicket(category: 'QUALITY', subject: 'Leak', description: 'x'),
            throwsA(isA<ApiException>()),
          );
        }));
  });
}
