import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tax_document_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_job_receipt_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_language_voice_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_accessibility_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_referrals_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_language_voice_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_accessibility_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Worker 5 New Features Unit & Widget Tests', () {
    // The tax and receipt figures come from the server. With no server (as here) there is an error to show,
    // never made-up numbers (these tests used to expect an invented 2025-26 summary and receipt).
    test('WorkerRepository gives Tax & GST figures only from the server, never invented ones', () async {
      final repo = WorkerRepository.instance;
      await expectLater(repo.fetchTaxDocuments(), throwsA(anything));
      await expectLater(repo.fetchTaxDocumentByYear('2025-26'), throwsA(anything));
    });

    test('WorkerRepository gives a job receipt only from the server, never an invented one', () async {
      final repo = WorkerRepository.instance;
      await expectLater(repo.fetchJobReceipt('b-test-999'), throwsA(anything));
    });

    test('WorkerLanguageVoiceService translates operational terms and parses voice commands safely', () async {
      final langService = WorkerLanguageVoiceService.instance;

      await langService.setLanguage(WorkerLanguage.hindi);
      expect(langService.t('accept_job'), equals('काम स्वीकार करें'));

      // Only English and Hindi are offered
      expect(WorkerLanguage.values, [WorkerLanguage.english, WorkerLanguage.hindi]);

      await langService.setLanguage(WorkerLanguage.english);
      expect(langService.t('accept_job'), equals('Accept Job'));

      // Sensitive commands require visual confirmation
      final acceptCommand = langService.parseVoiceCommand('swikar karo bhai');
      expect(acceptCommand, isNotNull);
      expect(acceptCommand!['intent'], equals('ACCEPT_JOB'));
      expect(acceptCommand['requiresVisualConfirmation'], isTrue);

      final completeCommand = langService.parseVoiceCommand('service complete');
      expect(completeCommand, isNotNull);
      expect(completeCommand!['intent'], equals('COMPLETE_JOB'));
      expect(completeCommand['requiresVisualConfirmation'], isTrue);

      // Safe view commands do not require confirmation
      final mapCommand = langService.parseVoiceCommand('rasta dikhao');
      expect(mapCommand, isNotNull);
      expect(mapCommand!['intent'], equals('NAVIGATE'));
      expect(mapCommand['requiresVisualConfirmation'], isFalse);
    });

    test('WorkerAccessibilityService updates touch target metrics and contrast', () async {
      final accessService = WorkerAccessibilityService.instance;

      await accessService.setLargeTouchTargets(true);
      expect(accessService.largeTouchTargetsNotifier.value, isTrue);
      expect(accessService.minTouchHeight, equals(56.0));

      await accessService.setLargeTouchTargets(false);
      expect(accessService.minTouchHeight, equals(44.0));

      await accessService.setHighReadability(true);
      expect(accessService.bodyTextScale, equals(1.15));
      expect(accessService.hasHighContrast, isTrue);
    });

    testWidgets('WorkerTaxDocumentScreen says the figures could not be loaded, with Retry, and shows no invented numbers', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerTaxDocumentScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tax & GST Document Center'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byType(ElevatedButton), findsOneWidget); // the try-again button
      expect(find.textContaining('Total job value'), findsNothing);
      expect(find.textContaining('Net Paid Out to Partner'), findsNothing);
      expect(find.textContaining('184500'), findsNothing);
    });

    testWidgets('WorkerJobReceiptScreen says the receipt could not be loaded, with Retry, and shows no invented receipt', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerJobReceiptScreen(bookingId: 'test-job-777'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Digital Service Receipt'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('Customer Privacy Protected'), findsNothing);
      expect(find.textContaining('R*** S***'), findsNothing);
    });

    testWidgets('WorkerLanguageVoiceScreen toggles languages and triggers command tests', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerLanguageVoiceScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Language & Voice Assist'), findsOneWidget);
      expect(find.text('Operational Language'), findsOneWidget);
      expect(find.text('Hands-Free Voice Assist'), findsOneWidget);

      final buttonFinder = find.text('Test Simulated Voice Command');
      await tester.ensureVisible(buttonFinder);
      await tester.pumpAndSettle();
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(find.text('Voice Confirmation'), findsOneWidget);
      expect(find.text('Confirm Action'), findsOneWidget);
    });

    testWidgets('WorkerAccessibilityScreen toggles touch targets and haptics', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerAccessibilityScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Worker Accessibility & Readability'), findsOneWidget);
      expect(find.text('Expanded Touch Targets (Glove-Friendly)'), findsOneWidget);
      expect(find.text('Live Button Size Preview'), findsOneWidget);
    });

    testWidgets('WorkerReferralsScreen renders referral program', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerReferralsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Partner Referral Program'), findsOneWidget);
    });
  });
}
