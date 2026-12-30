import 'dart:io';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/widgets/friendly_error.dart';
import 'package:fixkaro_app/core/widgets/offline_host.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// `$phone`, `${user.address}`, ... inside a log line.
final _personal = RegExp(
    r'\$\{?[\w.?!]*(phone|mobile|address|token|otp|pin\b|password|email|fullName|latitude|longitude|upi|accountNumber)',
    caseSensitive: false);
final _log = RegExp(r'\b(debugPrint|print|developer\.log|log)\s*\(.*');

void main() {
  test('no log line in lib/ puts a person\'s details or a token into its text', () {
    final found = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final call = _log.firstMatch(lines[i]);
        if (call == null) continue;
        if (RegExp(r'^\s*//').hasMatch(lines[i])) continue;
        // A call that wraps runs to its semicolon
        var text = call.group(0)!;
        for (var j = i + 1; !text.trimRight().endsWith(';') && j < lines.length && j < i + 5; j++) {
          text += lines[j];
        }
        if (_personal.hasMatch(text)) found.add('${file.path}:${i + 1}: ${text.trim()}');
      }
    }
    expect(found, isEmpty);
  });

  testWidgets('a screen that fails to build shows a way back, not the error', (tester) async {
    final before = ErrorWidget.builder;
    FriendlyErrorView.install();
    await tester.pumpWidget(const MaterialApp(home: Text('home')));
    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(
        builder: (_) => Builder(builder: (_) => throw StateError('phone 9876543210'))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isStateError);

    expect(find.text(tr('error.screen_title')), findsOneWidget);
    expect(find.textContaining('9876543210'), findsNothing);
    await tester.tap(find.byKey(const Key('friendly_error_back')));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    ErrorWidget.builder = before;
  });

  testWidgets('the offline banner comes and goes with the connection', (tester) async {
    final online = ValueNotifier<bool>(true);
    await tester.pumpWidget(MaterialApp(home: OfflineHost(isOnline: online, child: const Text('screen'))));
    expect(find.text(tr('app.offline_banner')), findsNothing);
    online.value = false;
    await tester.pump();
    expect(find.text(tr('app.offline_banner')), findsOneWidget);
    expect(find.text('screen'), findsOneWidget);
  });

  testWidgets('the shared screens fit a 360 dp phone at text size 1.3', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
        child: OfflineHost(isOnline: ValueNotifier<bool>(false), child: child!),
      ),
      home: const Scaffold(body: FriendlyErrorView()),
    ));
    expect(tester.takeException(), isNull);
  });
}
