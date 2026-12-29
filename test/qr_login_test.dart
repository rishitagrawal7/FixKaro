import 'dart:async';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/auth/qr/qr_login.dart';
import 'package:fixkaro_app/features/auth/qr/qr_scan_screen.dart';
import 'package:fixkaro_app/features/auth/qr/web_qr_login_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _id = 'AbCdEfGhIjKlMnOpQrStUv';
const _secret = 'ZyXwVuTsRqPoNmLkJiHgFeDcBa123456';

class _WebApi implements QrWebApi {
  _WebApi(this.polls);
  final List<Object> polls; // a Map answer, or an exception to throw
  int created = 0;
  int polled = 0;
  Object? createError;

  @override
  Future<Map<String, dynamic>> createPairing() async {
    if (createError != null) throw createError!;
    created++;
    return {'qrPayload': 'fixkaro-qr:1:$_id:$_secret', 'pollSecret': 'poll-secret-0123456789abcdef', 'matchCode': '482', 'expiresInSeconds': 120};
  }

  @override
  Future<Map<String, dynamic>> poll({required String pairingId, required String pollSecret}) async {
    expectSync(pairingId, _id); // called from a timer, possibly during a pump
    expectSync(pollSecret, 'poll-secret-0123456789abcdef');
    final next = polls[polled < polls.length ? polled : polls.length - 1];
    polled++;
    if (next is Map<String, dynamic>) return next;
    throw next;
  }
}

class _AppApi implements QrAppApi {
  _AppApi({this.previewError, this.approveError});
  Object? previewError;
  Object? approveError;
  String? approvedWith;

  @override
  Future<Map<String, dynamic>> preview(QrPayload payload) async {
    if (previewError != null) throw previewError!;
    return {'browser': 'Chrome on Windows', 'location': 'Gwalior, IN', 'requestedAt': DateTime.now().toIso8601String(), 'expiresAt': DateTime.now().toIso8601String()};
  }

  @override
  Future<void> approve(QrPayload payload, String code) async {
    approvedWith = code;
    if (approveError != null) throw approveError!;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FeatureFlagService.instance.setForTesting({qrWebFlagKey: true}));
  tearDown(() => FeatureFlagService.instance.setForTesting({}));

  group('the QR payload', () {
    test('accepts only fixkaro-qr version 1 with an id and a secret', () {
      final ok = QrPayload.parse('fixkaro-qr:1:$_id:$_secret');
      expect([ok?.pairingId, ok?.secret], [_id, _secret]);
      for (final bad in [null, '', 'https://example.com/x', 'fixkaro-qr:2:$_id:$_secret', 'fixkaro-qr:1:short:$_secret', 'fixkaro-qr:1:$_id', 'fixkaro-qr:1:$_id:$_secret:extra', 'fixkaro-qr:1:$_id:bad secret!!bad secret!!']) {
        expect(QrPayload.parse(bad), isNull, reason: '$bad');
      }
    });
  });

