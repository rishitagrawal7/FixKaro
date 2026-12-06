import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _MidAwaitActionPage extends StatefulWidget {
  const _MidAwaitActionPage({required this.pendingAction});

  final Future<void> Function() pendingAction;

  @override
  State<_MidAwaitActionPage> createState() => _MidAwaitActionPageState();
}

class _MidAwaitActionPageState extends State<_MidAwaitActionPage> {
  Future<void> _run() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await widget.pendingAction();
    if (!mounted) return;
    messenger.showSnackBar(const SnackBar(content: Text('Completed')));
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: _run,
          child: const Text('Run Async'),
        ),
      ),
    );
  }
}

void main() {
  testWidgets('popping screen mid-await does not throw deactivated-context error', (tester) async {
    final completer = Completer<void>();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).push(
                  MaterialPageRoute(
                    builder: (_) => _MidAwaitActionPage(
                      pendingAction: () => completer.future,
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Run Async'), findsOneWidget);

    await tester.tap(find.text('Run Async'));
    await tester.pump();

    // Pop screen while async operation is still in flight
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);

    // Complete async operation after widget is unmounted
    completer.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
