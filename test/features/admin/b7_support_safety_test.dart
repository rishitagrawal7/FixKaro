import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_support_safety_view.dart';

void main() {
  group('Batch 7: Support & Safety Operations Widget Tests', () {
    testWidgets('AdminSupportSafetyView renders title, tab bar with 5 tabs', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminSupportSafetyView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Title
      expect(find.textContaining('Support, Safety'), findsOneWidget);

      // Tabs
      expect(find.text('Tickets & SLA'), findsOneWidget);
      expect(find.text('SOS Emergencies'), findsOneWidget);
      expect(find.text('Disputes & Claims'), findsOneWidget);
      expect(find.text('Fraud & Abuse'), findsOneWidget);
      expect(find.text('Content Moderation'), findsOneWidget);
    });

    testWidgets('AdminSupportSafetyView has CSV export and refresh buttons', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminSupportSafetyView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
    });

    testWidgets('AdminSupportSafetyView handles empty/error state gracefully without throwing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminSupportSafetyView()),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });
  });
}
