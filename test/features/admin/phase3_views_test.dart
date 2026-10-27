import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_coupons_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_collection_view.dart';

void main() {
  group('Phase 3 Flutter Presentation Widget Tests', () {
    testWidgets('AdminCouponsView opens create dialog and submits with validation', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdminCouponsView(),
          ),
        ),
      );
      expect(find.byType(AdminCouponsView), findsOneWidget);

      // Open create dialog
      await tester.tap(find.text('Create Coupon'));
      await tester.pumpAndSettle();

      expect(find.text('Create New Promotional Coupon'), findsOneWidget);

      // Tap submit with empty fields -> should trigger inline validation
      await tester.tap(find.byKey(const Key('coupon_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Coupon code is required.'), findsOneWidget);

      // Enter code, value, reason
      await tester.enterText(find.byKey(const Key('coupon_code_field')), 'SUMMER50');
      await tester.enterText(find.byKey(const Key('coupon_value_field')), '5000');
      await tester.enterText(find.byKey(const Key('coupon_reason_field')), 'Summer launch discount');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('coupon_submit_button')));
      await tester.pump();
    });

    testWidgets('AdminCashCollectionView renders correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdminCashCollectionView(),
          ),
        ),
      );
      expect(find.byType(AdminCashCollectionView), findsOneWidget);
    });
  });
}
