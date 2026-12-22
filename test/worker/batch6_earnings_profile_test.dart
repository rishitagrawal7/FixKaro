import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/cash_upi_earnings_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_incentives_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_performance_screen.dart';

void main() {
  group('Batch 6 Earnings, Cash, KYC Expiry, Performance & Incentives', () {
    testWidgets('E2: CashUpiEarningsScreen shows How to Settle and cash-limit block', (tester) async {
      final repo = WorkerRepository.instance;
      final prev = repo.profileNotifier.value;
      repo.profileNotifier.value = prev.copyWith(cashInHand: 5000, cashLimit: 5000);

      await tester.pumpWidget(const MaterialApp(home: CashUpiEarningsScreen()));
      await tester.pumpAndSettle();

      expect(find.textContaining('How to Settle'), findsOneWidget);
      expect(find.textContaining('Cash-in-hand limit reached'), findsOneWidget);

      repo.profileNotifier.value = prev;
    });

    testWidgets('F1: WorkerKycScreen shows expiry warning when document expires within 30 days', (tester) async {
      final soon = DateTime.now().add(const Duration(days: 10)).toIso8601String();
      await tester.pumpWidget(
        MaterialApp(
          home: WorkerKycScreen(
            initialKycStatus: {
              'verificationStatus': 'VERIFIED',
              'documentNumber': 'XXXX1234',
              'expiresAt': soon,
            },
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('expiring within 30 days'), findsOneWidget);
    });

    testWidgets('G1: WorkerPerformanceScreen renders without crash and shows KPI/policy sections when loaded', (tester) async {
      // Loaded = the server answered. (Offline it now shows an error and Retry instead of invented figures.)
      final repo = (await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await FixKaroStorageService.instance.init();
        await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
        final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((_) async => http.Response(
              jsonEncode({'success': true, 'data': {'metrics': {'totalCompletedJobs': 12, 'totalAssignedJobs': 13, 'completionRate': 92.3, 'acceptanceRate': 88.0, 'averageRating': 4.6, 'totalReviews': 9}}}),
              200,
              headers: {'content-type': 'application/json'}))));
        r.isLoggedInNotifier.value = true;
        return r;
      }))!;
      await tester.pumpWidget(MaterialApp(home: WorkerPerformanceScreen(repository: repo)));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(WorkerPerformanceScreen), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.text('Performance & Quality Scorecard'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Warning & Penalty Policy'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Warning & Penalty Policy'), findsOneWidget);
    });

    testWidgets('E4: WorkerIncentivesScreen renders without crash when targets empty', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WorkerIncentivesScreen()));
      await tester.pumpAndSettle();
      expect(find.byType(WorkerIncentivesScreen), findsOneWidget);
    });
  });
}
