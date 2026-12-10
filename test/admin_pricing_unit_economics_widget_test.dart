import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_pricing_unit_economics_view.dart';

void main() {
  testWidgets('AdminPricingUnitEconomicsView shows Retry button on fetch error', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdminPricingUnitEconomicsView(),
        ),
      ),
    );

    // Initial pump shows loader
    await tester.pump();

    // After failure completes, verify real error state with Retry button (not empty state)
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Economics Empty'), findsNothing);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
  });
}
