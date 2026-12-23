import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/answering_worker_repo.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_dashboard_screen.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_worker_earnings_incentive_view.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. Worker Earnings Period Filters Tests', () {
    testWidgets('WorkerEarningsDashboardScreen renders all 7 period filters', (tester) async {
      final repo = await answeringWorkerRepo(tester, <String, dynamic>{});
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: WorkerEarningsDashboardScreen(repository: repo),
        ),
      );
      await tester.pump();

      // Verify all 7 requested period filters exist
      const expectedPeriods = [
        'Week',
        'Month',
        'Last Month',
        '3 Months',
        '6 Months',
        'Year',
        'Custom Date Range',
      ];

      for (final period in expectedPeriods) {
        expect(find.text(period), findsOneWidget, reason: 'Period chip "$period" should be rendered');
      }

      // Default selected period is Week
      final weekChip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Week'));
      expect(weekChip.selected, isTrue);

      // Tap 'Month' chip
      await tester.tap(find.text('Month'));
      await tester.pump();

      final monthChip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Month'));
      expect(monthChip.selected, isTrue);

      // Tap '3 Months' chip
      await tester.tap(find.text('3 Months'));
      await tester.pump();

      final threeMonthsChip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '3 Months'));
      expect(threeMonthsChip.selected, isTrue);
    });
  });

  group('2. Admin Selected-Worker Earnings Period Filters Tests', () {
    testWidgets('AdminWorkerEarningsIncentiveView renders worker selector and all 7 period filters', (tester) async {
      final repository = AdminRepository.instance;

      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: AdminWorkerEarningsIncentiveView(repository: repository),
        ),
      );
      await tester.pump();

      // Verify Worker selector card title exists
      expect(find.text('Select Worker'), findsOneWidget);

      // Verify all 7 requested period filters exist
      const expectedPeriods = [
        'Week',
        'Month',
        'Last Month',
        '3 Months',
        '6 Months',
        'Year',
        'Custom Date Range',
      ];

      for (final period in expectedPeriods) {
        expect(find.text(period), findsOneWidget, reason: 'Admin Period chip "$period" should be rendered');
      }

      // Verify default selection
      final weekChip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Week'));
      expect(weekChip.selected, isTrue);

      // Tap 'Last Month'
      await tester.tap(find.text('Last Month'));
      await tester.pump();

      final lastMonthChip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Last Month'));
      expect(lastMonthChip.selected, isTrue);

      // Tap 'Year'
      await tester.tap(find.text('Year'));
      await tester.pump();

      final yearChip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Year'));
      expect(yearChip.selected, isTrue);
    });
  });
}
