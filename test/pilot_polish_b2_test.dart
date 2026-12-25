import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/utils/redact_pii.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login.dart';
import 'package:fixkaro_app/features/auth/truecaller/truecaller_login_section.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_certificates_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_extra_work_quotes_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_material_requests_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_reviews_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Review batch 6: Truecaller on a cold start, redaction gaps, and failed loads that looked empty.

int _status = 500;

http.Response _reply(int status, Object? data) => http.Response(
    jsonEncode(status == 200 ? {'success': true, 'data': data} : {'success': false, 'error': {'code': 'X', 'message': 'no'}}),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'});

/// A test whose requests, including the worker repository's, all get [_status].
void _screenTest(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) => http.runWithClient(() async {
        _status = 500;
        tester.view.physicalSize = const Size(1200, 2600);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({});
          await FixKaroStorageService.instance.init();
          await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
          await FixKaroStorageService.instance.saveAuthTokens(accessToken: 'a', refreshToken: 'r');
        });
        WorkerRepository.instance.isLoggedInNotifier.value = true;
        await body(tester);
        await tester.pumpWidget(const SizedBox());
      }, () => MockClient((request) async {
            // A refresh the server cannot answer leaves the session as it is
            if (request.url.path.endsWith('/auth/refresh')) return _reply(503, null);
            return _reply(_status, request.url.path.endsWith('/summary') ? <String, Object>{} : <Object>[]);
          })));
}

class _Gateway implements TruecallerGateway {
  @override
  Future<TruecallerSdkStatus> status() async => TruecallerSdkStatus.usable;

  @override
  Future<TruecallerAuthResult> authorize({required String state}) async => const TruecallerAuthCancelled();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final retry = find.byKey(const Key('load_failed_retry'));

  group('F2: Truecaller on a cold start', () {
    testWidgets('the button appears when the flags arrive after the login screen', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      FeatureFlagService.instance.setForTesting({});
      final button = find.byKey(const Key('continue_with_truecaller_btn'));
      final server = Completer<http.Response>();
      await http.runWithClient(() async {
        final loading = FeatureFlagService.instance.refresh();
        final flow = TruecallerLoginFlow(
          gateway: _Gateway(),
          fetchState: () async => 's',
          verify: ({required authorizationCode, required state, required codeVerifier}) async {},
        );
        // Start-up does not wait: the screen is up while the flags are still on their way
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: TruecallerLoginSection(flow: flow, onSignedIn: () {}))));
        expect(button, findsNothing);
        server.complete(_reply(200, [
          {'key': truecallerFlagKey, 'enabled': true}
        ]));
        await loading;
        await tester.pumpAndSettle();
        expect(button, findsOneWidget);
      }, () => MockClient((_) => server.future));
      await tester.pumpWidget(const SizedBox());
      FeatureFlagService.instance.setForTesting({});
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('F3: redaction', () {
    test('removes the shapes that got through', () {
      const secrets = {
        'call (987) 654-3210 now': '654',
        'phone=98765.43210': '43210',
        'code: 4821': '4821',
        'completion code=482913 refused': '482913',
        'password was hunter2': 'hunter2',
        'worker at 26.218300, 78.182800 now': '182800',
        r'{"address":"Flat \"B\" 12 MG Road"}': 'MG Road',
        'clientName: Ravi Kumar': 'Ravi',
        'recipient: Asha Verma': 'Asha',
        'colony: Gandhi Nagar': 'Gandhi',
      };
      secrets.forEach((input, secret) => expect(redactPii(input), isNot(contains(secret)), reason: redactPii(input)));
    });

    test('keeps ordinary errors, status codes, amounts, versions and stack traces', () {
      for (final text in const [
        'code: 500',
        'status code 404',
        'status code: 4040',
        'error code: 10002',
        'code: INTERNAL_ERROR',
        'ApiException [NETWORK_TIMEOUT] (status 408): the password was incorrect',
        'Total 1499.50, 2000.00 does not match',
        'version 1.4.12+30 on Android 14',
        '#3  _State.build (package:fixkaro_app/main.dart:4821:19)',
        'job clx9a8b7c6d5e4f3g2h1 not found at 2026-12-24T10:15:30.123456Z',
        'fileName: invoice.pdf, serviceName: AC Repair',
      ]) {
        expect(redactPii(text), text);
      }
    });
  });

