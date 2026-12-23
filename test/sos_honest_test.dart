import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/l10n/strings_customer.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/customer_connectivity_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/widgets/emergency_actions.dart';
import 'package:fixkaro_app/features/booking/presentation/safety_sheet.dart';
import 'package:fixkaro_app/features/worker/presentation/widgets/worker_emergency_sheet.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// SOS in both apps is honest: it dials 112 or support, or shares the location through the phone.
/// It never says an alert was sent or queued, and never promises a call back (TEST_GAP_AUDIT D1/D2).
void main() {
  FixKaroLocalization.addStrings(customerStrings);
  FixKaroLocalization.addStrings(workerStrings);

  // Words that would tell someone in danger that help is coming when it is not
  final falsePromise = RegExp(
    r'alert(ed)? (has been |was )?sent|alert sent|sos sent|notified|alerted|we will call|call you back|help is on the way|queued|operations (team|center)',
    caseSensitive: false,
  );

  String allText(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
      .join(' | ');

  final sheets = <String, Widget Function(EmergencyLauncher launcher, Future<void> Function(String) share, String support)>{
    'customer': (l, s, p) => SafetySheet(bookingId: 'bk-42', launcher: l, share: s, supportPhone: p, locate: () async => 'https://maps.google.com/?q=28.600000,77.200000'),
    'worker': (l, s, p) => WorkerEmergencySheet(bookingRef: 'FK-42', launcher: l, share: s, supportPhone: p, locate: () async => 'https://maps.google.com/?q=28.600000,77.200000'),
  };

  for (final MapEntry(key: app, value: build) in sheets.entries) {
    group('$app SOS', () {
      setUp(() {
        CustomerConnectivityService.instance.isOnlineNotifier.value = true;
        WorkerConnectivityService.instance.isOnlineNotifier.value = true;
      });

      testWidgets('Call 112 and Call support dial the right numbers; no "alert sent" anywhere', (tester) async {
        final opened = <Uri>[];
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: build((u) async {
          opened.add(u);
          return true;
        }, (_) async {}, '+91 80000 00000')),
        ));
        await tester.tap(find.byKey(const Key('sos_call_112')));
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('sos_call_support')));
        await tester.tap(find.byKey(const Key('sos_call_support')));
        await tester.pump();
        expect(opened, [Uri.parse('tel:112'), Uri.parse('tel:+918000000000')], reason: 'spaces removed for every dialer');
        expect(opened.first.toString(), 'tel:112');
        expect(find.byKey(const Key('sos_dial_error')), findsNothing);
        expect(allText(tester), isNot(matches(falsePromise)));
      });

      testWidgets('a dialer that does not open shows the number to dial by hand', (tester) async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: build((_) async => false, (_) async {}, ''))));
        await tester.tap(find.byKey(const Key('sos_call_112')));
        await tester.pump();
        expect(find.byKey(const Key('sos_dial_error')), findsOneWidget);
        expect(tester.widget<SelectableText>(find.byKey(const Key('sos_manual_number'))).data, '112');
      });

      testWidgets('no support number configured: the button says so and is disabled (no made-up number)', (tester) async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: build((_) async => true, (_) async {}, ''))));
        final button = tester.widget<OutlinedButton>(find.byKey(const Key('sos_call_support')));
        expect(button.onPressed, isNull);
        expect(find.text(tr('sos.support_not_set')), findsOneWidget);
      });

      testWidgets('share sends a pre-filled message with the location through the phone (no server)', (tester) async {
        final shared = <String>[];
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: build((_) async => true, (t) async => shared.add(t), ''))));
        await tester.ensureVisible(find.byKey(const Key('sos_share_location')));
        await tester.tap(find.byKey(const Key('sos_share_location')));
        await tester.pumpAndSettle();
        expect(shared.single, contains('https://maps.google.com/?q=28.600000,77.200000'));
        expect(shared.single, contains('112'));
      });

      testWidgets('a failed share says so', (tester) async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: build((_) async => true, (_) async => throw StateError('no share'), ''))));
        await tester.ensureVisible(find.byKey(const Key('sos_share_location')));
        await tester.tap(find.byKey(const Key('sos_share_location')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sos_share_error')), findsOneWidget);
      });

      testWidgets('offline: "No internet: call 112 now", never sent or queued', (tester) async {
        CustomerConnectivityService.instance.isOnlineNotifier.value = false;
        WorkerConnectivityService.instance.isOnlineNotifier.value = false;
        final opened = <Uri>[];
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: build((u) async {
          opened.add(u);
          return true;
        }, (_) async {}, ''))));
        expect(find.byKey(const Key('sos_offline')), findsOneWidget);
        await tester.tap(find.byKey(const Key('sos_call_112')));
        await tester.pump();
        expect(opened.single.toString(), 'tel:112');
        expect(allText(tester), isNot(matches(falsePromise)));
      });
    });
  }

  test('no SOS screen code sends an alert or claims one', () {
    for (final f in [
      'lib/features/worker/presentation/worker_main_navigation.dart',
      'lib/features/worker/presentation/worker_task_details_screen.dart',
      'lib/features/worker/presentation/worker_profile_view.dart',
      'lib/features/booking/presentation/safety_sheet.dart',
    ]) {
      final s = File(f).readAsStringSync();
      expect(s, isNot(contains('triggerSos(')), reason: f);
      expect(s, isNot(contains('/customer/sos')), reason: f);
    }
  });

  test('no English or Hindi string promises an SOS alert or a call back', () {
    for (final lang in ['en', 'hi']) {
      for (final map in [commonStrings, customerStrings, workerStrings]) {
        for (final MapEntry(:key, :value) in (map[lang] ?? const <String, String>{}).entries) {
          if (!key.contains('sos') && !key.startsWith('safety')) continue;
          expect(value, isNot(matches(falsePromise)), reason: '$lang $key');
        }
      }
    }
  });
}
