import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_workers_360_view.dart';

void main() {
  group('Batch 4: Workers 360 & Controls Widget Tests', () {
    testWidgets('AdminWorkers360View renders title, search bar, and status chips', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminWorkers360View()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Title
      expect(find.textContaining('Workers 360 Hub'), findsOneWidget);

      // Search hint
      expect(find.textContaining('Search partner by name or phone'), findsOneWidget);

      // Status chips
      expect(find.text('ALL'), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.text('SUSPENDED'), findsOneWidget);
      expect(find.text('BANNED'), findsOneWidget);
    });

    testWidgets('AdminWorkers360View opens App Controls dialog', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminWorkers360View()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      final tuneBtn = find.byIcon(Icons.tune);
      expect(tuneBtn, findsOneWidget);
      await tester.tap(tuneBtn);
      await tester.pump();

      expect(find.textContaining('Worker App Controls'), findsOneWidget);
      expect(find.textContaining('Dispatch Radius'), findsOneWidget);
      expect(find.text('Save Controls'), findsOneWidget);
    });

    testWidgets('AdminWorkers360View handles empty state gracefully without throwing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminWorkers360View()),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });
  });
}
