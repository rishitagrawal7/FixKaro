import 'dart:convert';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/step_up_coordinator.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/auth/step_up/step_up_dialog.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Gateway implements TruecallerGateway {
  _Gateway(this.sdk, [this.result = const TruecallerAuthCancelled()]);
  final TruecallerSdkStatus sdk;
  final TruecallerAuthResult result;

  @override
  Future<TruecallerSdkStatus> status() async => sdk;

  @override
  Future<TruecallerAuthResult> authorize({required String state}) async => result;
}

class _Api implements StepUpApi {
  Object? otpRequestError;
  Object? verifyError;
  Object? otpVerifyError;
  final calls = <String>[];

  @override
  Future<String> truecallerState(String purpose) async {
    calls.add('state:$purpose');
    return 'state-1';
  }

  @override
  Future<String> truecallerVerify({required String purpose, required String authorizationCode, required String state, required String codeVerifier}) async {
    calls.add('verify:$purpose:$state');
    if (verifyError != null) throw verifyError!;
    return 'proof-from-truecaller';
  }

  @override
  Future<void> otpRequest(String purpose) async {
    calls.add('otp-request:$purpose');
    if (otpRequestError != null) throw otpRequestError!;
  }

  @override
  Future<String> otpVerify(String purpose, String otp) async {
    calls.add('otp-verify:$purpose:$otp');
    if (otpVerifyError != null) throw otpVerifyError!;
    return 'proof-from-otp';
  }
}

