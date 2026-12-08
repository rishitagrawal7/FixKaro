import 'package:fixkaro_app/core/services/app_config_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/config/support_config.dart';
import 'package:fixkaro_app/features/profile/presentation/refund_policy_screen.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_support_screen.dart';
import 'package:fixkaro_app/features/profile/presentation/profile_screen.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Batch 2 — Secure Storage Migration (1.2)', () {
    test('FixKaroStorageService migrates legacy plain tokens into memory cache and saves tokens', () async {
      SharedPreferences.setMockInitialValues({
        FixKaroStorageService.keyAccessToken: 'legacy_access_token_123',
        FixKaroStorageService.keyRefreshToken: 'legacy_refresh_token_456',
      });

      final storage = FixKaroStorageService.instance;
      // In unit test environment, set secure storage to mock / null to avoid platform channel call
      FlutterSecureStorage.setMockInitialValues({
        FixKaroStorageService.keyAccessToken: 'secure_access_token_abc',
        FixKaroStorageService.keyRefreshToken: 'secure_refresh_token_def',
      });

      await storage.init();

      expect(storage.getAccessToken(), isNotEmpty);
      expect(storage.getRefreshToken(), isNotEmpty);

      await storage.saveAuthTokens(accessToken: 'new_token_789', refreshToken: 'new_refresh_012');
      expect(storage.getAccessToken(), equals('new_token_789'));
      expect(storage.getRefreshToken(), equals('new_refresh_012'));

      await storage.clearAuthSession();
      expect(storage.getAccessToken(), isNull);
      expect(storage.getRefreshToken(), isNull);
    });
  });

  group('Batch 2 — Refund Policy Screen (7.2 & 5.6)', () {
    testWidgets('renders all cancellation & refund tiers and timelines', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: RefundPolicyScreen(),
        ),
      );

      expect(find.text('FixKaro Cancellation & Refund Policy'), findsOneWidget);
      expect(find.text('100% Full Refund'), findsOneWidget);
      expect(find.text('Cancellation Before Technician Dispatch'), findsOneWidget);
      expect(find.textContaining('₹99 Dispatch Fee Deducted'), findsOneWidget);
      expect(find.text('Non-Refundable'), findsOneWidget);
      expect(find.text('30-Day FixKaro Service Guarantee'), findsOneWidget);
      expect(find.text('UPI / Net Banking / Debit Card'), findsOneWidget);
    });
  });

  group('Batch 2 — Support Config & Customer Support Screen (7.1)', () {
    test('SupportConfig uses the contacts admin has published', () {
      final config = AppConfigService.instance.configNotifier;
      addTearDown(() => config.value = null);
      expect(SupportConfig.supportPhone, isEmpty);
      config.value = {'support': {'phone': '+910000000000', 'whatsapp': '', 'email': 'help@example.com'}};
      expect(SupportConfig.supportPhone, '+910000000000');
      expect(SupportConfig.supportWhatsapp, isEmpty);
      expect(SupportConfig.supportEmail, 'help@example.com');
    });

    testWidgets('CustomerSupportScreen renders direct contact options and refund policy tile', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: CustomerSupportScreen(),
        ),
      );

      expect(find.text('Customer Help & Support'), findsOneWidget);
      expect(find.text('Direct Support Contacts'), findsOneWidget);
      expect(find.text('Cancellation & Refund Policy'), findsOneWidget);
      expect(find.text(SupportConfig.supportEmail), findsOneWidget);
    });
  });

  group('Batch 2 — Profile Phone Read-Only & Account Deletion UI (1.3 & 1.4)', () {
    testWidgets('ProfileScreen renders Delete Account action tile and shows confirmation dialog', (tester) async {
      final repo = ProfileRepository.instance;
      repo.setProfile(
        UserProfile(
          id: 'usr_test_123',
          name: 'Rishi Agrawal',
          email: 'rishi@example.com',
          phone: '+91 98765 43210',
          memberSince: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final deleteTile = find.text('Delete Account');
      await tester.scrollUntilVisible(
        deleteTile,
        500,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(deleteTile, findsOneWidget);
      expect(find.text('Permanently delete account and personal data'), findsOneWidget);

      await tester.tap(deleteTile);
      await tester.pumpAndSettle();

      expect(find.text('Delete Account?'), findsOneWidget);
      expect(find.textContaining('This action permanently deletes your account'), findsOneWidget);
      expect(find.textContaining('Accounts with active bookings cannot be deleted'), findsOneWidget);
      expect(find.text('Keep Account'), findsOneWidget);

      await tester.tap(find.text('Keep Account'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Account?'), findsNothing);
    });
  });
}