  // These run on the test's fake clock: with real sleeps a busy machine stalled past the wait
  // before the second check had run, and the state was still `waiting`.
  group('the website side', () {
    testWidgets('waits, then signs in once on approval', (tester) async {
      final signedIn = <Map<String, dynamic>>[];
      final api = _WebApi([
        {'status': 'PENDING'},
        {'status': 'APPROVED', 'user': {'id': 'u1'}, 'tokens': {'accessToken': 'a', 'refreshToken': 'r'}},
      ]);
      final c = QrWebLoginController(api: api, pollEvery: const Duration(milliseconds: 10), signIn: (d) async => signedIn.add(d));
      await c.start();
      expect([c.state, c.matchCode, c.qrData], [QrWebState.waiting, '482', 'fixkaro-qr:1:$_id:$_secret']);
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.state, QrWebState.signedIn);
      expect(signedIn, hasLength(1));
      expect(api.polled, 2); // it stops asking once signed in
      c.dispose();
    });

    testWidgets('expired, too-many-requests, a dropped connection and a failed start each behave', (tester) async {
      final expired = QrWebLoginController(api: _WebApi([{'status': 'EXPIRED'}]), pollEvery: const Duration(milliseconds: 10), signIn: (_) async {});
      await expired.start();
      await tester.pump(const Duration(milliseconds: 60));
      expect(expired.state, QrWebState.expired);
      expired.dispose();

      final limited = QrWebLoginController(
        api: _WebApi([const ApiException(code: 'TOO_MANY_REQUESTS', message: 'x', statusCode: 429), {'status': 'PENDING'}]),
        pollEvery: const Duration(milliseconds: 10), signIn: (_) async {},
      );
      await limited.start();
      await tester.pump(const Duration(milliseconds: 60));
      expect(limited.state, QrWebState.waiting);
      limited.dispose();

      final dropped = QrWebLoginController(api: _WebApi([Exception('socket'), {'status': 'PENDING'}]), pollEvery: const Duration(milliseconds: 10), signIn: (_) async {});
      await dropped.start();
      await tester.pump(const Duration(milliseconds: 60));
      expect(dropped.state, QrWebState.waiting);
      dropped.dispose();

      final failed = QrWebLoginController(api: _WebApi([])..createError = const ApiException(code: 'LOGIN_METHOD_UNAVAILABLE', message: 'x', statusCode: 404), signIn: (_) async {});
      await failed.start();
      expect(failed.state, QrWebState.failed);
      failed.dispose();
    });
  });

  group('the website panel', () {
    Future<void> pump(WidgetTester tester, QrWebLoginController c, VoidCallback onSignedIn) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: WebQrLoginPanel(controller: c, onSignedIn: onSignedIn)))));
      await tester.pump();
    }

    testWidgets('hidden while the flag is off', (tester) async {
      FeatureFlagService.instance.setForTesting({});
      await pump(tester, QrWebLoginController(api: _WebApi([{'status': 'PENDING'}]), signIn: (_) async {}), () {});
      expect(find.byKey(const Key('web_qr_login_btn')), findsNothing);
    });

    testWidgets('shows the QR and the number to type, then signs in when approved', (tester) async {
      var signedIn = 0;
      final api = _WebApi([{'status': 'PENDING'}, {'status': 'APPROVED', 'user': {}, 'tokens': {}}]);
      final c = QrWebLoginController(api: api, pollEvery: const Duration(milliseconds: 50), signIn: (_) async {});
      await pump(tester, c, () => signedIn++);
      expect(find.byKey(const Key('web_qr_login_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('web_qr_login_btn')));
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.byKey(const Key('web_qr_image')), findsOneWidget);
      expect(find.text('482'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      expect(signedIn, 1);
    });

    testWidgets('an expired code offers a new one', (tester) async {
      final api = _WebApi([{'status': 'EXPIRED'}]);
      final c = QrWebLoginController(api: api, pollEvery: const Duration(milliseconds: 20), signIn: (_) async {});
      await pump(tester, c, () {});
      await tester.tap(find.byKey(const Key('web_qr_login_btn')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('web_qr_expired')), findsOneWidget);
      await tester.tap(find.byKey(const Key('web_qr_refresh_btn')));
      await tester.pump(const Duration(milliseconds: 10));
      expect(api.created, 2);
    });
  });

  group('the app confirm screen', () {
    Future<void> open(WidgetTester tester, _AppApi api) async {
      await tester.pumpWidget(MaterialApp(home: QrConfirmScreen(payload: QrPayload.parse('fixkaro-qr:1:$_id:$_secret')!, api: api)));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the browser, a rough place, the time and a warning before anything is approved', (tester) async {
      final api = _AppApi();
      await open(tester, api);
      expect(find.text('Chrome on Windows'), findsOneWidget);
      expect(find.text('Gwalior, IN'), findsOneWidget);
      expect(find.byKey(const Key('qr_confirm_time')), findsOneWidget);
      expect(find.byKey(const Key('qr_confirm_warning')), findsOneWidget);
      expect(api.approvedWith, isNull);
    });

    testWidgets('approving sends the typed number; a wrong number says so and stays', (tester) async {
      final api = _AppApi(approveError: const ApiException(code: 'QR_CODE_MISMATCH', message: 'x', statusCode: 400));
      await open(tester, api);
      await tester.enterText(find.byKey(const Key('qr_confirm_code')), '111');
      await tester.tap(find.byKey(const Key('qr_confirm_approve_btn')));
      await tester.pumpAndSettle();
      expect(api.approvedWith, '111');
      expect(find.text(tr('qr.err_mismatch')), findsOneWidget);
      expect(find.byKey(const Key('qr_confirm_approve_btn')), findsOneWidget);
      api.approveError = null;
      await tester.enterText(find.byKey(const Key('qr_confirm_code')), '482');
      await tester.tap(find.byKey(const Key('qr_confirm_approve_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('qr_confirm_done')), findsOneWidget);
    });

    testWidgets('a locked or expired code ends it: a message, and no way to approve', (tester) async {
      for (final code in ['QR_LOCKED', 'QR_INVALID_OR_EXPIRED']) {
        final api = _AppApi(approveError: ApiException(code: code, message: 'x', statusCode: 403));
        await open(tester, api);
        await tester.enterText(find.byKey(const Key('qr_confirm_code')), '111');
        await tester.tap(find.byKey(const Key('qr_confirm_approve_btn')));
        await tester.pumpAndSettle();
        expect(find.text(tr(code == 'QR_LOCKED' ? 'qr.err_locked' : 'qr.err_expired')), findsOneWidget);
        expect(find.byKey(const Key('qr_confirm_approve_btn')), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a code that is not valid when scanned shows a message and no approve button', (tester) async {
      await open(tester, _AppApi(previewError: const ApiException(code: 'QR_INVALID_OR_EXPIRED', message: 'x', statusCode: 404)));
      expect(find.text(tr('qr.err_expired')), findsOneWidget);
      expect(find.byKey(const Key('qr_confirm_approve_btn')), findsNothing);
    });

    testWidgets('no internet says so', (tester) async {
      await open(tester, _AppApi(previewError: const ApiException(code: 'NO_INTERNET', message: 'x', statusCode: 0)));
      expect(find.text(tr('err_offline')), findsOneWidget);
    });
  });
}
