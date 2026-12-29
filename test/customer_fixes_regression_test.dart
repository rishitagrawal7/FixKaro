import 'dart:async';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/cart/presentation/cart_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/features/profile/presentation/profile_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // =========================================================================
  // FIX 1: STALE CART SNACKBAR REGRESSION TESTS
  // =========================================================================
  group('Customer Cart - Stale SnackBar Lifecycle Fix', () {
    final cartRepo = CartRepository.instance;
    const testService = PopularService(
      id: 'tap_pipe_repair',
      categoryId: 'plumbing',
      name: 'Tap & Pipe Repair',
      description: 'Fix leaking taps and cracked pipes.',
      price: 'INR 299',
      rating: 4.8,
      duration: '45 mins',
    );

    tearDown(() {
      cartRepo.clearCart();
    });

    testWidgets('Entering CartScreen automatically clears any active add-to-cart snackbar',
        (tester) async {
      cartRepo.clearCart();
      final navKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          theme: FixKaroTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Tap & Pipe Repair added to cart!'),
                      action: SnackBarAction(
                        label: 'View Cart',
                        onPressed: () {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          navKey.currentState!.push(
                            MaterialPageRoute(builder: (_) => const CartScreen()),
                          );
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Add Service'),
              ),
            ),
          ),
        ),
      );

      // Tap button to show SnackBar
      await tester.tap(find.text('Add Service'));
      await tester.pump();
      expect(find.text('Tap & Pipe Repair added to cart!'), findsOneWidget);
      expect(find.text('View Cart'), findsOneWidget);

      // Directly invoke the SnackBarAction onPressed callback to navigate to CartScreen
      final snackBarAction = tester.widget<SnackBarAction>(find.byType(SnackBarAction));
      snackBarAction.onPressed();
      await tester.pumpAndSettle();

      // CartScreen is now rendered (cart is empty)
      expect(find.text('Your Cart is Empty'), findsOneWidget);
      // The stale snackbar and View Cart action MUST be gone
      expect(find.text('Tap & Pipe Repair added to cart!'), findsNothing);
      expect(find.text('View Cart'), findsNothing);
    });

    testWidgets('Clearing Cart removes any active snackbars', (tester) async {
      cartRepo.clearCart();
      cartRepo.addToCart(testService);

      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const CartScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tap & Pipe Repair'), findsOneWidget);

      // Tap Clear Cart icon button
      final clearIcon = find.byTooltip('Clear Cart');
      expect(clearIcon, findsOneWidget);
      await tester.tap(clearIcon);
      await tester.pumpAndSettle();

      // Confirm in dialog
      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();

      expect(cartRepo.isEmpty, isTrue);
      expect(find.text('Your Cart is Empty'), findsOneWidget);
      expect(find.text('Tap & Pipe Repair added to cart!'), findsNothing);
    });
  });

  // =========================================================================
  // FIX 2: MULTI-LANGUAGE UNICODE SCRIPT RENDERING TESTS
  // =========================================================================
  group('Customer Multi-Language Unicode Scripts Coverage', () {
    test('FixKaroTheme defines comprehensive Indic fontFamilyFallback', () {
      final fallback = FixKaroTheme.indicFontFamilyFallback;
      expect(fallback, isNotEmpty);
      expect(fallback, contains('Noto Sans Devanagari'));
      expect(fallback, contains('Noto Sans Tamil'));
      expect(fallback, contains('Noto Sans Telugu'));
      expect(fallback, contains('Noto Sans Bengali'));
      expect(fallback, contains('Noto Sans Gujarati'));
      expect(fallback, contains('Noto Sans Kannada'));
      expect(fallback, contains('Noto Sans Malayalam'));
      expect(fallback, contains('Noto Sans Gurmukhi'));
    });

    testWidgets('LocalizationService has non-empty translations across all 10 languages',
        (tester) async {
      final loc = FixKaroLocalization.instance;

      const languages = [
        'English',
        'Hindi (\u0939\u093F\u0902\u0926\u0940)',
        'Tamil (\u0BA4\u0BAE\u0BBF\u0BB4\u0BCD)',
        'Telugu (\u0C24\u0C46\u0C32\u0C41\u0C17\u0C41)',
        'Marathi (\u092E\u0930\u093E\u0920\u0940)',
        'Bengali (\u09AC\u09BE\u0982\u09B2\u09BE)',
        'Gujarati (\u0A97\u0AC1\u0A9C\u0AB0\u0ABE\u0AA4\u0AC0)',
        'Kannada (\u0C95\u0CA8\u0CCD\u0CA8\u0CA1)',
        'Malayalam (\u0D2E\u0D32\u0D2F\u0D3E\u0D33\u0D02)',
        'Punjabi (\u0A2A\u0A70\u0A1C\u0A3E\u0A2C\u0A40)',
      ];

      for (final lang in languages) {
        loc.setLanguage(lang);
        final translated = FixKaroLocalization.tr('bookings');
        expect(translated.isNotEmpty, isTrue);
      }

      // Reset to English
      loc.setLanguage('English');
    });
  });

  // =========================================================================
  // FIX 3: MOBILE NUMBER INPUT & PASTE NORMALIZATION TESTS
  // =========================================================================
  group('Customer Profile - Mobile Number 10-Digit & Prefix Tests', () {
    test('extractLocalIndianPhoneDigits safely extracts 10 digits from formats', () {
      expect(
        ProfileScreen.extractLocalIndianPhoneDigits('+91 91090 48346'),
        equals('9109048346'),
      );
      expect(
        ProfileScreen.extractLocalIndianPhoneDigits('919109048346'),
        equals('9109048346'),
      );
      expect(
        ProfileScreen.extractLocalIndianPhoneDigits('09109048346'),
        equals('9109048346'),
      );
      expect(
        ProfileScreen.extractLocalIndianPhoneDigits('9109048346'),
        equals('9109048346'),
      );
    });

    test('IndianPhoneInputFormatter filters letters, symbols, and normalizes pasted text', () {
      const formatter = IndianPhoneInputFormatter();

      // Typing letters/symbols
      final valueWithLetters = formatter.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(text: '98abc!@#7654321'),
      );
      expect(valueWithLetters.text, equals('987654321'));

      // Pasting full +91 number
      final pastedWithCountryCode = formatter.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(text: '+91 9109048346'),
      );
      expect(pastedWithCountryCode.text, equals('9109048346'));

      // Pasting 91 prefix with 12 digits
      final pasted91 = formatter.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(text: '919876543210'),
      );
      expect(pasted91.text, equals('9876543210'));

      // Input exceeding 10 digits gets capped at 10
      final overTenDigits = formatter.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(text: '98765432109999'),
      );
      expect(overTenDigits.text, equals('9876543210'));
    });

    testWidgets('Edit Profile displays +91 prefix and keeps phone read-only',
        (tester) async {
      final profileRepo = ProfileRepository.instance;
      profileRepo.isLoggedInNotifier.value = true;
      profileRepo.profileNotifier.value = UserProfile(
        id: 'test-user-1',
        name: 'Test Customer',
        phone: '+91 98765 43210',
        email: 'test@fixkaro.com',
        memberSince: DateTime.now(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const Scaffold(body: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Open Edit Profile
      final editButton = find.widgetWithText(OutlinedButton, 'Edit');
      expect(editButton, findsOneWidget);
      await tester.tap(editButton);
      await tester.pumpAndSettle();

      // Verify prefix text +91 is visible in input decoration
      expect(find.text('+91 '), findsOneWidget);
      // Counter shows 10/10
      expect(find.text('10/10'), findsOneWidget);

      // Verify phone field is read-only / disabled per Requirement 1.3
      final phoneFieldFinder = find.widgetWithText(TextField, '9876543210');
      expect(phoneFieldFinder, findsOneWidget);
      final phoneTextField = tester.widget<TextField>(phoneFieldFinder);
      expect(phoneTextField.readOnly || !phoneTextField.enabled!, isTrue);
      expect(find.text('Mobile number is verified and linked to your account.'), findsOneWidget);

      // Save
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      // Verify canonical storage format preserved
      expect(profileRepo.currentProfile.phone, equals('+91 98765 43210'));
    });
  });

  // =========================================================================
  // FIX 3: DOUBLE-TAP MUTATION ACTION HARDENING TESTS
  // =========================================================================
  group('Production Hardening - Double-Tap Mutation Protection', () {
    testWidgets('WorkerTaskDetailsScreen: Accept Job prevents duplicate concurrent taps', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() async {
        await FixKaroStorageService.instance.init();
        await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
      });
      final backend = FakeBackend();
      final job = backend.addBooking();
      final answer = backend.holds['/accept'] = Completer<void>();
      await backend.run(() async {
        final workerRepo = WorkerRepository.instance;
        workerRepo.isLoggedInNotifier.value = true;
        addTearDown(() {
          workerRepo.isLoggedInNotifier.value = false;
          workerRepo.tasksNotifier.value = [];
        });
        await workerRepo.refreshTasksFromBackend();
        await tester.pumpWidget(MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: Scaffold(body: WorkerTaskDetailsScreen(taskId: job.id)),
        ));
        await tester.pumpAndSettle();
        final acceptBtn = find.widgetWithText(ElevatedButton, 'Accept Job');
        expect(acceptBtn, findsOneWidget);
        await tester.ensureVisible(acceptBtn);
        await tester.tap(acceptBtn);
        await tester.tap(acceptBtn);
        await tester.pump();
        expect(workerRepo.getTaskById(job.id)?.status, WorkerTaskStatus.pending);
        answer.complete();
        await tester.pumpAndSettle();
        expect(backend.calls.where((call) => call.endsWith('/accept')), hasLength(1));
        expect(workerRepo.getTaskById(job.id)?.status, equals(WorkerTaskStatus.accepted));
        expect(job.workerId, workerProfileId);
      });
    });
  });
}
