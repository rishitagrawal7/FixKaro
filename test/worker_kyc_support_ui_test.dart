import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_support_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  testWidgets('WorkerKycScreen renders header and document submission form', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(
        WorkerApiClient.keyAccessToken, 'worker-token',
      );
    });
    addTearDown(() => FixKaroStorageService.instance.remove(WorkerApiClient.keyAccessToken));
    final backend = FakeBackend();
    final worker = WorkerRepository.forTesting(
      WorkerApiClient(httpClient: backend.client()),
    );
    await tester.pumpWidget(MaterialApp(home: WorkerKycScreen(repository: worker)));
    await tester.pumpAndSettle();

    expect(find.text('Partner Identity & KYC'), findsOneWidget);
    expect(backend.calls, contains('GET /worker/kyc/status'));
    expect(find.text('Verification Status'), findsOneWidget);
    expect(find.text('Document Type'), findsOneWidget);
    expect(find.text('Document Number'), findsOneWidget);
    expect(find.text('Submit for Verification'), findsOneWidget);
  });

  testWidgets('WorkerSupportScreen renders ticket list and create action', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerSupportScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Partner Support & Helpdesk'), findsOneWidget);
    expect(find.text('No support tickets'), findsOneWidget);
    expect(find.text('Raise a Support Ticket'), findsOneWidget);
  });

  testWidgets('WorkerTicketDetailScreen renders discussion thread', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerTicketDetailScreen(
          ticket: {
            'id': 'tkt-test-101',
            'category': 'JOB_PAYMENT',
            'subject': 'Payment discrepancy on job TSK-1002',
            'description': 'Customer paid via UPI but ledger is pending.',
            'status': 'OPEN',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payment discrepancy on job TSK-1002'), findsOneWidget);
    expect(find.text('Category: JOB_PAYMENT'), findsOneWidget);
    expect(find.text('Customer paid via UPI but ledger is pending.'), findsOneWidget);
  });

  testWidgets('WorkerProfileView renders navigation buttons to KYC and Support', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: WorkerProfileView(onLogout: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('KYC Identity'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);
  });
}
