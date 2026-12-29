import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/widgets/app_status_views.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/cart/presentation/cart_screen.dart';
import 'package:fixkaro_app/features/customer/presentation/customer_payment_status_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/domain/worker_validators.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_maintenance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hindi for worker forms and errors, the update/maintenance/offline notices, payment buttons
/// that cannot be double-tapped, and screens that always have a way out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = FixKaroLocalization.instance;
  late String before;
  setUp(() => before = l10n.currentLanguageNotifier.value);
  tearDown(() => l10n.currentLanguageNotifier.value = before);
  void hindi() => l10n.currentLanguageNotifier.value = FixKaroLocalization.hindi;

  String hi(String key) => {...commonStrings['hi']!, ...workerStrings['hi']!}[key]!;
  String en(String key) => {...commonStrings['en']!, ...workerStrings['en']!}[key]!;

  group('1. worker form messages follow the chosen language', () {
    final cases = <String, String? Function()>{
      'name_required': () => WorkerValidators.validateName(''),
      'name_short': () => WorkerValidators.validateName('A'),
      'mobile_required': () => WorkerValidators.validateMobile(''),
      'mobile_10': () => WorkerValidators.validateMobile('12345'),
      'mobile_indian': () => WorkerValidators.validateMobile('1234567890'),
      'email_required': () => WorkerValidators.validateEmail(''),
      'email_invalid': () => WorkerValidators.validateEmail('nope'),
      'otp_required': () => WorkerValidators.validateOtp(''),
      'otp_6': () => WorkerValidators.validateOtp('12'),
      'address_required': () => WorkerValidators.validateAddress(''),
      'address_short': () => WorkerValidators.validateAddress('abc'),
      'city_required': () => WorkerValidators.validateCity(''),
      'pincode_required': () => WorkerValidators.validatePincode(''),
      'pincode_6': () => WorkerValidators.validatePincode('123'),
      'dob_required': () => WorkerValidators.validateDateOfBirth(null),
      'age_min': () => WorkerValidators.validateDateOfBirth(DateTime.now().subtract(const Duration(days: 365 * 10))),
      'dob_invalid': () => WorkerValidators.validateDateOfBirth(DateTime(1900)),
      'gender_required': () => WorkerValidators.validateGender(null),
      'services_required': () => WorkerValidators.validateServices(const []),
    };

    for (final entry in cases.entries) {
      test('${entry.key}: Hindi when Hindi is chosen, same English otherwise', () {
        final key = 'worker.validators.${entry.key}';
        l10n.currentLanguageNotifier.value = FixKaroLocalization.english;
        expect(entry.value(), en(key));
        hindi();
        expect(entry.value(), hi(key));
        expect(entry.value(), isNot(en(key)));
      });
    }

    test('client network errors are in the chosen language, not English only', () async {
      hindi();
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0, 0x49, 0x45, 0x4e, 0x44, 0, 0, 0, 0]);

      final offline = WorkerApiClient(httpClient: MockClient((_) async => throw const SocketException('down')));
      await expectLater(
        offline.uploadFile('job-proof', png),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', hi('err_offline'))),
      );

      final server = WorkerApiClient(
        httpClient: MockClient((_) async => http.Response(
              jsonEncode({'success': false, 'error': {'code': 'X', 'message': 'PrismaClient exploded'}}),
              500,
              headers: {'content-type': 'application/json'},
            )),
      );
      await expectLater(
        server.uploadFile('job-proof', png),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', hi('err_server'))),
      );
    });
  });

  group('2. customer app notices and locale', () {
    testWidgets('maintenance notice is in Hindi and has Check again', (tester) async {
      hindi();
      var checked = 0;
      await tester.pumpWidget(MaterialApp(home: AppMaintenanceView(onCheckAgain: () => checked++)));
      expect(find.text(hi('app.maintenance_title')), findsOneWidget);
      await tester.tap(find.byKey(const Key('app_status_check_again')));
      expect(checked, 1);
    });

    testWidgets('update notice: Hindi, Update now opens the store once, Check again works', (tester) async {
      hindi();
      final opened = <String>[];
      final gate = Completer<bool>();
      var checked = 0;
      await tester.pumpWidget(MaterialApp(
        home: AppUpdateRequiredView(
          updateUrl: Uri.parse('https://example.com/app.apk'),
          onCheckAgain: () => checked++,
          openLink: (url) {
            opened.add(url.toString());
            return gate.future;
          },
        ),
      ));
      expect(find.text(hi('app.update_title')), findsOneWidget);
      await tester.tap(find.byKey(const Key('app_status_update_now')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('app_status_update_now')), warnIfMissed: false);
      await tester.pump();
      expect(opened, ['https://example.com/app.apk']);
      gate.complete(false);
      await tester.pump();
      expect(find.text(hi('app.store_unavailable')), findsOneWidget);
      await tester.tap(find.byKey(const Key('app_status_check_again')));
      expect(checked, 1);
    });

    testWidgets('offline banner is in Hindi', (tester) async {
      hindi();
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AppOfflineBanner())));
      expect(find.text(hi('app.offline_banner')), findsOneWidget);
    });

    test('the app passes a locale and the localization delegates, and has no English-only notice text', () {
      final source = File('lib/app.dart').readAsStringSync();
      expect(source, contains('localizationsDelegates: AppLocalizations.localizationsDelegates'));
      expect(source, contains('supportedLocales: AppLocalizations.supportedLocales'));
      expect(source, contains('locale: Locale(FixKaroLocalization.instance.languageCode)'));
      expect(RegExp(r'''Text\(\s*['"]''').hasMatch(source), isFalse);
    });
  });

  group('3. payment buttons cannot be double-tapped', () {
    // Retry Payment exists only while online payments are on
    setUp(() => FeatureFlagService.instance.setForTesting({'online_payments_enabled': true}));
    tearDown(() => FeatureFlagService.instance.setForTesting({}));

    BookingModel failedBooking() => BookingModel(
          id: 'bk-pay-1',
          service: const PopularService(
            id: 's1', name: 'Tap Repair', description: 'd', price: '₹299', rating: 4.5, duration: '45 mins', categoryId: 'plumbing'),
          address: const UserAddress(id: 'a1', title: 'Home', street: 's', area: 'a', city: 'c', pincode: '474001', isDefault: true),
          recipient: const BookingRecipient(recipientName: 'R', recipientPhone: '+91 98765 43210'),
          date: DateTime.now(),
          timeSlot: '10:00 AM - 12:00 PM',
          status: 'Confirmed',
          basePrice: 299,
          serviceFee: 49,
          tax: 17.4,
          totalPrice: 365.4,
          createdAt: DateTime.now(),
          paymentMethod: 'UPI Online',
          paymentStatus: 'Payment Failed',
        );

    testWidgets('Retry Payment sends one request, is disabled while it runs, and works again after a failure', (tester) async {
      var calls = 0;
      var gate = Completer<bool>();
      await tester.pumpWidget(MaterialApp(
        home: CustomerPaymentStatusView(
          booking: failedBooking(),
          payOnline: (context, booking) {
            calls++;
            return gate.future;
          },
        ),
      ));
      final retry = find.byKey(const Key('payment_status_retry'));
      expect(tester.widget<ElevatedButton>(retry).onPressed, isNotNull);
      await tester.tap(retry);
      await tester.pump();
      expect(tester.widget<ElevatedButton>(retry).onPressed, isNull);
      await tester.tap(retry, warnIfMissed: false);
      await tester.pump();
      expect(calls, 1);
      gate.complete(false);
      await tester.pump();
      expect(tester.widget<ElevatedButton>(retry).onPressed, isNotNull);
      gate = Completer<bool>();
      await tester.tap(retry);
      await tester.pump();
      expect(calls, 2);
      gate.complete(false);
      await tester.pump();
    });

    testWidgets('leaving the screen while a payment runs does not crash when it ends', (tester) async {
      final gate = Completer<bool>();
      await tester.pumpWidget(MaterialApp(
        home: CustomerPaymentStatusView(booking: failedBooking(), payOnline: (c, b) => gate.future),
      ));
      await tester.tap(find.byKey(const Key('payment_status_retry')));
      await tester.pump();
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      gate.complete(false);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    test('the tracking screen pay buttons use the same guard', () {
      final source = File('lib/features/booking/presentation/active_booking_tracking_screen.dart').readAsStringSync();
      expect(source, contains("key: const Key('tracking_pay_online')"));
      expect(source, contains("key: const Key('tracking_retry_payment')"));
      expect(source.split('_payBusy ? null').length - 1, 2);
      expect(source.contains('payOnlineForBooking(\n                                          context,'), isFalse);
    });
  });

  group('4. dead ends', () {
    testWidgets('worker force-update screen has Update now and Check again', (tester) async {
      hindi();
      final opened = <String>[];
      var checked = 0;
      await tester.pumpWidget(MaterialApp(
        home: WorkerMaintenanceScreen(
          isForceUpdate: true,
          onRetry: () => checked++,
          updateUrl: Uri.parse('https://example.com/partner.apk'),
          openLink: (url) async {
            opened.add(url.toString());
            return true;
          },
        ),
      ));
      await tester.tap(find.byKey(const Key('worker_update_now')));
      await tester.pump();
      expect(opened, ['https://example.com/partner.apk']);
      await tester.tap(find.byKey(const Key('worker_check_again')));
      expect(checked, 1);
      expect(find.text(hi('app.update_now')), findsOneWidget);
    });

    testWidgets('empty cart opened as a Home tab: Explore services switches tab', (tester) async {
      var switched = 0;
      await tester.pumpWidget(MaterialApp(home: CartScreen(onExplorePressed: () => switched++)));
      await tester.pump();
      final explore = find.byKey(const Key('cart_explore_services'));
      expect(explore, findsOneWidget);
      await tester.tap(explore);
      expect(switched, 1);
    });

    test('the Complete Service sheet has a Close button that is locked only while saving', () {
      final source = File('lib/features/worker/presentation/worker_task_details_screen.dart').readAsStringSync();
      final at = source.indexOf("key: const Key('completion_sheet_close')");
      expect(at, greaterThan(0));
      final near = source.substring(at, at + 260);
      expect(near, contains('(isSubmitting || isUploading) ? null'));
    });
  });
}
