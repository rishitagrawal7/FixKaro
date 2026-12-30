import 'package:fixkaro_app/core/l10n/cancellation_rules.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';
import 'package:fixkaro_app/features/profile/presentation/legal_pages.dart';
import 'package:fixkaro_app/features/profile/presentation/refund_policy_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every screen that states the cancellation rule reads the same server-enforced wording.
void main() {
  BookingModel booking(String status, String paymentStatus) => BookingModel.fromJson({
        'id': 'b1',
        'status': status,
        'paymentStatus': paymentStatus,
        'totalPrice': 500,
        'cancellationFeePaise': 9900,
      });

  test('on the way and not paid: the charge follows the server switch', () {
    final cash = booking('WORKER_EN_ROUTE', 'Pending');
    expect(cash.cancellationNoticeFor(cashFeeCharged: true), tr('cancel_notice_cash_fee', {'fee': '99.00'}));
    expect(cash.cancellationNoticeFor(cashFeeCharged: false), tr('cancel_notice_free'));
    expect(cash.cancellationNotice, tr('cancel_notice_unknown'));
    expect(booking('CONFIRMED', 'Pending').cancellationNotice, tr('cancel_notice_free'));
  });

  testWidgets('the cancel dialog asks the server before naming a charge', (tester) async {
    for (final (answer, expected) in [
      ({'enabled': true}, tr('cancel_notice_cash_fee', {'fee': '99.00'})),
      ({'enabled': false}, tr('cancel_notice_free')),
      (null, tr('cancel_notice_unknown')),
    ]) {
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: CancellationNoticeText(booking: booking('WORKER_EN_ROUTE', 'Pending'), load: () async => answer),
      ));
      await tester.pumpAndSettle();
      expect(find.text(expected), findsOneWidget);
    }
  });

  testWidgets('Terms show the shared rule', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => showTerms(context), child: const Text('open')))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining(cancellationRules()), findsOneWidget);
    expect(find.textContaining('{cancel_rules}'), findsNothing);
  });

  testWidgets('policy screen and booking screen show the shared rule', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final screen in [
      const RefundPolicyScreen(),
      Scaffold(body: LateFeeNotice(load: () async => null)),
    ]) {
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: screen));
      await tester.pumpAndSettle();
      for (final key in ['cancel_rule.free', 'cancel_rule.on_the_way', 'cancel_rule.arrived']) {
        expect(find.text(tr(key)), findsOneWidget, reason: key);
      }
    }
  });
}
