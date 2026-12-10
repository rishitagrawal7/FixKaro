import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/data/youpi_payment_repository.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_booking_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// YouPI sandbox UPI is offered only while its admin flag is on; off (or unknown) hides it.
void main() {
  tearDown(() => FeatureFlagService.instance.setForTesting({}));

  Future<void> reachReview(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CustomerWebBookingView(
          key: UniqueKey(),
          service: const PopularService(id: 'fan', name: 'Fan Repair', categoryId: 'electrical', price: 'Starting ₹349', rating: 4.7, duration: '30 mins', description: 'Fan'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr('web.booking.next_choose_address')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('Flat 402')), '7 Morar');
    await tester.enterText(find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('474001')), '474006');
    await tester.enterText(find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').contains('City')), 'Gwalior');
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr('web.booking.next_choose_date_time')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr('web.booking.next_review_summary')));
    await tester.pumpAndSettle();
  }

  testWidgets('hidden when the flag is off or missing', (tester) async {
    FeatureFlagService.instance.setForTesting({});
    await reachReview(tester);
    expect(find.text('UPI'), findsOneWidget);
    expect(find.byKey(const Key('pay_youpi_sandbox')), findsNothing);

    FeatureFlagService.instance.setForTesting({YoupiPaymentRepository.flagKey: false});
    await reachReview(tester);
    expect(find.byKey(const Key('pay_youpi_sandbox')), findsNothing);
  });

  testWidgets('shown when the flag is on', (tester) async {
    FeatureFlagService.instance.setForTesting({YoupiPaymentRepository.flagKey: true});
    await reachReview(tester);
    expect(find.text(tr('web.booking.pay_via')), findsOneWidget);
    expect(find.byKey(const Key('pay_youpi_sandbox')), findsOneWidget);
  });

  test('shows the exact amount, paise included', () {
    expect(const YoupiPaymentOrder(paymentId: 'p', amountPaise: 70707, checkoutUrl: null).amountText, '₹707.07');
    expect(const YoupiPaymentOrder(paymentId: 'p', amountPaise: 35301, checkoutUrl: null).amountText, '₹353.01');
  });
}
