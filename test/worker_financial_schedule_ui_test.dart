import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/answering_worker_repo.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_payout_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_schedule_calendar_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_certificates_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  testWidgets('WorkerEarningsPayoutScreen renders tabs and balance card', (tester) => http.runWithClient(() async {
    // The balance card needs account data from the server; without it the screen shows an error
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
    });
    WorkerRepository.instance.isLoggedInNotifier.value = true;
    addTearDown(() => WorkerRepository.instance.isLoggedInNotifier.value = false);
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerEarningsPayoutScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Earnings & Payouts'), findsOneWidget);
    expect(find.text('Statement & Balance'), findsOneWidget);
    expect(find.text('Payouts & Destinations'), findsOneWidget);
    expect(find.text('Available Withdrawable Balance'), findsOneWidget);
    expect(find.text('Request Withdrawal'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  }, () => MockClient((request) async => http.Response(
      jsonEncode({
        'success': true,
        'data': request.url.path.endsWith('/payments/account') ? {'availableBalancePaise': 50000} : <Object>[],
      }),
      200,
      headers: {'content-type': 'application/json'}))));

  testWidgets('WorkerScheduleCalendarScreen renders working days and hours', (tester) async {
    final repo = await answeringWorkerRepo(tester, {'weeklySchedules': [{'dayOfWeek': 1, 'isWorkingDay': true, 'startTime': '09:00', 'endTime': '18:00'}], 'blockedDates': [], 'customAvailabilities': []});
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerScheduleCalendarScreen(repository: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Working Schedule & Availability'), findsOneWidget);
    expect(find.text('Daily Working Hours'), findsOneWidget);
    expect(find.text('Working Days'), findsOneWidget);
    expect(find.text('Monday'), findsOneWidget);
    expect(find.text('Save Working Schedule'), findsOneWidget);
  });

  testWidgets('WorkerCertificatesScreen renders header and add action', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerCertificatesScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Trade Certificates & Licenses'), findsOneWidget);
  });

  testWidgets('WorkerProfileView renders quick links to financial and schedule screens', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: WorkerProfileView(onLogout: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('View Financial Statement & Request Payout'), findsOneWidget);
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('Certificates'), findsOneWidget);
  });
}
