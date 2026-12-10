import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/customer_web/presentation/widgets/deferred_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Screens downloaded on first use: a spinner while loading, a retry when the download fails.
void main() {
  Widget app(Future<void> Function() load) => MaterialApp(
        home: Scaffold(body: DeferredView(load: load, builder: (_) => const Text('screen ready'))),
      );

  testWidgets('shows a spinner, then the screen', (tester) async {
    Future<void> load() => Future<void>.delayed(const Duration(milliseconds: 50));
    await tester.pumpWidget(app(load));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('screen ready'), findsOneWidget);
  });

  testWidgets('a failed download offers a retry that works', (tester) async {
    var attempts = 0;
    Future<void> load() async {
      attempts++;
      if (attempts == 1) throw Exception('offline');
    }

    await tester.pumpWidget(app(load));
    await tester.pump();
    expect(find.text(tr('err_offline')), findsOneWidget);
    await tester.tap(find.byKey(const Key('deferred_retry')));
    await tester.pump();
    await tester.pump();
    expect(find.text('screen ready'), findsOneWidget);
    expect(attempts, 2);
  });
}
