import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_analytics_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';

void main() {
  testWidgets('AdminMoneyHubView renders tabs at 1366x768 without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AdminMoneyHubView()),
      ),
    );
    await tester.pump();
    expect(find.text('Payments & Ledger'), findsOneWidget);
    expect(find.text('Worker Payouts'), findsOneWidget);
    expect(find.text('Reconciliation'), findsOneWidget);
  });

  testWidgets('AdminAnalyticsView renders tabs at 1366x768 without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AdminAnalyticsView()),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('tab_kpis')), findsOneWidget);
    expect(find.byKey(const Key('tab_funnel')), findsOneWidget);
    expect(find.byKey(const Key('tab_cancellations')), findsOneWidget);
  });
}