  group('G2 and G3: a failed load is not zero or empty', () {
    _screenTest('earnings: no ₹0 anywhere before a successful load', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WorkerEarningsView())));
      await tester.pumpAndSettle();
      expect(find.textContaining('₹0'), findsNothing);
    });

    _screenTest('reviews: no 0.0 and no "0 total reviews"', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WorkerReviewsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('0.0'), findsNothing);
      expect(find.text(tr('worker.reviews.totalratings_total_reviews', {'totalRatings': 0})), findsNothing);
      expect(retry, findsOneWidget);
      _status = 200;
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
    });

    for (final (name, screen, emptyKey) in [
      ('certificates', const WorkerCertificatesScreen(), 'worker.certificates.no_certificates_added'),
      ('material requests', const WorkerMaterialRequestsScreen(jobId: 'j', taskNumber: 't'),
          'worker.material_requests.no_material_requests'),
      ('extra work quotes', const WorkerExtraWorkQuotesScreen(jobId: 'j', taskNumber: 't'), null),
    ]) {
      _screenTest('$name: error and Retry, not an empty state', (tester) async {
        await tester.pumpWidget(MaterialApp(home: screen));
        await tester.pumpAndSettle();
        expect(retry, findsOneWidget);
        if (emptyKey != null) expect(find.text(tr(emptyKey)), findsNothing);
        _status = 200;
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(retry, findsNothing);
      });
    }

    for (final status in [401, 403]) {
      _screenTest('my bookings: a $status is not "no bookings"', (tester) async {
        _status = status;
        ProfileRepository.instance.isLoggedInNotifier.value = true;
        addTearDown(() => ProfileRepository.instance.isLoggedInNotifier.value = false);
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: BookingsListView())));
        await tester.pumpAndSettle();
        expect(find.text(tr('bookings_list.unable_to_load_bookings')), findsOneWidget);
        expect(find.text(tr('bookings_list.no_bookings_yet')), findsNothing);
      });
    }

    test('two refreshes at once do not say "no jobs" before the slower one has failed', () async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
      final held = <Completer<http.Response>>[];
      final repo = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((request) {
        if (!request.url.path.endsWith('/jobs/assigned')) return Future.value(_reply(500, null));
        held.add(Completer<http.Response>());
        return held.last.future;
      })));
      repo.isLoggedInNotifier.value = true;
      final first = repo.refreshTasksFromBackend();
      final second = repo.refreshTasksFromBackend();
      await pumpEventQueue();
      held[0].complete(_reply(500, null));
      await first;
      expect(repo.tasksLoadNotifier.value.loading, isTrue);
      held[1].complete(_reply(500, null));
      await second;
      expect(repo.tasksLoadNotifier.value.loading, isFalse);
      expect(repo.tasksLoadNotifier.value.failed, isTrue);
    });
  });

  group('review 6 Hindi lines', () {
    const workerKeys = [
      'worker.referrals.reward_unlocked',
      'worker.earnings_payout.verified_destination',
      'worker.gps.notification_text',
      'worker.sync.conflict',
      'worker.checklist.step_5',
      'worker.checklist.step_2',
      'worker.incentives.no_expiry',
    ];

    test('claim nothing that did not happen', () {
      expect(workerStrings['hi']!['worker.referrals.reward_unlocked'], isNot(contains('मिल गया')));
      expect(workerStrings['hi']!['worker.earnings_payout.verified_destination'], isNot(contains('सत्यापित')));
      expect(workerStrings['en']!['worker.earnings_payout.verified_destination']!.toLowerCase(), isNot(contains('verified')));
      expect(commonStrings['hi']!['code_status_processed'], isNot('हो गया'));
    });

    test('each is marked for a native check', () {
      final worker = File('lib/core/l10n/strings_worker.dart').readAsLinesSync();
      final common = File('lib/core/l10n/strings_common.dart').readAsLinesSync();
      bool marked(List<String> lines, String key) =>
          lines.any((l) => l.contains("'$key':") && l.contains('// native check'));
      for (final key in workerKeys) {
        expect(marked(worker, key), isTrue, reason: key);
      }
      for (final key in ['code_status_processed', 'code_status_submitted']) {
        expect(marked(common, key), isTrue, reason: key);
      }
    });
  });
}
