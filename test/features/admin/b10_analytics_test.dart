import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_analytics_view.dart';

void main() {
  group('Batch 10: Analytics & Intelligence Hub Widget Tests', () {
    testWidgets('AdminAnalyticsView renders title, tabs and action buttons', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminAnalyticsView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Title
      expect(find.text('Analytics & Intelligence Hub'), findsOneWidget);

      // Tabs
      expect(find.byKey(const Key('tab_kpis')), findsOneWidget);
      expect(find.byKey(const Key('tab_funnel')), findsOneWidget);
      expect(find.byKey(const Key('tab_cancellations')), findsOneWidget);
      expect(find.byKey(const Key('tab_utilization')), findsOneWidget);
      expect(find.byKey(const Key('tab_margins')), findsOneWidget);

      // Action buttons
      expect(find.byKey(const Key('btn_refresh_analytics')), findsOneWidget);
      expect(find.byKey(const Key('btn_new_saved_report')), findsOneWidget);
    });

    testWidgets('AdminAnalyticsView opens save-report dialog on action click', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminAnalyticsView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byKey(const Key('btn_new_saved_report')));
      await tester.pumpAndSettle();

      expect(find.text('Save Custom Report'), findsOneWidget);
      expect(find.byKey(const Key('report_name_input')), findsOneWidget);
      expect(find.byKey(const Key('btn_confirm_save_report')), findsOneWidget);
    });

    testWidgets('AdminAnalyticsView handles empty or error states gracefully', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminAnalyticsView()),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });
  });
}
