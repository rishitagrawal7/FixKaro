import 'package:fixkaro_app/core/l10n/strings_customer_web.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/data/youpi_payment_repository.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_booking_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// YouPI UPI is offered only while its admin flag is on and the server says it may be used.
void main() {
  const offered = YoupiStatus(available: true, merchantVpa: 'fixkaro@okbank', perBookingCapPaise: 100000, sessionMinutes: 15);
  setUp(() => YoupiPaymentRepository.instance.statusForTesting = offered);
  tearDown(() {
    FeatureFlagService.instance.setForTesting({});
    YoupiPaymentRepository.instance.statusForTesting = null;
  });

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
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
    await reachReview(tester);
    expect(find.text('UPI'), findsOneWidget);
    expect(find.byKey(const Key('pay_youpi_sandbox')), findsNothing);

    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true, YoupiPaymentRepository.flagKey: false});
    await reachReview(tester);
    expect(find.byKey(const Key('pay_youpi_sandbox')), findsNothing);
  });

  testWidgets('shown when the flag is on', (tester) async {
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true, YoupiPaymentRepository.flagKey: true});
    await reachReview(tester);
    expect(find.text(tr('web.booking.pay_via')), findsOneWidget);
    expect(find.byKey(const Key('pay_youpi_sandbox')), findsOneWidget);
  });

  testWidgets('hidden when the server says it is not available, or the bill is above the cap', (tester) async {
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true, YoupiPaymentRepository.flagKey: true});
    YoupiPaymentRepository.instance.statusForTesting = YoupiStatus.unavailable;
    await reachReview(tester);
    expect(find.byKey(const Key('pay_youpi_sandbox')), findsNothing);

    YoupiPaymentRepository.instance.statusForTesting = const YoupiStatus(available: true, merchantVpa: 'fixkaro@okbank', perBookingCapPaise: 100);
    await reachReview(tester);
    expect(find.byKey(const Key('pay_youpi_sandbox')), findsNothing);
  });

  testWidgets('cash stays selected; choosing UPI shows the disclosure in English and Hindi', (tester) async {
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true, YoupiPaymentRepository.flagKey: true});
    await reachReview(tester);
    ChoiceChip chip(String label) => tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label));
    expect(chip(tr('web.booking.pay_on_completion')).selected, isTrue);
    expect(find.byKey(const Key('youpi_disclosure')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('pay_youpi_sandbox')));
    await tester.tap(find.byKey(const Key('pay_youpi_sandbox')));
    await tester.pumpAndSettle();
    final shown = tester.widget<Text>(find.byKey(const Key('youpi_disclosure'))).data!;
    for (final part in ['fixkaro@okbank', '15 minutes', 'not automatic', '₹1000']) {
      expect(shown, contains(part));
    }
  });

  test('the disclosure exists in Hindi with the same facts', () {
    final hindi = customerWebStrings['hi']!['web.booking.youpi_disclosure']!;
    for (final part in ['{vpa}', '{minutes}', '{cap}', 'पैसे वापस']) {
      expect(hindi, contains(part));
    }
  });

  test('shows the exact amount, paise included', () {
    expect(const YoupiPaymentOrder(paymentId: 'p', amountPaise: 70707, checkoutUrl: null).amountText, '₹707.07');
    expect(const YoupiPaymentOrder(paymentId: 'p', amountPaise: 35301, checkoutUrl: null).amountText, '₹353.01');
  });
}
