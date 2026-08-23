import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  testWidgets('uses the FixKaro brand theme', (WidgetTester tester) async {
    await tester.pumpWidget(const FixKaroApp());

    expect(find.text('FixKaro'), findsOneWidget);

    final context = tester.element(find.text('FixKaro'));
    final theme = Theme.of(context);

    expect(theme.colorScheme.primary, FixKaroTheme.softFawn);
    expect(theme.colorScheme.surface, isNot(Colors.white));
  });

  testWidgets('filters services by search text', (WidgetTester tester) async {
    await tester.pumpWidget(const FixKaroApp());

    await tester.enterText(find.byType(TextField).first, 'tap');
    await tester.pump();

    expect(find.text('Tap & Pipe Repair'), findsOneWidget);
    expect(find.text('Deep Home Cleaning'), findsNothing);
  });
}
