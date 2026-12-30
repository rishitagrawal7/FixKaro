import 'dart:async';

import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_fallback_dialog.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login_section.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fallback implements TruecallerFallbackGateway {
  TruecallerFallbackInput? input;
  TruecallerFallbackProblem? nextFailure;
  int requests = 0;
  int confirmations = 0;
  bool confirmed = true;
  Completer<Duration>? hold;
  Completer<TruecallerFallbackProof>? heldProof;

  @override
  bool get available => true;

  @override
  Future<Duration> requestCode(TruecallerFallbackInput details) async {
    requests++;
    input = details;
    if (nextFailure case final problem?) {
      throw TruecallerFallbackFailure(problem);
    }
    final pending = hold;
    if (pending != null) return pending.future;
    return const Duration(seconds: 3);
  }

  @override
  Future<TruecallerFallbackProof> verifyCode(String code) async {
    if (code != '4321') {
      throw const TruecallerFallbackFailure(
        TruecallerFallbackProblem.wrongCode,
      );
    }
    final pending = heldProof;
    if (pending != null) return pending.future;
    return const TruecallerFallbackProof(
      accessToken: 'test-proof',
      requestNonce: 'test-nonce',
    );
  }

  @override
  Future<bool> confirmWithServer(
    TruecallerFallbackProof proof, {
    required bool Function() canInstall,
  }) async {
    expect(canInstall(), isTrue);
    expect(proof.requestNonce, 'test-nonce');
    confirmations++;
    return confirmed;
  }
}

class _OneTap implements TruecallerGateway {
  const _OneTap(this.sdkStatus);
  final TruecallerSdkStatus sdkStatus;

  @override
  Future<TruecallerSdkStatus> status() async => sdkStatus;

  @override
  Future<TruecallerAuthResult> authorize({required String state}) async =>
      const TruecallerAuthCancelled();
}

