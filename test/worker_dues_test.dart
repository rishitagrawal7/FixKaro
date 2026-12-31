import 'dart:io';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/cash_upi_earnings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'support/worker_dues_fake.dart';

void main() {
  test('lib contains no literal UPI addresses', () {
    final address = RegExp(r'(?<![\w.-])[a-zA-Z0-9._-]+@[a-zA-Z][a-zA-Z0-9]+(?![\w.])');
    final hits = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].contains('@') && address.hasMatch(lines[i])) hits.add('${file.path}:${i + 1}');
      }
    }
    expect(hits, isEmpty);
  });

  String label(String key) => tr('worker.cash_upi_earnings.$key');

  testWidgets('home opens dues and existing metrics never become debt', (tester) async {
    final server = DuesFake();
    final repo = await server.signedIn();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkerDashboardView(repository: repo, onNavigateToTab: (_) {}),
        ),
      ),
    );
    final entry = find.text(label('dues'));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(CashUpiEarningsScreen), findsOneWidget);
    expect(find.text(label('unavailable')), findsNWidgets(2));
    expect(find.textContaining('₹'), findsNothing);
    expect(find.text(label('contact')), findsOneWidget);
    expect(find.text(label('pay')), findsNothing);
    expect(server.reads, 1);
  });

  testWidgets('server amount and date without config offer contact only', (tester) async {
    final server = DuesFake()..fields = {'dueToFixKaroPaise': 5301, 'dueSince': '2026-03-02'};
    final repo = await server.signedIn();
    await tester.pumpWidget(MaterialApp(home: CashUpiEarningsScreen(repository: repo)));
    await tester.pumpAndSettle();
    expect(find.text('₹53.01'), findsOneWidget);
    expect(find.text('02/03/2026'), findsOneWidget);
    expect(find.text(label('contact')), findsOneWidget);
    expect(find.text(label('pay')), findsNothing);
  });

  testWidgets('changing or revoking config cannot leave a payable QR', (tester) async {
    final server = DuesFake()
      ..fields = {
        'dueToFixKaroPaise': 201,
        'dueSince': '2026-02-31',
        'collectionConfig': {'enabled': true, 'upiId': 'fixture@mock'},
      };
    final repo = await server.signedIn();
    await tester.pumpWidget(MaterialApp(home: CashUpiEarningsScreen(repository: repo)));
    await tester.pumpAndSettle();
    expect(find.text(label('unavailable')), findsOneWidget);
    expect(find.text('fixture@mock'), findsOneWidget);
    server.fields['dueToFixKaroPaise'] = 100;
    await tester.tap(find.text(label('pay')));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('₹1.00'), findsOneWidget);
    await tester.tap(find.text(label('pay')));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    server.fields.remove('collectionConfig');
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    server.fields['collectionConfig'] = {'enabled': true, 'upiId': 'fixture@mock'};
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    server.fields.remove('collectionConfig');
    await tester.tap(find.text(label('pay')));
    await tester.pumpAndSettle();
    expect(find.text(label('pay')), findsNothing);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text(label('contact')), findsOneWidget);
  });
}
