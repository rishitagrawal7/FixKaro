import 'dart:async';
import 'dart:convert';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/core/network/change_guard.dart';
import 'package:fixkaro_app/core/network/retry_read.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/widgets/session_ended.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  final fake = FakeBackend();
  final storage = FixKaroStorageService.instance;
  final pay = '${ApiConfig.baseUrl}/api/v1/bookings/b1/cash';

  setUp(() async {
    fake.reset();
    ChangeGuard.reset();
    readRetryDelays = const [Duration.zero, Duration.zero];
    SharedPreferences.setMockInitialValues({});
    await storage.init();
    await storage.saveAuthTokens(accessToken: 'customer-token', refreshToken: 'r');
  });

  List<String?> keysSent() => fake.keys['POST /bookings/b1/cash']!;

  Future<void> send(ApiClient api, [Object body = const {'amountPaise': 100}]) =>
      api.post(pay, body: body).then((_) {}, onError: (_) {});

  test('a double tap on a money call reaches the server once', () async {
    final api = ApiClient(httpClient: fake.client());
    final slow = Completer<void>();
    fake.holds['/cash'] = slow;
    final first = send(api);
    final second = send(api);
    slow.complete();
    await Future.wait([first, second]);
    expect(keysSent(), hasLength(1));
    expect(keysSent().single, isNotEmpty);
  });

  test('a retry after a lost answer carries the same key, and nothing is re-sent by itself', () async {
    final api = ApiClient(httpClient: fake.client());
    fake.lost.add('/cash');
    await expectLater(api.post(pay, body: {'amountPaise': 100}),
        throwsA(isA<ApiException>().having((e) => e.outcomeUnknown, 'outcomeUnknown', isTrue)));
    expect(keysSent(), hasLength(1));

    await send(api);
    expect(keysSent()[1], keysSent()[0]);

    await send(api, {'amountPaise': 200});
    expect(keysSent()[2], isNot(keysSent()[0]), reason: 'another amount is another request');

    fake.lost.clear();
    await send(api, {'amountPaise': 200}); // answered (a refusal here): the key has done its job
    await send(api, {'amountPaise': 200});
    expect(keysSent()[3], keysSent()[2]);
    expect(keysSent()[4], isNot(keysSent()[2]));
  });

  test('after a different change to the same thing, an older one is sent as new', () async {
    final api = ApiClient(httpClient: fake.client());
    fake.lost.add('/cash');
    await send(api, {'slot': 'A'});
    fake.lost.clear();
    await send(api, {'slot': 'B'});
    await send(api, {'slot': 'A'});
    expect(keysSent()[2], isNot(keysSent()[0]));
  });

  test('a token refresh between tries keeps the key; another account does not get it', () async {
    String jwt(String sub, int n) => 'h.${base64Url.encode(utf8.encode('{"sub":"$sub","n":$n}'))}.s';
    final api = ApiClient(httpClient: fake.client());
    fake.lost.add('/cash');
    for (final token in [jwt('a', 1), jwt('a', 2), jwt('b', 1)]) {
      await storage.saveAuthTokens(accessToken: token, refreshToken: 'r');
      await send(api);
    }
    expect(keysSent()[1], keysSent()[0]);
    expect(keysSent()[2], isNot(keysSent()[0]));
  });

  test('a key the screen made itself is left alone', () async {
    final api = ApiClient(httpClient: fake.client());
    await api.post(pay, headers: {'X-Idempotency-Key': 'mine'}, body: {}).then((_) {}, onError: (_) {});
    expect(keysSent().single, 'mine');
  });

  test('the worker app guards its changes the same way', () async {
    final api = WorkerApiClient(httpClient: fake.client());
    final slow = Completer<void>();
    fake.holds['/cash-collected'] = slow;
    final taps = [
      for (var i = 0; i < 2; i++) api.confirmCashCollection('j1', 100).then((_) {}, onError: (_) {}),
    ];
    slow.complete();
    await Future.wait(taps);
    expect(fake.calls.where((c) => c.startsWith('POST') && c.contains('j1')), hasLength(1));
  });

  for (final code in ['SESSION_ENDED', 'ACCOUNT_DISABLED']) {
    test('customer and admin: $code ends the session once and forgets the tokens', () async {
      fake.sessionRefused = code;
      final api = ApiClient(httpClient: fake.client());
      final before = ApiClient.sessionExpired.value;
      await Future.wait([
        for (var i = 0; i < 3; i++) api.get(ApiConfig.customerProfile).then((_) {}, onError: (_) {}),
      ]);
      await api.get(ApiConfig.customerProfile).then((_) {}, onError: (_) {});
      expect(ApiClient.sessionExpired.value, before + 1);
      expect(ApiClient.sessionEndCode, code);
      expect(storage.getAccessToken(), isNull);
    });
  }

  test('worker: a refused session is reported and the tokens removed', () async {
    fake.sessionRefused = 'SESSION_ENDED';
    var ended = 0;
    await storage.setString(WorkerApiClient.keyAccessToken, 'w');
    await storage.setString(WorkerApiClient.keyRefreshToken, 'r');
    final api = WorkerApiClient(httpClient: fake.client(), onSessionExpired: () => ended++);
    await api.fetchJobDetails('j1').then((_) {}, onError: (_) {});
    expect(ended, 1);
    expect(api.accessToken, isNull);
  });

  testWidgets('one screen for an ended session: nothing of the old account stays on show', (tester) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      home: const Text('home'),
      routes: {'/sign-in': (_) => const Scaffold(body: Text('sign in'))},
    ));
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('my private booking')));
    await tester.pumpAndSettle();

    SessionEnded.watch(nav, signInRoute: '/sign-in');
    ApiClient.sessionEndCode = 'ACCOUNT_DISABLED';
    ApiClient.sessionExpired.value++;
    ApiClient.sessionExpired.value++; // a second report must not stack a second message
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('session_ended_dialog')), findsOneWidget);
    expect(find.text('my private booking', skipOffstage: false), findsNothing);
    await tester.tap(find.byKey(const Key('session_ended_ok')));
    await tester.pumpAndSettle();
    expect(find.text('sign in'), findsOneWidget);
  });
}
