import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_performance_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_incentives_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_referrals_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  testWidgets('WorkerPerformanceScreen renders score card and operational KPIs', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerPerformanceScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Performance & Quality Scorecard'), findsOneWidget);
    expect(find.text('Top Tier Partner Standing'), findsOneWidget);
    expect(find.text('Acceptance'), findsOneWidget);
    expect(find.text('Completion'), findsOneWidget);
    expect(find.text('On-Time Arrival'), findsOneWidget);
    expect(find.text('Satisfaction'), findsOneWidget);
    expect(find.text('Reliability & Cancellations'), findsOneWidget);
  });

  testWidgets('WorkerIncentivesScreen renders active targets and bonus history tabs', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerIncentivesScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Incentives & Milestone Bonuses'), findsOneWidget);
    expect(find.text('Active Targets'), findsOneWidget);
    expect(find.text('Bonus History'), findsOneWidget);

    // Switch to history tab
    await tester.tap(find.text('Bonus History'));
    await tester.pumpAndSettle();
    expect(find.text('No bonus history yet'), findsOneWidget);
  });

  testWidgets('WorkerReferralsScreen renders invite code and copy action', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerReferralsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Partner Referral Program'), findsOneWidget);
    expect(find.text('Invite Partner Technicians'), findsOneWidget);
    expect(find.text('YOUR REFERRAL CODE'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Total Referred'), findsOneWidget);
    expect(find.text('Referral Rewards'), findsOneWidget);
    expect(find.text('Have an Invite Code?'), findsOneWidget);
  });

  testWidgets('WorkerProfileView renders navigation buttons for Performance, Incentives and Referrals', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: WorkerProfileView(onLogout: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Performance'), findsOneWidget);
    expect(find.text('Incentives'), findsOneWidget);
    expect(find.text('Refer & Earn Partner Rewards'), findsOneWidget);
  });
}
