import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/pricing_config_service.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_support_inbox_view.dart';
import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';
import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => PricingEngine.gstBasisPoints = 1800);

  test('the app estimate uses the GST percent the server sends', () {
    for (final (percent, tax) in [(0, 0.0), (18, 90.0)]) {
      PricingConfigService.apply({'gstPercent': percent});
      final price = PricingEngine.calculate(basePrice: 500);
      expect([price.tax, price.totalAmount], [tax, 500 + tax]);
      expect(tr('checkout.taxes_gst_18', {'gst': PricingEngine.gstPercentLabel}), contains('($percent%)'));
    }
    PricingConfigService.apply({'gstPercent': 90});
    expect(PricingEngine.gstBasisPoints, 1800);
  });

  testWidgets('the late fee is announced only when it is charged', (tester) async {
    Future<void> show(Map<String, dynamic> answer) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: LateFeeNotice(key: UniqueKey(), load: () async => answer)),
      ));
      await tester.pumpAndSettle();
    }

    await show({'enabled': false, 'duePaise': 9900, 'feePaise': 9900});
    expect(find.textContaining('₹99'), findsNothing);
    await show({'enabled': true, 'duePaise': 9900, 'feePaise': 9900});
    expect(find.textContaining('earlier booking: ₹99'), findsOneWidget);
    expect(find.textContaining('after the professional sets out costs ₹99'), findsOneWidget);
  });

  testWidgets('the support inbox offers to log a phone complaint', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: AdminSupportInboxView()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('log_complaint_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Log phone/WhatsApp complaint'), findsOneWidget);
    await tester.tap(find.text('Save complaint'));
    await tester.pumpAndSettle();
    expect(find.text('At least 10 characters'), findsOneWidget);
  });
}
