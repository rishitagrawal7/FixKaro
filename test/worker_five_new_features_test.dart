import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tax_document_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_job_receipt_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_language_voice_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_accessibility_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_app_status_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_language_voice_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_accessibility_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Worker 5 New Features Unit & Widget Tests', () {
    test('WorkerRepository returns authoritative Tax & GST Document Center figures', () async {
      final repo = WorkerRepository.instance;
      final docs = await repo.fetchTaxDocuments();

      expect(docs['availableFinancialYears'], isA<List>());
      final years = docs['availableFinancialYears'] as List;
      expect(years.isNotEmpty, isTrue);

      final fy = years.first as Map<String, dynamic>;
      expect(fy.containsKey('grossServiceEarnings'), isTrue);
      expect(fy.containsKey('platformFeeDeducted'), isTrue);
      expect(fy.containsKey('tdsDeducted'), isTrue);
      expect(fy.containsKey('netPaidOut'), isTrue);
      expect(fy['section'], equals('194C'));
      expect(fy['tdsRatePercent'], equals(1.0));

      final months = await repo.fetchTaxDocumentByYear('2025-26');
      expect(months['months'], isA<List>());
    });

    test('WorkerRepository fetchJobReceipt provides masked customer privacy & itemized values', () async {
      final repo = WorkerRepository.instance;
      final receipt = await repo.fetchJobReceipt('b-test-999');

      expect(receipt['receiptNumber'], isNotNull);
      expect(receipt['customerMaskedName'], contains('***'));
      expect(receipt['maskedAddress'], isNotEmpty);
      expect(receipt['maskedPhone'], contains('***'));

      final breakdown = receipt['itemizedBreakdown'] as Map<String, dynamic>;
      expect(breakdown.containsKey('baseServiceFee'), isTrue);
      expect(breakdown.containsKey('platformFee'), isTrue);
      expect(breakdown.containsKey('partnerShare'), isTrue);

      final warranty = receipt['warrantyInfo'] as Map<String, dynamic>;
      expect(warranty['hasWarranty'], isTrue);
    });

    test('WorkerLanguageVoiceService translates operational terms and parses voice commands safely', () async {
      final langService = WorkerLanguageVoiceService.instance;

      await langService.setLanguage(WorkerLanguage.hindi);
      expect(langService.t('accept_job'), equals('काम स्वीकार करें'));

      await langService.setLanguage(WorkerLanguage.hinglish);
      expect(langService.t('accept_job'), equals('Job Accept Karo'));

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

    testWidgets('WorkerTaxDocumentScreen renders financial breakdown', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerTaxDocumentScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tax & GST Document Center'), findsOneWidget);
      expect(find.textContaining('Gross Contract Value'), findsOneWidget);
      expect(find.textContaining('Net Paid Out to Partner'), findsOneWidget);
      expect(find.textContaining('Download Form 26AS/TDS'), findsOneWidget);
    });

    testWidgets('WorkerJobReceiptScreen renders masked privacy and verification stamp', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerJobReceiptScreen(bookingId: 'test-job-777'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Digital Service Receipt'), findsOneWidget);
      expect(find.textContaining('Customer Privacy Protected'), findsOneWidget);
      expect(find.textContaining('Itemized Statement'), findsOneWidget);
      expect(find.textContaining('DIGITALLY AUTHENTICATED'), findsOneWidget);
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

    testWidgets('WorkerAppStatusScreen renders version metadata and operational health', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerAppStatusScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('App Update & System Status'), findsOneWidget);
      expect(find.text('Version Metadata'), findsOneWidget);
      expect(find.textContaining('Installed App Version'), findsOneWidget);
      expect(find.textContaining('Latest Released Version'), findsOneWidget);
    });
  });
}
