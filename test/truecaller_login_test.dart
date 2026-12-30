import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login_section.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_login_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_login_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGateway implements TruecallerGateway {
  _FakeGateway({this.sdk = TruecallerSdkStatus.usable, this.result = const TruecallerAuthCancelled()});
  TruecallerSdkStatus sdk;
  TruecallerAuthResult result;
  int authorized = 0;
  String? stateSeen;

  @override
  Future<TruecallerSdkStatus> status() async => sdk;

  @override
  Future<TruecallerAuthResult> authorize({required String state}) async {
    authorized++;
    stateSeen = state;
    return result;
  }
}

/// 1-tap Truecaller login: what is shown on Android, iOS and web, and what each failure says.
void main() {
  const apiNetwork = ApiException(code: 'NETWORK_ERROR', message: 'offline', statusCode: 0);
  const apiTimeout = ApiException(code: 'NETWORK_TIMEOUT', message: 'slow', statusCode: 0);
  const apiCustomerNumber = ApiException(code: 'PHONE_REGISTERED_AS_CUSTOMER', message: 'customer', statusCode: 409);
  const apiWorkerNumber = ApiException(code: 'PHONE_REGISTERED_AS_WORKER', message: 'worker', statusCode: 409);
  const apiRefused = ApiException(code: 'TRUECALLER_VERIFICATION_FAILED', message: 'no', statusCode: 401);

  setUp(() => FeatureFlagService.instance.setForTesting({truecallerFlagKey: true}));
  tearDown(() {
    FeatureFlagService.instance.setForTesting({});
    debugDefaultTargetPlatformOverride = null;
  });

  var signedIn = 0;
  Map<String, String>? sent;

  TruecallerLoginFlow flowFor(_FakeGateway gateway, {Object? stateError, Object? verifyError}) => TruecallerLoginFlow(
        gateway: gateway,
        fetchState: () async {
          if (stateError != null) throw stateError;
          return 'server-state-1';
        },
        verify: ({required authorizationCode, required state, required codeVerifier}) async {
          sent = {'code': authorizationCode, 'state': state, 'verifier': codeVerifier};
          if (verifyError != null) throw verifyError;
        },
      );

  Future<void> pumpSection(WidgetTester tester, TruecallerLoginFlow flow) async {
    signedIn = 0;
    sent = null;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          const Text('the OTP option stays here'),
          TruecallerLoginSection(flow: flow, onSignedIn: () => signedIn++),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// The real gateway talks to a plugin that is not there in tests; its refusal arrives on the real clock.
  /// [until] waits for that widget, up to 5 seconds, so a loaded machine does not fail the test.
  Future<void> settleRealPlatformCall(WidgetTester tester, {Finder? until}) async {
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      if (until == null || until.evaluate().isNotEmpty) return;
    }
  }

  final button = find.byKey(const Key('continue_with_truecaller_btn'));
  final unavailable = find.byKey(const Key('truecaller_unavailable_message'));
  final failure = find.byKey(const Key('truecaller_error_message'));

  group('where it is shown', () {
    testWidgets('hidden while the flag is off', (tester) async {
      FeatureFlagService.instance.setForTesting({truecallerFlagKey: false});
      await pumpSection(tester, flowFor(_FakeGateway()));
      expect([button.evaluate().length, unavailable.evaluate().length], [0, 0]);
      expect(find.text('the OTP option stays here'), findsOneWidget);
    });

    testWidgets('hidden when the flag is not known at all', (tester) async {
      FeatureFlagService.instance.setForTesting({});
      await pumpSection(tester, flowFor(_FakeGateway()));
      expect([button.evaluate().length, unavailable.evaluate().length], [0, 0]);
    });

    testWidgets('hidden on iOS, even with the flag on', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await pumpSection(tester, flowFor(_FakeGateway()));
        expect([button.evaluate().length, unavailable.evaluate().length], [0, 0]);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('shown on Android with the flag on and Truecaller usable', (tester) async {
      await pumpSection(tester, flowFor(_FakeGateway()));
      expect(button, findsOneWidget);
      expect(find.text(tr('truecaller.button')), findsOneWidget);
      expect(unavailable, findsNothing);
    });
  });

  group('never a silent hide on Android with the flag on', () {
    testWidgets('Truecaller not installed or not usable: says so, OTP option stays', (tester) async {
      await pumpSection(tester, flowFor(_FakeGateway(sdk: TruecallerSdkStatus.notUsable)));
      expect(button, findsNothing);
      expect(unavailable, findsOneWidget);
      expect(find.text('Truecaller app install karein ya OTP se login karein'), findsOneWidget);
      expect(find.text('the OTP option stays here'), findsOneWidget);
    });

    testWidgets('the SDK could not start: says so, OTP option stays', (tester) async {
      await pumpSection(tester, flowFor(_FakeGateway(sdk: TruecallerSdkStatus.error)));
      expect(button, findsNothing);
      expect(find.text(tr('truecaller.sdk_failure')), findsOneWidget);
      expect(find.text('the OTP option stays here'), findsOneWidget);
    });
  });

  group('each failure has its own message', () {
    Future<String> messageAfterTap(WidgetTester tester, TruecallerLoginFlow flow) async {
      await pumpSection(tester, flow);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(signedIn, 0);
      return tester.widget<Text>(failure).data!;
    }

    testWidgets('the person cancelled', (tester) async {
      final shown = await messageAfterTap(tester, flowFor(_FakeGateway(result: const TruecallerAuthCancelled())));
      expect(shown, tr('truecaller.cancelled'));
    });

    testWidgets('no network, before or after the Truecaller screen', (tester) async {
      expect(await messageAfterTap(tester, flowFor(_FakeGateway(), stateError: apiNetwork)), tr('truecaller.no_network'));
      final ok = _FakeGateway(result: const TruecallerAuthSuccess(authorizationCode: 'code-123456', state: 'server-state-1', codeVerifier: 'v'));
      expect(await messageAfterTap(tester, flowFor(ok, verifyError: apiTimeout)), tr('truecaller.no_network'));
    });

    testWidgets('the SDK fails', (tester) async {
      final shown = await messageAfterTap(tester, flowFor(_FakeGateway(result: const TruecallerAuthFailure(0))));
      expect(shown, tr('truecaller.sdk_failure'));
    });

    testWidgets('Truecaller disappears between the check and the tap', (tester) async {
      final shown = await messageAfterTap(tester, flowFor(_FakeGateway(result: const TruecallerAuthNotUsable())));
      expect(shown, tr('truecaller.not_available'));
    });

    testWidgets('our server refuses the code', (tester) async {
      final ok = _FakeGateway(result: const TruecallerAuthSuccess(authorizationCode: 'code-123456', state: 'server-state-1', codeVerifier: 'v'));
      expect(await messageAfterTap(tester, flowFor(ok, verifyError: apiRefused)), tr('truecaller.rejected'));
      expect(await messageAfterTap(tester, flowFor(ok, verifyError: apiCustomerNumber)), tr('truecaller.customer_number'));
      expect(await messageAfterTap(tester, flowFor(ok, verifyError: apiWorkerNumber)), tr('truecaller.worker_number'));
    });

    test('the messages are all different, in English and in Hindi', () {
      for (final language in [FixKaroLocalization.english, FixKaroLocalization.hindi]) {
        final l10n = FixKaroLocalization.instance;
        final before = l10n.currentLanguageNotifier.value;
        l10n.currentLanguageNotifier.value = language;
        final messages = ['cancelled', 'no_network', 'sdk_failure', 'not_available', 'rejected'].map((k) => tr('truecaller.$k')).toList();
        l10n.currentLanguageNotifier.value = before;
        expect(messages.toSet().length, messages.length, reason: '$language');
      }
    });
  });

  testWidgets('success: the code goes to our server with the server\'s own state, then the app signs in', (tester) async {
    final gateway = _FakeGateway(result: const TruecallerAuthSuccess(authorizationCode: 'code-123456', state: 'server-state-1', codeVerifier: 'verifier-abc'));
    await pumpSection(tester, flowFor(gateway));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(gateway.stateSeen, 'server-state-1');
    expect(sent, {'code': 'code-123456', 'state': 'server-state-1', 'verifier': 'verifier-abc'});
    expect(signedIn, 1);
    expect(failure, findsNothing);
  });

  testWidgets('an answer for a different state than the one asked for is not accepted', (tester) async {
    final gateway = _FakeGateway(result: const TruecallerAuthSuccess(authorizationCode: 'code-123456', state: 'someone-elses-state', codeVerifier: 'v'));
    await pumpSection(tester, flowFor(gateway));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(sent, isNull);
    expect(signedIn, 0);
    expect(find.text(tr('truecaller.sdk_failure')), findsOneWidget);
  });

  testWidgets('the customer screen\'s terms line is shown under the button', (tester) async {
    signedIn = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TruecallerLoginSection(flow: flowFor(_FakeGateway()), onSignedIn: () {}, showConsent: true)),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('truecaller_consent')), findsOneWidget);
    expect(find.text(tr('truecaller.consent')), findsOneWidget);
  });

  group('Truecaller error codes', () {
    test('declining is a cancel, a missing Truecaller or unsupported phone is not usable, the rest are failures', () {
      for (final code in [2, 11, 14]) {
        expect(mapTruecallerError(code), isA<TruecallerAuthCancelled>(), reason: '$code');
      }
      for (final code in [5, 16]) {
        expect(mapTruecallerError(code), isA<TruecallerAuthNotUsable>(), reason: '$code');
      }
      for (final code in [0, 7, 10, 12]) {
        expect(mapTruecallerError(code), isA<TruecallerAuthFailure>(), reason: '$code');
      }
    });
  });

  group('on the real login screens', () {
    testWidgets('customer: flag on and no working Truecaller: a message, and the OTP button is still there', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: CustomerLoginScreen()));
      await settleRealPlatformCall(tester, until: find.byKey(const Key('truecaller_unavailable_message')));
      expect(find.text(tr('customer_login.send_otp')), findsOneWidget);
      expect(find.byKey(const Key('truecaller_unavailable_message')), findsOneWidget);
    });

    testWidgets('customer: flag off: nothing about Truecaller, OTP unchanged', (tester) async {
      FeatureFlagService.instance.setForTesting({truecallerFlagKey: false});
      await tester.pumpWidget(const MaterialApp(home: CustomerLoginScreen()));
      await settleRealPlatformCall(tester);
      expect(find.text(tr('customer_login.send_otp')), findsOneWidget);
      expect(find.byKey(const Key('truecaller_unavailable_message')), findsNothing);
      expect(find.byKey(const Key('continue_with_truecaller_btn')), findsNothing);
    });

    testWidgets('worker: flag on and no working Truecaller: a message, and the OTP button is still there', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WorkerLoginScreen()));
      await settleRealPlatformCall(tester, until: find.byKey(const Key('truecaller_unavailable_message')));
      expect(find.text(tr('worker.login.get_otp')), findsOneWidget);
      expect(find.byKey(const Key('truecaller_unavailable_message')), findsOneWidget);
    });

    testWidgets('worker: iOS: no Truecaller, OTP unchanged', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await tester.pumpWidget(const MaterialApp(home: WorkerLoginScreen()));
        await settleRealPlatformCall(tester);
        expect(find.text(tr('worker.login.get_otp')), findsOneWidget);
        expect(find.byKey(const Key('truecaller_unavailable_message')), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
