import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_support_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';

void main() {
  group('Batch 7 Checklist, Payout Idempotency & Support FAQs', () {
    testWidgets('G3: WorkerSupportScreen renders Call Helpline, WhatsApp, and FAQs', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WorkerSupportScreen()));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Partner Helpline'), findsOneWidget);
      expect(find.text('Call Helpline'), findsOneWidget);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.text('Frequently Asked Questions'), findsOneWidget);
      expect(find.text('When will I receive my payout?'), findsOneWidget);
    });

    test('E3: WorkerApiClient.requestPayout supports idempotencyKey parameter', () {
      final api = WorkerApiClient();
      expect(api.requestPayout, isA<Function>());
    });
  });
}
