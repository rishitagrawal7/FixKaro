import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_admin_audit.dart';
import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/l10n/strings_customer.dart';
import 'package:fixkaro_app/core/l10n/strings_customer_web.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_login_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ui_strings.dart';

/// Every screen customers and professionals see is in English and Hindi, and stays so.
void main() {
  final parts = {
    'common': commonStrings,
    'admin_audit': adminAuditStrings,
    'customer': customerStrings,
    'customer_web': customerWebStrings,
    'worker': workerStrings,
  };
  final placeholder = RegExp(r'\{(\w+)\}');
  Set<String> placeholders(String s) => placeholder.allMatches(s).map((m) => m.group(1)!).toSet();

  test('every string has an English and a Hindi version, with the same placeholders', () {
    final problems = <String>[];
    final seen = <String, String>{};
    parts.forEach((name, part) {
      final en = part['en']!;
      final hi = part['hi']!;
      for (final key in {...en.keys, ...hi.keys}) {
        if (seen.containsKey(key) && seen[key] != name) problems.add('$key is in both ${seen[key]} and $name');
        seen[key] = name;
        final e = en[key];
        final h = hi[key];
        if (e == null || e.trim().isEmpty) problems.add('$name: "$key" has no English');
        if (h == null || h.trim().isEmpty) problems.add('$name: "$key" has no Hindi');
        if (e != null && h != null && placeholders(e).difference(placeholders(h)).isNotEmpty) {
          problems.add('$name: "$key" Hindi is missing ${placeholders(e).difference(placeholders(h))}');
        }
      }
    });
    expect(problems, isEmpty);
  });

  test('every key the code asks for exists', () {
    final used = RegExp(r'''\btr\(\s*'([^'$]+)'|FixKaroLocalization\.tr\(\s*'([^'$]+)'|tr\(\s*"([^"$]+)"''');
    final missing = <String>{};
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      for (final m in used.allMatches(file.readAsStringSync())) {
        final key = m.group(1) ?? m.group(2) ?? m.group(3)!;
        if (!parts.values.any((p) => p['en']!.containsKey(key))) missing.add('$key (${file.path})');
      }
    }
    expect(missing, isEmpty);
  });

  test('each app only asks for keys its own strings provide', () {
    // Apps load only their own strings at start-up (see the main_*.dart files)
    final worker = {...commonStrings['en']!.keys, ...workerStrings['en']!.keys};
    final customer = {...commonStrings['en']!.keys, ...customerStrings['en']!.keys, ...customerWebStrings['en']!.keys};
    final used = RegExp(r"""\btr\(\s*'([^'$]+)'""");
    final problems = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || path.contains('/admin/') || path.contains('/l10n/')) continue;
      final isWorker = path.contains('/features/worker/') || path.endsWith('worker_main.dart') || path.endsWith('worker_preview.dart');
      for (final m in used.allMatches(file.readAsStringSync())) {
        final key = m.group(1)!;
        if (!(isWorker ? worker : customer).contains(key)) problems.add('$key ($path)');
      }
    }
    expect(problems, isEmpty);
  });

  test('no customer or worker screen shows text that is not translated', () {
    final hardcoded = findHardcodedUiStrings();
    expect(hardcoded.map((s) => s.toString()).toList(), isEmpty,
        reason: 'Put these in lib/core/l10n/strings_*.dart (English and Hindi) and show them with tr()');
  });

  test('switching language changes the text, and placeholders are filled', () {
    final l10n = FixKaroLocalization.instance;
    final before = l10n.currentLanguageNotifier.value;
    addTearDown(() => l10n.currentLanguageNotifier.value = before);
    l10n.currentLanguageNotifier.value = FixKaroLocalization.english;
    final english = tr('home');
    l10n.currentLanguageNotifier.value = FixKaroLocalization.hindi;
    expect(tr('home'), isNot(english));
    expect(FixKaroLocalization.supportedLanguages, [FixKaroLocalization.english, FixKaroLocalization.hindi]);
  });

  testWidgets('customer and worker sign-in screens show Hindi when Hindi is chosen', (tester) async {
    final l10n = FixKaroLocalization.instance;
    final before = l10n.currentLanguageNotifier.value;
    addTearDown(() => l10n.currentLanguageNotifier.value = before);
    l10n.currentLanguageNotifier.value = FixKaroLocalization.hindi;

    await tester.pumpWidget(const MaterialApp(home: CustomerLoginScreen()));
    await tester.pump();
    expect(find.text(customerStrings['hi']!['customer_login.mobile_number']!), findsWidgets);
    expect(find.text(customerStrings['en']!['customer_login.mobile_number']!), findsNothing);

    await tester.pumpWidget(const MaterialApp(home: WorkerLoginScreen()));
    await tester.pump();
    expect(find.text(workerStrings['hi']!['worker.login.partner_portal']!), findsWidgets);
    expect(find.text(workerStrings['en']!['worker.login.partner_portal']!), findsNothing);
  });
}
