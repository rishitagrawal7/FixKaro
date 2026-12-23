import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login_section.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_registration_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Gateway implements TruecallerGateway {
  @override
  Future<TruecallerSdkStatus> status() async => TruecallerSdkStatus.usable;

  @override
  Future<TruecallerAuthResult> authorize({required String state}) async =>
      TruecallerAuthSuccess(authorizationCode: 'code-123456', state: state, codeVerifier: 'v');
}

/// The two Flutter contracts from docs/PILOT_REMAINING.md: Truecaller 503 with Retry-After, and the worker photo upload.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String en(String key) => commonStrings['en']![key]!;

  ApiException outage({int? retryAfter}) =>
      ApiException(code: 'TRUECALLER_UNAVAILABLE', message: 'Truecaller is not responding', statusCode: 503, retryAfterSeconds: retryAfter);

  TruecallerLoginFlow flow(Object? verifyError) => TruecallerLoginFlow(
        gateway: _Gateway(),
        fetchState: () async => 'state-1',
        verify: ({required authorizationCode, required state, required codeVerifier}) async {
          if (verifyError != null) throw verifyError;
        },
      );

  group('Truecaller 503 TRUECALLER_UNAVAILABLE', () {
    test('is its own outcome, with the Retry-After seconds, never "could not verify"', () async {
      final outcome = await flow(outage(retryAfter: 30)).run();
      expect(outcome, isA<TruecallerUnavailable>());
      expect((outcome as TruecallerUnavailable).retryAfterSeconds, 30);
    });

    test('a real refusal is still a refusal', () async {
      final outcome = await flow(const ApiException(code: 'TRUECALLER_VERIFICATION_FAILED', message: 'no', statusCode: 401)).run();
      expect(outcome, isA<TruecallerRejected>());
    });

    test('Retry-After header: seconds only', () {
      expect(parseRetryAfter('30'), 30);
      expect(parseRetryAfter(' 5 '), 5);
      expect(parseRetryAfter('Wed, 21 Oct 2026 07:28:00 GMT'), isNull);
      expect(parseRetryAfter('-1'), isNull);
      expect(parseRetryAfter(null), isNull);
    });

    test('the customer API client keeps Retry-After on the error', () async {
      final client = ApiClient(
        httpClient: MockClient((_) async => http.Response(
              jsonEncode({'success': false, 'error': {'code': 'TRUECALLER_UNAVAILABLE', 'message': 'down'}}),
              503,
              headers: {'content-type': 'application/json', 'retry-after': '30'},
            )),
      );
      await expectLater(
        client.post('https://api.example.test/api/v1/auth/truecaller/verify', body: <String, dynamic>{}),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'TRUECALLER_UNAVAILABLE')
            .having((e) => e.statusCode, 'status', 503)
            .having((e) => e.retryAfterSeconds, 'retryAfter', 30)),
      );
    });

    test('the worker API client keeps Retry-After, and the worker sign-in passes the real error on', () async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      final repo = WorkerRepository.forTesting(WorkerApiClient(
        httpClient: MockClient((_) async => http.Response(
              jsonEncode({'success': false, 'error': {'code': 'TRUECALLER_UNAVAILABLE', 'message': 'down'}}),
              503,
              headers: {'content-type': 'application/json', 'retry-after': '45'},
            )),
      ));
      final ok = await repo.signInWithTruecaller(authorizationCode: 'code-123456', state: 's', codeVerifier: 'v');
      expect(ok, isFalse);
      expect(repo.lastLoginError?.statusCode, 503);
      expect(repo.lastLoginError?.retryAfterSeconds, 45);
      final wiring = File('lib/features/auth/truecaller/truecaller_wiring.dart').readAsStringSync();
      expect(wiring, contains('throw WorkerRepository.instance.lastLoginError ??'));
    });

    group('on screen', () {
      setUp(() => FeatureFlagService.instance.setForTesting({truecallerFlagKey: true}));
      tearDown(() {
        FeatureFlagService.instance.setForTesting({});
        debugDefaultTargetPlatformOverride = null;
      });

      Future<void> pump(WidgetTester tester, Object error) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: TruecallerLoginSection(flow: flow(error), onSignedIn: () {}))));
        await tester.pump();
        await tester.tap(find.byKey(const Key('continue_with_truecaller_btn')));
        await tester.pump();
        await tester.pump();
      }

      OutlinedButton button(WidgetTester tester) => tester.widget<OutlinedButton>(find.byKey(const Key('continue_with_truecaller_btn')));

      testWidgets('says Truecaller is unavailable, points to OTP, and waits Retry-After seconds', (tester) async {
        await pump(tester, outage(retryAfter: 30));
        expect(find.text(en('truecaller.unavailable')), findsOneWidget);
        expect(find.text(en('truecaller.rejected')), findsNothing);
        expect(button(tester).onPressed, isNull);
        expect(find.textContaining('30'), findsOneWidget);
        await tester.pump(const Duration(seconds: 29));
        expect(button(tester).onPressed, isNull);
        await tester.pump(const Duration(seconds: 2));
        expect(button(tester).onPressed, isNotNull);
        debugDefaultTargetPlatformOverride = null;
      });

      testWidgets('without Retry-After it still waits (30 s), and a huge value is capped at 5 minutes', (tester) async {
        await pump(tester, outage());
        await tester.pump(const Duration(seconds: 25));
        expect(button(tester).onPressed, isNull);
        await tester.pump(const Duration(seconds: 6));
        expect(button(tester).onPressed, isNotNull);

        await tester.pumpWidget(const SizedBox());
        await pump(tester, outage(retryAfter: 100000));
        await tester.pump(const Duration(seconds: 301));
        expect(button(tester).onPressed, isNotNull);
        debugDefaultTargetPlatformOverride = null;
      });
    });

    test('Hindi text is the Hinglish line from the contract', () {
      expect(commonStrings['hi']!['truecaller.unavailable'], 'Truecaller abhi available nahi, thodi der baad try karein ya OTP use karein');
    });
  });

  group('worker photo upload (avatar)', () {
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, 0x4A, 0x46, 0x49, 0x46, 0, 0, 0, 0, 0, 0]);

    Future<(WorkerRepository, List<http.Request>)> repoWith(http.Response Function(http.Request) answer) async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
      final seen = <http.Request>[];
      final repo = WorkerRepository.forTesting(WorkerApiClient(
        httpClient: MockClient((req) async {
          seen.add(req);
          return answer(req);
        }),
      ))
        ..isLoggedInNotifier.value = true;
      return (repo, seen);
    }

    http.Response json(Object body, int status) =>
        http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

    Future<bool> register(WorkerRepository repo, String? avatarUrl) => repo.completeRegistration(
          name: 'Asha', phone: '9876500011', email: 'a@example.com', avatarUrl: avatarUrl ?? '',
          dateOfBirth: DateTime(1995), gender: 'Female', address: 'Lashkar', city: 'Gwalior', pincode: '474001',
          selectedServices: const ['Plumber'],
        );

    test('the photo is uploaded as kind "avatar" first, and its URL is sent with the registration', () async {
      final (repo, seen) = await repoWith((req) => req.url.path.endsWith('/uploads/avatar')
          ? json({'success': true, 'data': {'url': 'https://cdn.example.test/avatars/u1/a.jpg?sig=1'}}, 201)
          : json({'success': true, 'data': {'fullName': 'Asha'}}, 201));
      final (url, problem) = await uploadWorkerPhoto(repo, '/picked/photo.jpg', (_) async => jpeg);
      expect(problem, isNull);
      expect(url, 'https://cdn.example.test/avatars/u1/a.jpg?sig=1');
      expect(await register(repo, url), isTrue);
      expect(seen.first.url.path, endsWith('/uploads/avatar'));
      expect(seen.first.headers['content-type'], 'image/jpeg');
      final registration = seen.lastWhere((r) => r.body.contains('fullName'));
      expect(jsonDecode(registration.body)['avatarUrl'], url);
    });

    test('a refused photo (413 FILE_TOO_LARGE) does not block registration, and says why', () async {
      final (repo, seen) = await repoWith((req) => req.url.path.endsWith('/uploads/avatar')
          ? json({'success': false, 'error': {'code': 'FILE_TOO_LARGE', 'message': 'too big'}}, 413)
          : json({'success': true, 'data': {'fullName': 'Asha'}}, 201));
      final (url, problem) = await uploadWorkerPhoto(repo, '/picked/photo.jpg', (_) async => jpeg);
      expect(url, isNull);
      expect(problem, 'avatar.too_large');
      expect(await register(repo, url), isTrue);
      final registration = seen.lastWhere((r) => r.body.contains('fullName'));
      expect((jsonDecode(registration.body) as Map).containsKey('avatarUrl'), isFalse);
      expect(en('avatar.too_large'), isNotEmpty);
    });

    test('offline: the photo is not reported saved, and registration is not reported done either', () async {
      final (repo, _) = await repoWith((_) => throw http.ClientException('offline'));
      final (url, problem) = await uploadWorkerPhoto(repo, '/picked/photo.jpg', (_) async => jpeg);
      expect(url, isNull);
      expect(problem, 'avatar.offline');
      expect(await register(repo, url), isFalse);
    });

    test('every documented refusal has its own message', () {
      ApiException e(String code, int status) => ApiException(code: code, message: '', statusCode: status);
      expect(avatarProblemKey(e('FILE_TOO_LARGE', 413)), 'avatar.too_large');
      expect(avatarProblemKey(e('UNSUPPORTED_FILE', 415)), 'avatar.unsupported');
      expect(avatarProblemKey(e('FORBIDDEN', 403)), 'avatar.not_allowed');
      expect(avatarProblemKey(e('UPLOADS_UNAVAILABLE', 503)), 'avatar.uploads_unavailable');
      expect(avatarProblemKey(e('RATE_LIMITED', 429)), 'avatar.too_many');
      expect(avatarProblemKey(e('SOMETHING_ELSE', 500)), 'avatar.not_saved');
    });

    test('no photo picked: nothing is uploaded', () async {
      final (repo, seen) = await repoWith((_) => json({}, 500));
      expect(await uploadWorkerPhoto(repo, '', (_) async => jpeg), (null, null));
      expect(seen, isEmpty);
    });

    test('the registration screen uploads before registering and never sends the local path', () {
      final source = File('lib/features/worker/presentation/worker_registration_screen.dart').readAsStringSync();
      final upload = source.indexOf('await uploadWorkerPhoto(');
      final register = source.indexOf('_repository.completeRegistration(');
      expect(upload, greaterThan(0));
      expect(register, greaterThan(upload));
      expect(source, contains("avatarUrl: avatarUrl ?? '',"));
      expect(source, isNot(contains('avatarUrl: _avatarPath')));
      expect(source, isNot(contains('photo_not_saved_yet')));
    });
  });
}
