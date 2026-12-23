import 'dart:io';

import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/widgets/legal_consent.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String src(String path) => File(path).readAsStringSync();

/// PRIVACY_DATAFLOW_AUDIT.md, Agent 1 items: policy links, 18+ at sign-up, reasons before permission prompts.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> freshStorage(WidgetTester tester) => tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await FixKaroStorageService.instance.init();
      });

  testWidgets('PV-08: customer sign-in cannot send an OTP until "18 or older" is ticked; it is remembered', (tester) async {
    await freshStorage(tester);
    await tester.pumpWidget(const MaterialApp(home: CustomerLoginScreen()));
    await tester.pump();
    ElevatedButton submit() => tester.widget<ElevatedButton>(find.byKey(const Key('customer_login_submit')));
    expect(submit().onPressed, isNull);
    await tester.ensureVisible(find.byKey(const Key('age_18_confirm')));
    await tester.tap(find.byKey(const Key('age_18_confirm')));
    await tester.pump();
    expect(submit().onPressed, isNotNull);
    expect(AgeDeclaration.declared, isTrue);
    // Unticking takes it back
    await tester.tap(find.byKey(const Key('age_18_confirm')));
    await tester.pump();
    expect(submit().onPressed, isNull);
    expect(AgeDeclaration.declared, isFalse);
    // The checkout sign-in gate has the same rule
    final gate = src('lib/features/profile/presentation/customer_auth_gate.dart');
    expect(gate, contains('AgeDeclarationTile('));
    expect(gate, contains('(_isSubmitting || (!_otpSent && !_age))'));
  });

  testWidgets('PV-03 / PV-10: the privacy and terms links open the in-app text', (tester) async {
    await freshStorage(tester);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: LegalLinks()))));
    await tester.tap(find.byKey(const Key('legal_privacy_link')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('legal_draft_notice')), findsOneWidget);
    final login = src('lib/features/profile/presentation/customer_login_screen.dart');
    expect(login, isNot(contains('https://fixkaro.in/privacy')), reason: 'that path is not served');
    expect(login, isNot(contains('https://fixkaro.in/terms')));
    for (final f in [
      'lib/features/worker/presentation/worker_login_screen.dart',
      'lib/features/worker/presentation/worker_registration_screen.dart',
      'lib/features/worker/presentation/worker_profile_view.dart',
      'lib/features/profile/presentation/customer_auth_gate.dart',
    ]) {
      expect(src(f), contains('LegalLinks()'), reason: f);
    }
    expect(src('lib/features/profile/presentation/profile_screen.dart'), contains('showPrivacyPolicy(context)'));
  });

  testWidgets('PV-04: a reason comes before the permission prompt; "Not now" means no prompt; agreeing is asked once', (tester) async {
    await freshStorage(tester);
    await tester.pumpWidget(MaterialApp(navigatorKey: FixKaroApp.navigatorKey, home: const Scaffold()));
    final results = <bool>[];
    Future<void> ask() async {
      final f = explainPermission(PermissionReason.notifications, waitForScreen: Duration.zero);
      await tester.pumpAndSettle();
      if (find.byKey(const Key('permission_reason_notifications')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(Key(results.isEmpty ? 'permission_reason_no' : 'permission_reason_yes')));
        await tester.pumpAndSettle();
      }
      results.add(await f);
    }

    await ask();
    expect(results, [false]);
    await ask();
    expect(results, [false, true]);
    await ask();
    expect(results, [false, true, true]);
    expect(find.byKey(const Key('permission_reason_notifications')), findsNothing);

    for (final f in [
      'lib/features/profile/services/customer_fcm_service.dart',
      'lib/features/worker/services/worker_fcm_service.dart',
    ]) {
      expect(src(f), contains('await explainPermission(PermissionReason.notifications)'), reason: f);
    }
    expect(src('lib/features/home/data/location_service_platform.dart'), contains('explainPermission(PermissionReason.customerLocation)'));
    expect(src('lib/main.dart'), isNot(contains('CustomerFcmService.instance.initialize()')),
        reason: 'no notification prompt before the customer signs in');
  });
}
