import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/address_form_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'support/fake_backend.dart';
import 'support/test_catalog.dart';

/// Every screen is scrolled to the end, so rows below the fold are laid out too.
void main() {
  final backend = FakeBackend();
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    backend.reset();
  });
  for (final lang in [FixKaroLocalization.english, FixKaroLocalization.hindi]) {
    testWidgets('summary, address form and tracking fit 360 dp at 1.3 text ($lang)', (tester) => http.runWithClient(() async {
          FixKaroLocalization.instance.setLanguage(lang, saveToProfile: false);
          tester.view.physicalSize = const Size(360, 740);
          tester.view.devicePixelRatio = 1.0;
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          final seen = <String>{};
          var name = '';
          final old = FlutterError.onError;
          FlutterError.onError = (d) {
            final t = d.toString();
            final where = RegExp(r'copy-wt/(lib/\S+)').firstMatch(t)?.group(1);
            if (t.contains('overflowed')) seen.add('$name ${t.split('\n').firstWhere((l) => l.contains('overflowed'))} $where');
          };
          Future<void> show(String n, Widget w) async {
            name = n;
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: w));
            for (var i = 0; i < 10; i++) {
              await tester.pump(const Duration(milliseconds: 150));
            }
            final s = find.byType(Scrollable);
            for (var i = 0; i < 12 && s.evaluate().isNotEmpty; i++) {
              await tester.drag(s.first, const Offset(0, -500), warnIfMissed: false);
              await tester.pump(const Duration(milliseconds: 200));
            }
          }

          const a = UserAddress(id: addressId, title: 'Home', houseFlatNumber: '12A', street: 'Green Avenue', area: 'City Centre', city: 'Gwalior', pincode: '474001');
          await show('summary', BookingSummaryScreen(service: testServices.first, address: a, date: DateTime.now().add(const Duration(days: 2)), timeSlot: '09:00 AM - 11:00 AM'));
          await show('address', const Scaffold(body: AddressFormSheet()));
          final job = backend.addBooking();
          job
            ..status = 'ASSIGNED'
            ..workerId = workerProfileId;
          await show('tracking', ActiveBookingTrackingScreen(bookingId: job.id));
          job.status = 'COMPLETED';
          await show('done', ActiveBookingTrackingScreen(bookingId: job.id));
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 40));
          FlutterError.onError = old;
          tester.view.reset();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          expect(seen, isEmpty);
        }, () => backend.client()));
  }
}
