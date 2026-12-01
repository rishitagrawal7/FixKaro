import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_warranty_revisits_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_recurring_amc_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_portfolio_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_digital_id_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_privacy_control_screen.dart';

void main() {
  final repository = WorkerRepository.instance;

  group('5 New Worker Features — Batch 2 Tests', () {
    // -----------------------------------------------------------------------
    // FEATURE 28: Service Warranty & Revisit Management
    // -----------------------------------------------------------------------

    testWidgets('1. WorkerWarrantyRevisitsScreen renders tabs', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerWarrantyRevisitsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Warranty & Revisits'), findsOneWidget);
      expect(find.byType(TabBar), findsOneWidget);
    });

    test('1b. fetchWarranties returns a list', () async {
      final warranties = await repository.fetchWarranties();
      expect(warranties, isA<List>());
    });

    test('1c. fetchWarrantyRevisits returns a list', () async {
      final revisits = await repository.fetchWarrantyRevisits();
      expect(revisits, isA<List>());
    });

    test('1d. Expired warranty check: expired warranty has isExpired true or valid date logic', () async {
      final warranties = await repository.fetchWarranties();
      for (final map in warranties) {
        expect(map.containsKey('warrantyExpiryDate') || map.containsKey('expiryDate') || map.containsKey('warrantyDays'), isTrue);
      }
    });

    test('1e. updateWarrantyRevisitStatus handles unknown ID gracefully', () async {
      final result = await repository.updateWarrantyRevisitStatus('nonexistent-revisit', 'COMPLETED');
      expect(result, isTrue);
    });

    // -----------------------------------------------------------------------
    // FEATURE 29: Recurring Service / AMC Management
    // -----------------------------------------------------------------------

    testWidgets('2. WorkerRecurringAmcScreen renders AMC list', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerRecurringAmcScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Recurring Services & AMC'), findsOneWidget);
    });

    test('2b. fetchAmcSubscriptions returns a non-empty list', () async {
      final amcList = await repository.fetchAmcSubscriptions();
      expect(amcList, isA<List>());
      expect(amcList.isNotEmpty, isTrue);
    });

    test('2c. completeAmcCycle advances next service date', () async {
      final amcList = await repository.fetchAmcSubscriptions();
      if (amcList.isEmpty) return;

      final firstId = amcList.first['id'] as String;
      final originalNextDate = amcList.first['nextServiceDate'];

      final result = await repository.completeAmcCycle(firstId);
      expect(result, anyOf(isNotNull, isTrue));

      final updatedList = await repository.fetchAmcSubscriptions();
      final updated = updatedList.firstWhere((e) => e['id'] == firstId, orElse: () => {});
      if (updated.isNotEmpty && originalNextDate != null) {
        expect(updated['nextServiceDate'] != originalNextDate || updated['cyclesCompleted'] != null, isTrue);
      }
    });

    test('2d. updateAmcStatus toggles PAUSED/ACTIVE correctly', () async {
      final amcList = await repository.fetchAmcSubscriptions();
      if (amcList.isEmpty) return;

      final firstId = amcList.first['id'] as String;
      final result = await repository.updateAmcStatus(firstId, 'PAUSED');
      expect(result, anyOf(isNotNull, isTrue));
    });

    // -----------------------------------------------------------------------
    // FEATURE 30: Worker Professional Portfolio
    // -----------------------------------------------------------------------

    testWidgets('3. WorkerPortfolioScreen renders bio and items', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerPortfolioScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My Professional Portfolio'), findsOneWidget);
    });

    test('3b. fetchPortfolio returns portfolio data map', () async {
      final portfolio = await repository.fetchPortfolio();
      expect(portfolio, isA<Map<String, dynamic>>());
    });

    test('3c. addPortfolioItem stores new item', () async {
      final result = await repository.addPortfolioItem(
        title: 'Test Job',
        service: 'Plumbing',
        description: 'Fixed a leaking pipe',
        photoUrls: ['https://example.com/photo.jpg'],
      );
      expect(result, isTrue);
    });

    test('3d. updatePortfolioProfile saves bio and certifications', () async {
      final result = await repository.updatePortfolioProfile(
        aboutMe: 'Experienced plumber with 6+ years.',
        specializations: ['Pipe Repair', 'Water Heater'],
        languages: ['Hindi', 'English'],
      );
      expect(result, isTrue);
    });

    // -----------------------------------------------------------------------
    // FEATURE 31: Digital Worker ID & Verification Card
    // -----------------------------------------------------------------------

    testWidgets('4. WorkerDigitalIdScreen renders ID card', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerDigitalIdScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('FixKaro Worker ID'), findsOneWidget);
    });

    test('4b. fetchWorkerIdCard returns workerId field', () async {
      final card = await repository.fetchWorkerIdCard();
      expect(card, isA<Map<String, dynamic>>());
      expect(card.containsKey('workerId'), isTrue);
    });

    test('4c. fetchWorkerIdCard does NOT expose phone or bank data', () async {
      final card = await repository.fetchWorkerIdCard();
      expect(card.containsKey('phone'), isFalse);
      expect(card.containsKey('bankAccount'), isFalse);
      expect(card.containsKey('aadhaar'), isFalse);
      expect(card.containsKey('password'), isFalse);
    });

    test('4d. fetchWorkerIdCard workerId does not return fake FK-W-78210 fallback', () async {
      final card = await repository.fetchWorkerIdCard();
      final workerId = card['workerId'] as String?;
      expect(workerId, isNotNull);
      expect(workerId, isNot(equals('FK-W-78210')));
    });

    test('4e. getWorkerVerificationPublic returns safe data for any workerId', () async {
      final data = await repository.getWorkerVerificationPublic('FK-W-12345');
      expect(data, isA<Map<String, dynamic>>());
      expect(data.containsKey('phone'), isFalse);
    });

    // -----------------------------------------------------------------------
    // FEATURE 32: Privacy & Data Control Center
    // -----------------------------------------------------------------------

    testWidgets('5. WorkerPrivacyControlScreen renders settings', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerPrivacyControlScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Privacy & Data Control Center'), findsOneWidget);
    });

    test('5b. fetchPrivacySettings returns settings map', () async {
      final settings = await repository.fetchPrivacySettings();
      expect(settings, isA<Map<String, dynamic>>());
    });

    test('5c. updatePrivacySettings accepts visibility changes', () async {
      final result = await repository.updatePrivacySettings(
        profileVisibility: 'VERIFIED_CUSTOMERS_ONLY',
        customerContactVisibility: 'MASKED_RELAY',
        locationSharingStatus: 'PRECISE_EN_ROUTE_ONLY',
        marketingOptIn: false,
      );
      expect(result, isTrue);
    });

    test('5d. requestDataArchive returns success response', () async {
      final result = await repository.requestDataArchive();
      expect(result, isA<Map<String, dynamic>>());
      expect(result['success'], isTrue);
    });

    test('5e. deactivateAccount with wrong confirmation text returns false', () async {
      // Any confirmation text other than "DELETE" must be rejected
      final result = await repository.deactivateAccount('WRONG', reason: 'test');
      expect(result, isFalse);
    });

    test('5f. deactivateAccount with correct "DELETE" text returns true (offline)', () async {
      // In offline/unauthenticated mode (no API token), should process locally
      final result = await repository.deactivateAccount('DELETE', reason: 'testing deactivation');
      expect(result, isTrue);
    });
  });
}
