import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_360_view.dart';

void main() {
  group('Batch 5: Customers 360 & DPDP Widget Tests', () {
    testWidgets('AdminCustomers360View renders title, search bar, and segment chips', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminCustomers360View()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Title
      expect(find.textContaining('Customers 360 Hub'), findsOneWidget);

      // Search hint
      expect(find.textContaining('Search customer by name or phone'), findsOneWidget);

      // Segment chips
      expect(find.text('ALL'), findsOneWidget);
      expect(find.text('VIP'), findsOneWidget);
      expect(find.text('HIGH_VALUE'), findsOneWidget);
    });

    testWidgets('AdminCustomers360View renders block status filter chips', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminCustomers360View()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('All'), findsWidgets);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Blocked'), findsOneWidget);
    });

    testWidgets('AdminCustomers360View handles empty/error state gracefully without throwing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminCustomers360View()),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });

    testWidgets('AdminCustomers360View has CSV export button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminCustomers360View()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
    });
  });
}