void main() {
  const send = Key('tc_fallback_send');
  const resend = Key('tc_fallback_resend');
  const verify = Key('tc_fallback_verify');
  const normalOtp = Key('tc_fallback_normal_otp');

  Future<void> open(
    WidgetTester tester,
    TruecallerFallbackGateway gateway, {
    ValueChanged<bool?>? result,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final choice = await showDialog<bool>(
                  context: context,
                  builder: (_) => TruecallerFallbackDialog(
                    gateway: gateway,
                    clock: tester.binding.clock.now,
                  ),
                );
                result?.call(choice);
              },
              child: const Text('Open test'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open test'));
    await tester.pumpAndSettle();
  }

  Future<void> enterDetails(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const Key('tc_fallback_phone')),
      '9000000000',
    );
    await tester.enterText(
      find.byKey(const Key('tc_fallback_first_name')),
      'Partner',
    );
    await tester.tap(find.byKey(send));
    await tester.pumpAndSettle();
  }

  Future<void> enterCode(WidgetTester tester, String code) async {
    await tester.enterText(find.byKey(const Key('tc_fallback_code')), code);
    await tester.tap(find.byKey(verify));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'default off and enabled production choice returns to normal OTP',
    (tester) async {
      final flags = FeatureFlagService.instance;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() {
        flags.setForTesting({});
        debugDefaultTargetPlatformOverride = null;
      });

      var signedIn = false;
      Widget app() => MaterialApp(
        home: Scaffold(
          body: TruecallerLoginSection(
            key: UniqueKey(),
            flow: TruecallerLoginFlow(
              gateway: TcSdkGateway(),
              fetchState: () async => throw StateError('one-tap must stay off'),
              verify:
                  ({
                    required authorizationCode,
                    required state,
                    required codeVerifier,
                  }) async => throw StateError('one-tap must stay off'),
            ),
            onSignedIn: () => signedIn = true,
          ),
        ),
      );
      flags.setForTesting({});
      await tester.pumpWidget(app());
      expect(find.byKey(const Key('choose_truecaller_fallback')), findsNothing);

      flags.setForTesting({truecallerFallbackFlagKey: true});
      await tester.pumpWidget(app());
      await tester.tap(find.byKey(const Key('choose_truecaller_fallback')));
      await tester.pumpAndSettle();
      expect(find.text(tr('truecaller.fallback.unavailable')), findsOneWidget);
      expect(find.byKey(const Key('tc_fallback_phone')), findsNothing);
      await tester.tap(find.byKey(normalOtp));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(signedIn, isFalse);
    },
  );

  for (final status in [
    TruecallerSdkStatus.usable,
    TruecallerSdkStatus.notUsable,
  ]) {
    testWidgets(
      'one-tap ${status.name} reveals fallback after missing or decline',
      (tester) async {
        final flags = FeatureFlagService.instance;
        flags.setForTesting({
          truecallerFlagKey: true,
          truecallerFallbackFlagKey: true,
        });
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() {
          flags.setForTesting({});
          debugDefaultTargetPlatformOverride = null;
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TruecallerLoginSection(
                flow: TruecallerLoginFlow(
                  gateway: _OneTap(status),
                  fetchState: () async => 'test-state',
                  verify:
                      ({
                        required authorizationCode,
                        required state,
                        required codeVerifier,
                      }) async => fail(
                        'One-tap authorization was declined or unavailable',
                      ),
                ),
                onSignedIn: () =>
                    fail('A declined or missing SDK cannot sign in'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final choice = find.byKey(const Key('choose_truecaller_fallback'));
        if (status == TruecallerSdkStatus.usable) {
          expect(choice, findsNothing);
          await tester.tap(
            find.byKey(const Key('continue_with_truecaller_btn')),
          );
          await tester.pumpAndSettle();
        }
        expect(choice, findsOneWidget);
      },
    );
  }

  testWidgets(
    'validates phone and name before requesting, then uses the SDK TTL',
    (tester) async {
      final gateway = _Fallback();
      await open(tester, gateway);
      await tester.tap(find.byKey(send));
      await tester.pumpAndSettle();
      expect(find.text(tr('truecaller.fallback.phone_error')), findsOneWidget);
      expect(find.text(tr('truecaller.fallback.name_error')), findsOneWidget);
      expect(gateway.requests, 0);

      await enterDetails(tester);
      expect(gateway.input?.phone, '9000000000');
      expect(gateway.input?.firstName, 'Partner');
      expect(tester.widget<TextButton>(find.byKey(resend)).onPressed, isNull);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(tr('truecaller.fallback.expired')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(verify)).onPressed, isNull);
      await tester.tap(find.byKey(resend));
      await tester.pumpAndSettle();
      expect(gateway.requests, 2);
    },
  );

  testWidgets('wrong code and unconfirmed proof leave the user signed out', (
    tester,
  ) async {
    final gateway = _Fallback()..confirmed = false;
    bool? outcome;
    await open(tester, gateway, result: (value) => outcome = value);
    await enterDetails(tester);
    await enterCode(tester, '1111');
    expect(find.text(tr('truecaller.fallback.wrong')), findsOneWidget);
    expect(gateway.confirmations, 0);
    await enterCode(tester, '4321');
    expect(find.text(tr('truecaller.fallback.refused')), findsOneWidget);
    expect(gateway.confirmations, 1);
    expect(outcome, isNull);
    expect(find.byKey(normalOtp), findsOneWidget);
  });

  testWidgets('a provider code signs in only after the server confirms', (
    tester,
  ) async {
    final gateway = _Fallback();
    bool? outcome;
    await open(tester, gateway, result: (value) => outcome = value);
    await enterDetails(tester);
    await enterCode(tester, '4321');
    expect(gateway.confirmations, 1);
    expect(outcome, isTrue);
  });

  for (final problem in [
    TruecallerFallbackProblem.offline,
    TruecallerFallbackProblem.limited,
  ]) {
    testWidgets(
      'a request reports ${problem.name} and leaves normal OTP reachable',
      (tester) async {
        final gateway = _Fallback()..nextFailure = problem;
        await open(tester, gateway);
        await enterDetails(tester);
        final key = problem == TruecallerFallbackProblem.offline
            ? 'err_offline'
            : 'truecaller.fallback.limited';
        expect(find.text(tr(key)), findsOneWidget);
        if (problem == TruecallerFallbackProblem.limited) {
          expect(
            tester.widget<FilledButton>(find.byKey(send)).onPressed,
            isNull,
          );
        }
        await tester.tap(find.byKey(normalOtp));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(gateway.confirmations, 0);
      },
    );
  }

  testWidgets(
    'a proof arriving during the close animation cannot start sign-in',
    (tester) async {
      final gateway = _Fallback()
        ..heldProof = Completer<TruecallerFallbackProof>();
      bool? outcome;
      await open(tester, gateway, result: (value) => outcome = value);
      await enterDetails(tester);
      await tester.enterText(find.byKey(const Key('tc_fallback_code')), '4321');
      await tester.tap(find.byKey(verify));
      await tester.pump();
      await tester.tap(find.byKey(normalOtp));
      gateway.heldProof!.complete(
        const TruecallerFallbackProof(
          accessToken: 'late-proof',
          requestNonce: 'test-nonce',
        ),
      );
      await tester.pumpAndSettle();
      expect(outcome, isFalse);
      expect(gateway.confirmations, 0);
      expect(find.text('Open test'), findsOneWidget);
    },
  );

  testWidgets('back cancels while a verification request is still pending', (
    tester,
  ) async {
    final gateway = _Fallback()..hold = Completer<Duration>();
    bool? outcome;
    await open(tester, gateway, result: (value) => outcome = value);
    await tester.enterText(
      find.byKey(const Key('tc_fallback_phone')),
      '9000000000',
    );
    await tester.enterText(
      find.byKey(const Key('tc_fallback_first_name')),
      'Partner',
    );
    await tester.tap(find.byKey(send));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    gateway.hold!.complete(const Duration(seconds: 3));
    await tester.pump();
    expect(outcome, isFalse);
    expect(gateway.confirmations, 0);
    expect(tester.takeException(), isNull);
  });
}
