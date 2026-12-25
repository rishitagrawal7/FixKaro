import 'dart:convert';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/l10n/strings_customer.dart';
import 'package:fixkaro_app/core/l10n/strings_customer_web.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_payments_payouts_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Review batch 9: the payout retry button, and promises the app cannot keep.
void main() {
  testWidgets('Retry Payout asks to retry, sends PROCESSING and never rejects', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <Object?>[];
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: AdminPaymentsPayoutsView(initialPayments: [], initialPayouts: [
            {'id': 'po1', 'status': 'FAILED', 'amountPaise': 50000},
          ]),
        ),
      ));
      await tester.tap(find.text('Worker Payout Approvals'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry Payout'));
      await tester.pumpAndSettle();

      final dialog = find.byType(AlertDialog);
      expect(find.descendant(of: dialog, matching: find.textContaining('Reject')), findsNothing);
      expect(find.descendant(of: dialog, matching: find.text('Retry this payout? It goes back to Processing so it can be paid again.')), findsOneWidget);

      await tester.tap(find.descendant(of: dialog, matching: find.widgetWithText(ElevatedButton, 'Retry')));
      await tester.pumpAndSettle();
    }, () => MockClient((request) async {
          if (request.method == 'PATCH') sent.add(jsonDecode(request.body));
          return http.Response('{"success":true,"data":[]}', 200, headers: {'content-type': 'application/json'});
        }));
    expect(sent, [
      {'status': 'PROCESSING'}
    ]);
  });

  final customer = [commonStrings, customerStrings, customerWebStrings];

  /// "key: value" for every string in [parts] that matches [banned].
  List<String> matching(List<Map<String, Map<String, String>>> parts, String banned) => [
        for (final part in parts)
          for (final lang in part.values)
            for (final e in lang.entries)
              if (RegExp(banned, caseSensitive: false).hasMatch(e.value)) '${e.key}: ${e.value}',
      ];

  test('an unverified payment says not confirmed yet and not to pay again', () {
    expect(commonStrings['en']!['pay_msg_verify_failed'], allOf(contains('not confirmed yet'), contains('Do not pay again')));
    expect(commonStrings['hi']!['pay_msg_verify_failed'], allOf(contains('अभी पक्का नहीं'), contains('दोबारा पैसे न दें')));
  });

  test('no string claims a police or background check', () {
    expect(matching([...customer, workerStrings], r'police verif|पुलिस वेरि|background.?(check|verif)'), isEmpty);
  });

  test('no string promises a 60-minute service', () {
    expect(matching(customer, r'60.?min|60 मिनट'), isEmpty);
  });

  test('refunds are not called automated and no refund time is promised', () {
    expect(matching(customer, r'automated refund|24.?48|5 ?(–|-) ?7|ऑटोमेटेड रिफ|स्वचालित रिफ'), isEmpty);
    for (final lang in ['en', 'hi']) {
      expect(customerStrings[lang]!['refund_policy.transparent_fair_cancellation_rules_and'],
          isNot(matches(RegExp('automat|ऑटो|स्वचालित|अपने.आप', caseSensitive: false))));
    }
  });

  test('worker referral text promises no bonus or reward', () {
    for (final lang in ['en', 'hi']) {
      for (final key in [
        'worker.referrals.share_your_referral_code',
        'worker.profile.invite_technicians_and_earn',
        'worker.profile.refer_earn_partner_rewards',
      ]) {
        expect(workerStrings[lang]![key], isNot(matches(RegExp('bonus|commission|earn|reward|बोनस|कमीशन|कमाएं|इनाम', caseSensitive: false))), reason: key);
      }
    }
  });

  test('the web cancel question leaves the charge to the notice under it', () {
    for (final lang in ['en', 'hi']) {
      final question = customerWebStrings[lang]!['web.booking_details.are_you_sure_you_want']!;
      expect(question, contains('{bookingId}'));
      expect(question, isNot(matches(RegExp('charge|free|शुल्क|मुफ़्त', caseSensitive: false))));
    }
  });
}
