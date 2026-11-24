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
      expect(find.textContaining('Search reference or customer'), findsOneWidget);

      // Status choice chips
      expect(find.text('ALL'), findsOneWidget);
      expect(find.text('CREATED'), findsOneWidget);
      expect(find.text('ASSIGNED'), findsOneWidget);
      expect(find.text('COMPLETED'), findsOneWidget);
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
