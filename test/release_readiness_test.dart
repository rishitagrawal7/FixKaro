import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/core/services/startup_guard.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/cash_payment_recorder.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_notification_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/widgets/worker_consent.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_job_poller.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

WorkerTask task(String id, String status, {String start = '2026-12-24T10:00:00Z', int earningsPaise = 0}) =>
    WorkerTask.fromBackendJson({
      'id': id,
      'bookingReference': 'FK-$id',
      'status': status,
      'scheduledStartTime': start,
      'estimatedEarningsPaise': earningsPaise,
    });

http.Response ok(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json'});

/// A signed-in repository whose server answers by path suffix; anything else gets an empty list.
Future<WorkerRepository> signedInRepo(Map<String, Object> answers, {List<String>? calls}) async {
  SharedPreferences.setMockInitialValues({});
  await FixKaroStorageService.instance.init();
  await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
  final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((req) async {
    calls?.add('${req.method} ${req.url.path}');
    for (final e in answers.entries) {
      if (req.url.path.endsWith(e.key)) return ok(e.value);
    }
    return ok(<Object>[]);
  })));
  r.isLoggedInNotifier.value = true;
  return r;
}

String src(String path) => File(path).readAsStringSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PJ-01 / PJ-03: job changes found by the foreground poll', () {
    test('new offers, removed jobs and new times are reported; finished jobs are not', () {
      final before = [
        task('a', 'ASSIGNED'),
        task('b', 'WORKER_EN_ROUTE'),
        task('c', 'WORK_IN_PROGRESS'),
        task('d', 'WORK_IN_PROGRESS'),
        task('e', 'ASSIGNED'),
      ];
      final after = [
        task('a', 'ASSIGNED'), // unchanged
        task('c', 'CANCELLED'), // cancelled
        task('d', 'COMPLETED'), // finished: not a problem
        task('e', 'ASSIGNED', start: '2026-12-25T10:00:00Z'), // rescheduled
        task('n', 'CONFIRMED'), // new open job
      ]; // b is gone: given to someone else
      final changes = diffWorkerJobs(before, after);
      String key(WorkerJobChange c) => '${c.kind.name}:${c.task.id}';
      expect(changes.map(key).toSet(), {'newOffer:n', 'removed:c', 'removed:b', 'rescheduled:e'});
    });

    test('a poll learns the list on its first look, then alerts once per new offer', () async {
      var tasks = <WorkerTask>[];
      var serverTasks = [task('a', 'ASSIGNED')];
      var alerts = 0;
      final seen = <List<WorkerJobChange>>[];
      final poller = WorkerJobPoller(
        readTasks: () => tasks,
        refresh: () async => tasks = List.of(serverTasks),
        shouldPoll: () => true,
        onChanges: seen.add,
        playAlert: () async => alerts++,
      );
      await poller.tick();
      expect(seen, isEmpty, reason: 'old jobs at sign-in are not "new"');
      serverTasks = [task('a', 'ASSIGNED'), task('b', 'CONFIRMED')];
      await poller.tick();
      expect(alerts, 1);
      expect(seen.single.single.kind, WorkerJobChangeKind.newOffer);
      await poller.tick();
      expect(alerts, 1, reason: 'no change, no alert');
    });

    test('one refresh at a time, and none while offline or signed out', () async {
      var refreshes = 0;
      final gate = Completer<void>();
      var allowed = true;
      final poller = WorkerJobPoller(
        readTasks: () => const [],
        refresh: () async {
          refreshes++;
          await gate.future;
        },
        shouldPoll: () => allowed,
        onChanges: (_) {},
        playAlert: () async {},
      );
      final first = poller.tick();
      await poller.tick();
      expect(refreshes, 1, reason: 'a slow 2G refresh never stacks a second one');
      gate.complete();
      await first;
      allowed = false;
      await poller.tick();
      expect(refreshes, 1);
    });

    testWidgets('polls every 25 s while started, and stops', (tester) async {
      var refreshes = 0;
      final poller = WorkerJobPoller(
        readTasks: () => const [],
        refresh: () async => refreshes++,
        shouldPoll: () => true,
        onChanges: (_) {},
        playAlert: () async {},
      );
      poller.start();
      await tester.pump(const Duration(seconds: 24));
      expect(refreshes, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(refreshes, 1);
      await tester.pump(const Duration(seconds: 25));
      expect(refreshes, 2);
      poller.stop();
      await tester.pump(const Duration(seconds: 60));
      expect(refreshes, 2);
    });

    test('the worker home screen runs the poller and pauses it in the background', () {
      final nav = src('lib/features/worker/presentation/worker_main_navigation.dart');
      expect(nav, contains('WorkerJobPoller('));
      expect(nav, contains('_poller.start()'));
      expect(nav, contains('AppLifecycleState.paused'));
      expect(nav, contains("profileNotifier.value.isOnline"));
    });
  });

  group('PJ-12: payment shown as paid after cash', () {
    test('"I paid in cash" accepted by the server is remembered for the booking', () async {
      final recorder = CashPaymentRecorder(record: (id, amount, key) async => true, onRecorded: (_) {});
      expect(recorder.hasRecorded('bk-12'), isFalse);
      expect(await recorder.submit('bk-12', 500), CashRecordOutcome.recorded);
      expect(recorder.hasRecorded('bk-12'), isTrue);
      final failing = CashPaymentRecorder(record: (id, amount, key) async => false, onRecorded: (_) {});
      await failing.submit('bk-13', 500);
      expect(failing.hasRecorded('bk-13'), isFalse);
    });

    test('both tracking screens hide "Payment due" for every paid status, including the server\'s Paid in Cash', () {
      final model = src('lib/features/booking/domain/booking_model.dart');
      expect(model, contains("'Paid Online', 'Paid in Cash', 'Settled in Cash', 'Paid via Cash'"));
      for (final p in [
        'lib/features/booking/presentation/active_booking_tracking_screen.dart',
        'lib/features/customer_web/presentation/views/customer_web_tracking_view.dart',
      ]) {
        final s = src(p);
        expect(s, contains('booking.isPaymentSettled'), reason: p);
        expect(s, isNot(contains("booking.paymentStatus != 'Settled in Cash'")), reason: p);
      }
      expect(src('lib/features/booking/presentation/active_booking_tracking_screen.dart'), contains('tracking_cash_waiting'));
    });
  });

  group('PJ-22: worker notification feed', () {
    test('event codes become words; unknown codes never show raw', () {
      expect(workerNotificationText('WORKER_DISPATCH_ASSIGNED').$1, 'worker.feed.assigned_title');
      expect(workerNotificationText('WORKER_DISPATCH_ASSIGNED').$3, WorkerNotificationType.newTask);
      expect(workerNotificationText('COMPLETED').$1, 'worker.feed.completed_title');
      expect(workerNotificationText('SOMETHING_NEW').$1, 'worker.feed.update_title');
      expect(workerNotificationText(null).$1, 'worker.feed.update_title');
    });

    test('the feed shows no raw code, and "mark read" survives a refresh', () async {
      final repo = await signedInRepo({
        'notifications': [
          {'id': 'n1', 'action': 'WORKER_ACCEPTED_JOB', 'message': 'Job accepted successfully.', 'timestamp': '2026-12-23T10:00:00Z', 'read': false},
          {'id': 'n2', 'action': 'ADMIN_WORKER_ASSIGNED', 'timestamp': '2026-12-23T11:00:00Z', 'read': false},
        ],
      });
      var feed = await repo.fetchNotificationsFromBackend();
      expect(feed.length, 2);
      expect(feed.map((n) => n.title).join(' '), isNot(contains('_')));
      await repo.markNotificationAsRead('n1');
      feed = await repo.fetchNotificationsFromBackend();
      expect(feed.firstWhere((n) => n.id == 'n1').isRead, isTrue);
      expect(feed.firstWhere((n) => n.id == 'n2').isRead, isFalse);
      await repo.markAllNotificationsAsRead();
      feed = await repo.fetchNotificationsFromBackend();
      expect(feed.every((n) => n.isRead), isTrue);
    });
  });

  group('PJ-23 / PJ-43: consent and location disclosure', () {
    testWidgets('no ID photo can be added before the worker agrees; agreeing is remembered', (tester) async {
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await FixKaroStorageService.instance.init();
      });
      var value = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => WorkerIdConsentTile(
              value: value,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      ));
      expect(find.byKey(const Key('kyc_privacy_link')), findsOneWidget);
      expect(find.byKey(const Key('kyc_terms_link')), findsOneWidget);
      await tester.tap(find.byKey(const Key('kyc_consent')));
      await tester.pump();
      expect(value, isTrue);
      // The KYC screen gates the photo and submit buttons on it and records the time
      final kyc = src('lib/features/worker/presentation/worker_kyc_screen.dart');
      expect(kyc, contains('onPressed: (_isUploading || !_consent) ? null : _showSourcePicker'));
      expect(kyc, contains('(_isSubmitting || _isUploading || !_consent) ? null : _handleSubmit'));
      expect(kyc, contains('WorkerConsent.recordIdConsent()'));
      expect(WorkerKycScreen, isNotNull);
    });

    testWidgets('location disclosure comes before the system prompt; "not now" asks again later', (tester) async {
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await FixKaroStorageService.instance.init();
      });
      final results = <bool>[];
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async => results.add(await showWorkerLocationDisclosure(context)),
            child: const Text('go'),
          ),
        ),
      ));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('worker_location_disclosure')), findsOneWidget);
      await tester.tap(find.byKey(const Key('worker_location_disclosure_no')));
      await tester.pumpAndSettle();
      expect(results, [false]);
      expect(WorkerConsent.locationDisclosureAccepted, isFalse);

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('worker_location_disclosure_yes')));
      await tester.pumpAndSettle();
      expect(results, [false, true]);
      expect(WorkerConsent.locationDisclosureAccepted, isTrue);

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('worker_location_disclosure')), findsNothing, reason: 'asked once');
      expect(results, [false, true, true]);
      expect(src('lib/features/worker/services/worker_location_service.dart'), contains('showWorkerLocationDisclosure(ctx)'));
    });
  });

  group('PJ-05: offers the worker has not accepted', () {
    test('an ASSIGNED offer keeps an Accept button until this phone accepts it', () async {
      final calls = <String>[];
      final repo = await signedInRepo({}, calls: calls);
      final offer = task('o1', 'ASSIGNED');
      repo.tasksNotifier.value = [offer];
      expect(repo.needsAcceptance(offer), isTrue);
      expect(await repo.acceptTask('o1'), isTrue);
      expect(calls.any((c) => c.startsWith('POST') && c.contains('o1')), isTrue);
      expect(repo.needsAcceptance(repo.getTaskById('o1')!), isFalse);
      expect(repo.needsAcceptance(task('x', 'WORKER_EN_ROUTE')), isFalse);
      final details = src('lib/features/worker/presentation/worker_task_details_screen.dart');
      expect(details, contains('case WorkerTaskStatus.accepted when _repository.needsAcceptance(task):'));
      expect(details, contains("Key('task_accept_offer')"));
    });
  });

  group('PJ-16: a refused offline status change is rolled back', () {
    test('the refused job goes back to the server state and its earnings are taken back', () async {
      final repo = await signedInRepo({
        'jobs/assigned': [
          {'id': 't1', 'bookingReference': 'FK-t1', 'status': 'WORK_IN_PROGRESS', 'scheduledStartTime': '2026-12-23T10:00:00Z'},
        ],
      });
      repo.tasksNotifier.value = [task('t1', 'COMPLETED', earningsPaise: 50000)];
      repo.profileNotifier.value = repo.profileNotifier.value.copyWith(todayEarnings: 700, weekEarnings: 900, totalJobsCompleted: 3);
      await repo.revertRefusedStatus('t1', 'COMPLETED');
      expect(repo.getTaskById('t1')!.status, WorkerTaskStatus.inProgress);
      expect(repo.profileNotifier.value.todayEarnings, 200);
      expect(repo.profileNotifier.value.weekEarnings, 400);
      expect(repo.profileNotifier.value.totalJobsCompleted, 2);
    });

    test('the sync queue reports a refused status change, not a network error', () async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      final sync = WorkerOfflineSyncService.instance;
      final original = sync.onStatusRefused;
      final refused = <String>[];
      sync.queueNotifier.value = [];
      WorkerConnectivityService.instance.isOnlineNotifier.value = false;
      sync.onStatusRefused = (id, status) async => refused.add('$id:$status');
      sync.testActionExecutor = (a) async => a.targetId == 'net'
          ? throw const ApiException(code: 'NETWORK_ERROR', message: 'offline', statusCode: 0)
          : a.targetId == 'job5xx'
              ? throw const ApiException(code: 'SERVER', message: 'bad gateway', statusCode: 502)
              : throw const ApiException(code: 'BAD_PIN', message: 'wrong PIN', statusCode: 422);
      try {
        await sync.enqueueAction(actionType: 'UPDATE_JOB_STATUS', targetId: 'job1', payload: {'status': 'COMPLETED'});
        await sync.enqueueAction(actionType: 'UPDATE_JOB_STATUS', targetId: 'job5xx', payload: {'status': 'COMPLETED'});
        WorkerConnectivityService.instance.isOnlineNotifier.value = true;
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await sync.processQueue(ignoreBackoff: true);
        expect(refused, ['job1:COMPLETED'], reason: 'a 502 may have been saved: no rollback');
        expect(sync.getSyncStateForTask('job1'), WorkerSyncState.failed);
      } finally {
        sync.onStatusRefused = original;
        sync.testActionExecutor = null;
        sync.queueNotifier.value = [];
        WorkerConnectivityService.instance.isOnlineNotifier.value = true;
      }
    });
  });

  group('PJ-17: one booking key per checkout', () {
    test('the same checkout reuses its key across app restarts until the booking succeeds', () async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      final cart = CartRepository.instance;
      final k1 = cart.checkoutKeyFor('svc1x1;addr1;2026-12-24T10:00');
      expect(cart.checkoutKeyFor('svc1x1;addr1;2026-12-24T10:00'), k1);
      final other = cart.checkoutKeyFor('svc1x2;addr1;2026-12-24T10:00');
      expect(other, isNot(k1));
      cart.clearCart(); // after a successful booking
      expect(cart.checkoutKeyFor('svc1x2;addr1;2026-12-24T10:00'), isNot(other));
      final review = src('lib/features/cart/presentation/review_order_screen.dart');
      expect(review, contains('_cartRepository.checkoutKeyFor('));
      expect(review, isNot(contains("'idemp_cart_\${DateTime.now().millisecondsSinceEpoch}")));
    });
  });

  group('release build hardening', () {
    test('a phone release build never uses localhost, a LAN address or plain http', () {
      for (final bad in [
        'http://api.fixkaro.in',
        'https://localhost:3000',
        'https://127.0.0.1',
        'https://10.0.2.2:3000',
        'https://192.168.1.5',
        'https://172.20.160.30',
        'https://10.1.2.3',
        'https://myserver.local',
        'not a url',
      ]) {
        expect(ApiConfig.isSafeReleaseBaseUrl(bad), isFalse, reason: bad);
        expect(ApiConfig.usableOverride(bad, isRelease: true, isWeb: false), isNull, reason: bad);
      }
      expect(ApiConfig.usableOverride('https://staging-api.fixkaro.in', isRelease: true, isWeb: false), 'https://staging-api.fixkaro.in');
      expect(ApiConfig.usableOverride('http://localhost:3000', isRelease: false, isWeb: false), 'http://localhost:3000', reason: 'debug keeps local servers');
      expect(ApiConfig.usableOverride('', isRelease: true, isWeb: false), isNull);
      expect(ApiConfig.productionBaseUrl, startsWith('https://'));
    });

    test('release builds print nothing through debugPrint', () {
      final original = debugPrint;
      final printed = <String?>[];
      try {
        debugPrint = (m, {wrapWidth}) => printed.add(m);
        configureReleaseLogging(isRelease: false);
        debugPrint('debug build');
        expect(printed, ['debug build']);
        configureReleaseLogging(isRelease: true);
        debugPrint('token=abc phone=+919999999999');
        expect(printed, ['debug build']);
      } finally {
        debugPrint = original;
      }
      for (final entry in ['lib/main.dart', 'lib/worker_main.dart', 'lib/admin_main.dart']) {
        expect(src(entry), contains('configureReleaseLogging();'), reason: entry);
      }
    });

    testWidgets('a start-up that throws shows a clear screen with Retry, not a blank one', (tester) async {
      var attempts = 0;
      await tester.runAsync(() => runGuardedStartup(() async {
            attempts++;
            throw Exception('[core/no-app] No Firebase App has been created');
          }));
      await tester.pump();
      expect(find.byKey(const Key('startup_error_title')), findsOneWidget);
      expect(find.textContaining('Firebase is not set up'), findsOneWidget);
      await tester.tap(find.byKey(const Key('startup_retry')));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(attempts, greaterThanOrEqualTo(2));
      expect(src('lib/main.dart'), contains('runGuardedStartup(_startCustomerApp)'));
      expect(src('lib/worker_main.dart'), contains('runGuardedStartup(_startWorkerApp'));
      expect(src('lib/main.dart'), contains('.timeout(const Duration(seconds: 3), onTimeout: () {})'),
          reason: 'cold start never waits on the profile request');
    });

    test('a refresh that brings back the same jobs does not rebuild the job feed', () {
      final notifier = WorkerTaskListNotifier();
      var notified = 0;
      notifier.addListener(() => notified++);
      notifier.value = [task('a', 'ASSIGNED')];
      expect(notified, 1);
      notifier.value = [task('a', 'ASSIGNED')]; // same job, new objects (a poll)
      expect(notified, 1);
      notifier.value = [task('b', 'CONFIRMED'), task('a', 'ASSIGNED')];
      notifier.value = [task('a', 'ASSIGNED'), task('b', 'CONFIRMED')]; // same jobs, other order
      expect(notified, 2);
      notifier.value = [task('a', 'WORKER_EN_ROUTE')];
      expect(notified, 3);
      expect(src('lib/features/worker/data/worker_repository.dart'), contains('tasksNotifier = WorkerTaskListNotifier()'));
    });

    test('Android release config: HTTPS only, no backup, worker-only background location, keep rules', () {
      final mainNet = src('android/app/src/main/res/xml/network_security_config.xml');
      expect(mainNet, contains('cleartextTrafficPermitted="false"'));
      expect(mainNet, isNot(contains('cleartextTrafficPermitted="true"')));
      expect(src('android/app/src/debug/res/xml/network_security_config.xml'), contains('10.0.2.2'));
      final manifest = src('android/app/src/main/AndroidManifest.xml');
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
      expect(manifest, isNot(contains('FOREGROUND_SERVICE')));
      expect(src('android/app/src/worker/AndroidManifest.xml'), contains('FOREGROUND_SERVICE_LOCATION'));
      expect(src('android/app/src/customer/AndroidManifest.xml'), contains('GeolocatorLocationService'));
      expect(src('android/app/proguard-rules.pro'), contains('-keep class com.truecaller.android.sdk.** { *; }'));
      expect(src('android/app/src/worker/res/values-hi/strings.xml'), contains('FixKaro'));
    });
  });

  group('PJ-09: no fake "Mark Paid" on cash bookings', () {
    test('both admin booking views hide it when there is no online payment row', () {
      expect(src('lib/features/admin/presentation/admin_bookings_view.dart'), contains("if (payments.isNotEmpty && paymentStatus != 'CAPTURED')"));
      expect(src('lib/features/admin/presentation/admin_bookings_center_view.dart'), contains("if ((detail['payments'] as List?)?.isNotEmpty ?? false)"));
    });
  });
}
