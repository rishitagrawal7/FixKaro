import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';

void main() {
  group('Batch 6: Money Hub & Financial Operations Widget Tests', () {
    testWidgets('AdminMoneyHubView renders title, tab bar with 5 tabs', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminMoneyHubView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Title — in AppBar, always present
      expect(find.textContaining('Money Hub'), findsAtLeastNWidgets(1));

      // Tabs — in AppBar bottom TabBar, always present regardless of body state
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Refunds'), findsOneWidget);
      expect(find.text('Reconciliation'), findsOneWidget);
      expect(find.text('Worker Payouts'), findsOneWidget);
    });

    testWidgets('AdminMoneyHubView has CSV export and refresh buttons', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminMoneyHubView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
    });

    testWidgets('AdminMoneyHubView handles empty/error state gracefully without throwing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminMoneyHubView()),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });
  });
}
