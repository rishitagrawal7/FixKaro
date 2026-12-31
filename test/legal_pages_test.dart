import 'package:fixkaro_app/core/l10n/cancellation_rules.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/profile/presentation/legal_pages.dart';
import 'package:fixkaro_app/features/profile/presentation/refund_policy_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/real_font.dart';

/// Terms, privacy and refund pages are reachable, marked DRAFT until legal review, and in Hindi.
void main() {
  setUpAll(loadRealFont);

  final sheets = <String, void Function(BuildContext)>{'terms': showTerms, 'privacy': showPrivacyPolicy};
  for (final hindi in [false, true]) {
    final lang = hindi ? FixKaroLocalization.hindi : FixKaroLocalization.english;
    final label = hindi ? 'Hindi' : 'English';

    Future<void> setUp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FixKaroLocalization.instance.currentLanguageNotifier.value = lang;
      addTearDown(() => FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.english);
    }

    for (final MapEntry(key: name, value: open) in sheets.entries) {
      testWidgets('$name page says DRAFT ($label)', (tester) async {
        await setUp(tester);
        await tester.pumpWidget(MaterialApp(
          home: Builder(builder: (context) => Scaffold(body: TextButton(onPressed: () => open(context), child: const Text('open')))),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text(tr('legal_draft_notice')), findsOneWidget);
        expect(find.text(tr('legal_${name}_body', {'cancel_rules': cancellationRules()})), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('refund page says DRAFT ($label)', (tester) async {
      await setUp(tester);
      await tester.pumpWidget(const MaterialApp(home: RefundPolicyScreen()));
      await tester.pump();
      expect(find.text(tr('legal_draft_notice')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