http.Response _json(Map<String, dynamic> body, int status) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _stepUp(String code, [String purpose = 'BANK']) =>
    {'success': false, 'error': {'code': code, 'message': 'confirm', 'purpose': purpose, 'requestId': 'r1'}};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FixKaroStorageService storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = FixKaroStorageService.instance;
    await storage.init();
    await storage.saveAuthTokens(accessToken: 'jwt', refreshToken: 'refresh');
    StepUpCoordinator.prompt = null;
    FeatureFlagService.instance.setForTesting({});
  });
  tearDown(() {
    StepUpCoordinator.prompt = null;
    FeatureFlagService.instance.setForTesting({});
  });

  group('the app asks for confirmation only when the server does', () {
    test('flag off: the request goes through once, no prompt, no proof header', () async {
      var prompts = 0;
      StepUpCoordinator.prompt = (purpose, {required worker}) async {
        prompts++;
        return 'proof';
      };
      final seen = <Map<String, String>>[];
      final client = ApiClient(
        storage: storage,
        httpClient: MockClient((request) async {
          seen.add(request.headers);
          return _json({'success': true, 'data': {'ok': true}}, 200);
        }),
      );
      await client.post('http://localhost/api/v1/worker/payments/methods', body: {'type': 'UPI'});
      expect(prompts, 0);
      expect(seen, hasLength(1));
      expect(seen.single.containsKey('x-step-up-proof'), isFalse);
    });

    test('flag on: asks once for the purpose the server named, then sends the same request again with the proof', () async {
      String? askedPurpose;
      bool? askedAsWorker;
      var prompts = 0;
      StepUpCoordinator.prompt = (purpose, {required worker}) async {
        prompts++;
        askedPurpose = purpose;
        askedAsWorker = worker;
        return 'proof-abc-0123456789012345';
      };
      final proofs = <String?>[];
      final client = ApiClient(
        storage: storage,
        httpClient: MockClient((request) async {
          proofs.add(request.headers['x-step-up-proof']);
          return request.headers['x-step-up-proof'] == null
              ? _json(_stepUp('STEP_UP_REQUIRED'), 403)
              : _json({'success': true, 'data': {'saved': true}}, 200);
        }),
      );
      final data = await client.post('http://localhost/api/v1/worker/payments/methods', body: {'type': 'UPI'});
      expect(data, {'saved': true});
      expect(proofs, [null, 'proof-abc-0123456789012345']);
      expect([prompts, askedPurpose, askedAsWorker], [1, 'BANK', false]);
      // The proof is for that one retry only
      expect(StepUpCoordinator.activeProof, isNull);
      await client.get('http://localhost/api/v1/profile');
      expect(proofs[2], isNull); // a later request starts without the proof (and is asked for it again)
    });

    test('backing out leaves the server\'s answer as the error, and nothing is retried', () async {
      var calls = 0;
      StepUpCoordinator.prompt = (purpose, {required worker}) async => null;
      final client = ApiClient(
        storage: storage,
        httpClient: MockClient((request) async {
          calls++;
          return _json(_stepUp('STEP_UP_REQUIRED', 'PAYOUT'), 403);
        }),
      );
      await expectLater(
        client.post('http://localhost/api/v1/worker/payouts/request', body: {'amountPaise': 100}),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'STEP_UP_REQUIRED').having((e) => e.purpose, 'purpose', 'PAYOUT')),
      );
      expect(calls, 1);
    });

    test('a refused proof is not asked for again in a loop, and a browser session gets no prompt', () async {
      var prompts = 0;
      StepUpCoordinator.prompt = (purpose, {required worker}) async {
        prompts++;
        return 'bad-proof-bad-proof-bad-proof';
      };
      var calls = 0;
      final client = ApiClient(
        storage: storage,
        httpClient: MockClient((request) async {
          calls++;
          return _json(_stepUp('STEP_UP_INVALID'), 403);
        }),
      );
      await expectLater(client.delete('http://localhost/api/v1/profile'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'STEP_UP_INVALID')));
      expect([prompts, calls], [1, 2]);

      prompts = 0;
      final web = ApiClient(storage: storage, httpClient: MockClient((request) async => _json(_stepUp('STEP_UP_UNAVAILABLE_ON_WEB'), 403)));
      await expectLater(web.delete('http://localhost/api/v1/profile'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'STEP_UP_UNAVAILABLE_ON_WEB')));
      expect(prompts, 0);
    });

    test('other 403 errors are untouched', () async {
      var prompts = 0;
      StepUpCoordinator.prompt = (purpose, {required worker}) async {
        prompts++;
        return 'x';
      };
      final client = ApiClient(
        storage: storage,
        httpClient: MockClient((request) async => _json({'success': false, 'error': {'code': 'FORBIDDEN', 'message': 'no'}}, 403)),
      );
      await expectLater(client.get('http://localhost/api/v1/x'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'FORBIDDEN')));
      expect(prompts, 0);
    });
  });

  group('the device is named on every request, including a refresh', () {
    test('same device id each time, a label, and the refresh carries it too', () async {
      final seen = <String, Map<String, String>>{};
      final client = ApiClient(
        storage: storage,
        httpClient: MockClient((request) async {
          seen[request.url.path] = request.headers;
          if (request.url.path.endsWith('/auth/refresh')) {
            return _json({'success': true, 'data': {'accessToken': 'a2', 'refreshToken': 'r2'}}, 200);
          }
          return seen.length == 1 ? _json({'success': false, 'error': {'code': 'TOKEN_EXPIRED', 'message': 'x'}}, 401) : _json({'success': true, 'data': {}}, 200);
        }),
      );
      await client.get('http://localhost/api/v1/profile');
      final id = seen['/api/v1/profile']!['x-device-id'];
      expect(id, isNotNull);
      expect(id!.length, greaterThanOrEqualTo(8));
      expect(seen['/api/v1/profile']!['x-device-label'], isNotEmpty);
      expect(seen['/api/v1/auth/refresh']!['x-device-id'], id);
      expect(DeviceIdentity.id(storage), id);
    });
  });

  group('the confirmation dialog', () {
    Future<String?> open(WidgetTester tester, _Api api, _Gateway gateway, {String purpose = 'BANK', bool truecallerFlag = false}) async {
      FeatureFlagService.instance.setForTesting({truecallerFlagKey: truecallerFlag});
      String? result = 'not-closed';
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showDialog<String>(context: context, builder: (_) => StepUpDialog(purpose: purpose, api: api, gateway: gateway)),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('says what it is for, offers the OTP, and returns the proof from a correct OTP', (tester) async {
      final api = _Api();
      await open(tester, api, _Gateway(TruecallerSdkStatus.notUsable), purpose: 'PAYOUT');
      expect(find.text(tr('step_up.body_payout')), findsOneWidget);
      expect(find.byKey(const Key('step_up_truecaller_btn')), findsNothing);
      await tester.tap(find.byKey(const Key('step_up_send_otp_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('step_up_otp_field')), '123456');
      await tester.tap(find.byKey(const Key('step_up_confirm_btn')));
      await tester.pumpAndSettle();
      expect(api.calls, ['otp-request:PAYOUT', 'otp-verify:PAYOUT:123456']);
      expect(find.byKey(const Key('step_up_dialog')), findsNothing);
    });

    testWidgets('a wrong OTP and an unavailable OTP each get their own message', (tester) async {
      final api = _Api()..otpVerifyError = const ApiException(code: 'INVALID_OTP', message: 'x', statusCode: 400);
      await open(tester, api, _Gateway(TruecallerSdkStatus.notUsable));
      await tester.tap(find.byKey(const Key('step_up_send_otp_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('step_up_otp_field')), '000000');
      await tester.tap(find.byKey(const Key('step_up_confirm_btn')));
      await tester.pumpAndSettle();
      expect(find.text(tr('step_up.otp_wrong')), findsOneWidget);
      expect(find.byKey(const Key('step_up_dialog')), findsOneWidget);
    });

    testWidgets('OTP not offered by the server says so', (tester) async {
      final api = _Api()..otpRequestError = const ApiException(code: 'STEP_UP_OTP_UNAVAILABLE', message: 'x', statusCode: 404);
      await open(tester, api, _Gateway(TruecallerSdkStatus.notUsable));
      await tester.tap(find.byKey(const Key('step_up_send_otp_btn')));
      await tester.pumpAndSettle();
      expect(find.text(tr('step_up.otp_unavailable')), findsOneWidget);
    });

    testWidgets('Truecaller is offered when it can work, and says so when it cannot', (tester) async {
      await open(tester, _Api(), _Gateway(TruecallerSdkStatus.usable), truecallerFlag: true);
      expect(find.byKey(const Key('step_up_truecaller_btn')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await open(tester, _Api(), _Gateway(TruecallerSdkStatus.notUsable), truecallerFlag: true);
      expect(find.byKey(const Key('step_up_truecaller_unavailable')), findsOneWidget);
      expect(find.byKey(const Key('step_up_send_otp_btn')), findsOneWidget);
    });

    testWidgets('Truecaller success returns the proof; cancel and failure keep the dialog with a message', (tester) async {
      final api = _Api();
      await open(tester, api, _Gateway(TruecallerSdkStatus.usable, TruecallerAuthSuccess(authorizationCode: 'code-12345678', state: 'state-1', codeVerifier: 'v' * 43)), truecallerFlag: true);
      await tester.tap(find.byKey(const Key('step_up_truecaller_btn')));
      await tester.pumpAndSettle();
      expect(api.calls, ['state:BANK', 'verify:BANK:state-1']);
      expect(find.byKey(const Key('step_up_dialog')), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await open(tester, _Api(), _Gateway(TruecallerSdkStatus.usable), truecallerFlag: true);
      await tester.tap(find.byKey(const Key('step_up_truecaller_btn')));
      await tester.pumpAndSettle();
      expect(find.text(tr('truecaller.cancelled')), findsOneWidget);
      expect(find.byKey(const Key('step_up_dialog')), findsOneWidget);
    });

    testWidgets('Truecaller down (503 TRUECALLER_UNAVAILABLE) says so, not "could not confirm"', (tester) async {
      final api = _Api()
        ..verifyError = const ApiException(code: 'TRUECALLER_UNAVAILABLE', message: 'down', statusCode: 503, retryAfterSeconds: 30);
      await open(tester, api, _Gateway(TruecallerSdkStatus.usable, TruecallerAuthSuccess(authorizationCode: 'code-12345678', state: 'state-1', codeVerifier: 'v' * 43)), truecallerFlag: true);
      await tester.tap(find.byKey(const Key('step_up_truecaller_btn')));
      await tester.pumpAndSettle();
      expect(find.text(tr('truecaller.unavailable')), findsOneWidget);
      expect(find.text(tr('step_up.truecaller_failed')), findsNothing);
      expect(find.byKey(const Key('step_up_send_otp_btn')), findsOneWidget);
    });

    testWidgets('cancel closes it with no proof', (tester) async {
      await open(tester, _Api(), _Gateway(TruecallerSdkStatus.notUsable));
      await tester.tap(find.byKey(const Key('step_up_cancel_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('step_up_dialog')), findsNothing);
    });
  });
}
