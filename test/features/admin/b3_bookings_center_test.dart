import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';

void main() {
  group('Batch 3: Bookings Command Center Widget Tests', () {
    testWidgets('AdminBookingsCenterView renders title, search bar, and status chips', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminBookingsCenterView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Title
      expect(find.textContaining('Bookings Command Center'), findsOneWidget);

      // Search hint
      expect(find.textContaining('Search ref / customer'), findsOneWidget);

      // Status filter dropdown
      expect(find.text('Status: ALL'), findsOneWidget);
      await tester.tap(find.text('Status: ALL'));
      await tester.pumpAndSettle();
      expect(find.text('Status: CREATED'), findsOneWidget);
      expect(find.text('Status: ASSIGNED'), findsOneWidget);
      expect(find.text('Status: COMPLETED'), findsOneWidget);
    });

    testWidgets('AdminBookingsCenterView handles empty state or error gracefully without crashing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminBookingsCenterView()),
      );
      await tester.pump(const Duration(seconds: 1));

      // Ensure no unhandled exception
      expect(tester.takeException(), isNull);
    });
  });
}
