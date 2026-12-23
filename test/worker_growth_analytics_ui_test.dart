import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/answering_worker_repo.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_performance_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_incentives_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_referrals_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A signed-in repository whose server answers every call with [data]. Offline, these screens now show an error and
/// Retry instead of invented figures or codes, so "renders" needs a server that answered.
Future<WorkerRepository> _answering(WidgetTester tester, Map<String, dynamic> data) async =>
    (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
      final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((_) async => http.Response(
            jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json'}))));
      r.isLoggedInNotifier.value = true;
      return r;
    }))!;

void main() {
  testWidgets('WorkerPerformanceScreen renders score card and operational KPIs', (tester) async {
    final repo = await _answering(tester, {
      'metrics': {'totalCompletedJobs': 12, 'totalAssignedJobs': 13, 'completionRate': 92.3, 'acceptanceRate': 88.0, 'averageRating': 4.6, 'totalReviews': 9},
    });
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerPerformanceScreen(repository: repo),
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
    final repo = await answeringWorkerRepo(tester, <Object>[]);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerIncentivesScreen(repository: repo),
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
    final repo = await _answering(tester, {'referralCode': 'FIXAB12', 'referredList': <Object>[]});
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerReferralsScreen(repository: repo),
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
