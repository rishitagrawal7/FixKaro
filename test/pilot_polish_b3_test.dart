import 'dart:convert';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/core/utils/redact_pii.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/real_font.dart';

/// QA of the pilot polish head: made-up figures on the dashboard, and the redaction rules.

import 'support/fake_backend.dart';


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 12, 24, 10); // a Thursday
  setUp(() => WorkerProfile.clock = () => today);
  tearDown(() => WorkerProfile.clock = DateTime.now);

  // First on purpose: the repository keeps the HTTP client of the zone it is first used in
  group('earnings Today tab', () {
    void earningsTest(String name, WorkerProfile profile, void Function() check, {String? tab}) {
      testWidgets(name, (tester) => http.runWithClient(() async {
          await tester.runAsync(() async {
            SharedPreferences.setMockInitialValues({});
            await FixKaroStorageService.instance.init();
            await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
            await loadRealFont();
          });
          tester.view.physicalSize = const Size(1200, 2600);
          tester.view.devicePixelRatio = 2.0;
          addTearDown(tester.view.reset);
          WorkerRepository.instance.isLoggedInNotifier.value = true;
          WorkerRepository.instance.profileNotifier.value = profile;
          addTearDown(() {
            WorkerRepository.instance.isLoggedInNotifier.value = false;
            WorkerRepository.instance.profileNotifier.value = const WorkerProfile();
          });
          await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WorkerEarningsView())));
          await tester.pumpAndSettle();
          if (tab != null) {
            await tester.tap(find.text(tr(tab)));
            await tester.pumpAndSettle();
          }
          check();
          await tester.pumpWidget(const SizedBox());
        }, () => MockClient((request) async {
              final Object data = request.url.path.endsWith('/payments/account')
                  ? {'availableBalancePaise': 987600, 'totalEarnedPaise': 1500000}
                  : <Object>[];
              return http.Response(jsonEncode({'success': true, 'data': data}), 200,
                  headers: {'content-type': 'application/json; charset=utf-8'});
            })));
    }

    earningsTest('unknown: "—", never the available balance', const WorkerProfile(), () {
      expect(find.textContaining('9876'), findsNothing);
      expect(find.textContaining('9,876'), findsNothing);
      expect(find.text('—'), findsNWidgets(2)); // the large figure and the "Earned" card
    });

    earningsTest('a figure counted today is shown', WorkerProfile(todayEarnings: 450, earningsDate: today),
        () => expect(find.textContaining('450'), findsNWidgets(2)));

    void unknown() {
      expect(find.textContaining('₹0'), findsNWidgets(2), reason: 'pending and paid out only');
      expect(find.textContaining('15000'), findsNothing, reason: 'the all-time total is no period figure');
      expect(find.textContaining('2800'), findsNothing, reason: 'nor is four times a week');
      expect(find.text('—'), findsNWidgets(2));
    }

    earningsTest('week unknown: "—", not the all-time total', const WorkerProfile(), unknown,
        tab: 'worker.earnings.this_week');
    earningsTest('month unknown: "—", not the all-time total or week x 4',
        WorkerProfile(weekEarnings: 700, earningsDate: today), unknown, tab: 'worker.earnings.this_month');
    earningsTest('this week is shown', WorkerProfile(weekEarnings: 700, earningsDate: DateTime(2026, 12, 21)),
        () => expect(find.textContaining('700'), findsNWidgets(2)), tab: 'worker.earnings.this_week');
    earningsTest("this month's figure from the server is shown",
        WorkerProfile(monthEarnings: 5280, lastCacheUpdatedAt: DateTime(2026, 12, 1)),
        () => expect(find.textContaining('5280'), findsNWidgets(2)), tab: 'worker.earnings.this_month');
    earningsTest("last week's figure is not this week's",
        WorkerProfile(weekEarnings: 700, earningsDate: DateTime(2026, 12, 20)), () {
      expect(find.textContaining('700'), findsNothing);
      expect(find.text('—'), findsNWidgets(2));
    }, tab: 'worker.earnings.this_week');
  });

  group('counted earnings belong to a day and a week', () {
    test('another day or week is unknown, and so is stored data without a date', () {
      final counted = WorkerProfile(todayEarnings: 450, weekEarnings: 700, earningsDate: today);
      expect((counted.earnedToday, counted.earnedThisWeek), (450, 700));
      WorkerProfile.clock = () => DateTime(2026, 12, 25, 1); // Friday, same week
      expect((counted.earnedToday, counted.earnedThisWeek), (null, 700));
      WorkerProfile.clock = () => DateTime(2026, 12, 28); // Monday
      expect((counted.earnedToday, counted.earnedThisWeek), (null, null));
      WorkerProfile.clock = () => today;
      final old = WorkerProfile.fromJson({'todayEarnings': 450, 'weekEarnings': 700});
      expect((old.earnedToday, old.earnedThisWeek), (null, null));
      expect(WorkerProfile.fromJson(counted.toJson()).earnedToday, 450);
      expect(WorkerProfile(monthEarnings: 9, lastCacheUpdatedAt: DateTime(2026, 11, 30)).earnedThisMonth, isNull);
    });

    test('new earnings start from zero for a new day or week', () {
      final yesterday = WorkerProfile(todayEarnings: 450, weekEarnings: 700, earningsDate: DateTime(2026, 12, 23));
      var next = yesterday.addEarnings(100);
      expect((next.earnedToday, next.earnedThisWeek), (100, 800));
      final lastWeek = WorkerProfile(todayEarnings: 450, weekEarnings: 700, earningsDate: DateTime(2026, 12, 18));
      next = lastWeek.addEarnings(100);
      expect((next.earnedToday, next.earnedThisWeek), (100, 100));
      final undated = const WorkerProfile(todayEarnings: 450, weekEarnings: 700).addEarnings(100);
      expect((undated.earnedToday, undated.earnedThisWeek), (100, 100));
    });

    test('finishing a job on a new day does not add to an old figure', () async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
      final backend = FakeBackend();
      final job = backend.addBooking(status: 'WORK_IN_PROGRESS', assigned: true);
      final repo = WorkerRepository.forTesting(WorkerApiClient(httpClient: backend.client()));
      repo.profileNotifier.value =
          WorkerProfile(todayEarnings: 450, weekEarnings: 700, earningsDate: DateTime(2026, 12, 18));
      repo.tasksNotifier.value = [
        WorkerTask(
            id: job.id, taskNumber: 'FK-1', title: 't', category: 'c', description: 'd',
            clientName: 'n', clientPhone: 'p', address: 'a', city: 'c', pincode: '474001',
            scheduledDate: today, timeSlot: 's', estimatedEarnings: 100,
            status: WorkerTaskStatus.inProgress),
      ];
      expect(await repo.completeTask(
        taskId: job.id, notes: '', completionPin: FakeBackend.completionPin,
      ), isTrue);
      expect((repo.profileNotifier.value.todayEarnings, repo.profileNotifier.value.weekEarnings), (100, 100));
    });

    test("refusing yesterday's job leaves today's figure alone", () {
      final p = WorkerProfile(todayEarnings: 450, weekEarnings: 700, earningsDate: today);
      final back = p.removeEarnings(200, DateTime(2026, 12, 23, 18));
      expect((back.todayEarnings, back.weekEarnings), (450, 500));
      expect(p.removeEarnings(200, today).todayEarnings, 250);
    });
  });

  Future<void> show(WidgetTester tester, WorkerProfile profile) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(loadRealFont);
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    WorkerRepository.instance.profileNotifier.value = profile;
    addTearDown(() => WorkerRepository.instance.profileNotifier.value = const WorkerProfile());
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: WorkerDashboardView(onNavigateToTab: (_) {}))));
    await tester.pump();
  }

  group('dashboard', () {
    testWidgets('no figure read: no ₹0 and no 0.0 rating', (tester) async {
      await show(tester, const WorkerProfile());
      expect(find.textContaining('₹0'), findsNothing);
      expect(find.textContaining('0.0'), findsNothing);
      expect(find.text('—'), findsNWidgets(2)); // today's earnings and cash in hand
      expect(find.textContaining('— Rating'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets("yesterday's figure is not today's", (tester) async {
      await show(tester, WorkerProfile(todayEarnings: 450, earningsDate: DateTime(2026, 12, 23, 23, 59)));
      expect(find.textContaining('450'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('real figures are shown', (tester) async {
      await show(tester, WorkerProfile(todayEarnings: 450, earningsDate: today, rating: 4.6));
      expect(find.text('₹450'), findsOneWidget);
      expect(find.textContaining('4.6 Rating'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('cash in hand', () {
    test('a figure from the server counts, a missing one does not, and it survives a restart', () {
      expect(WorkerProfile.fromBackendJson({'id': 'w'}).hasCashInHand, isFalse);
      final zero = WorkerProfile.fromBackendJson({'id': 'w', 'cashInHandPaise': 0});
      expect(zero.hasCashInHand, isTrue);
      expect(WorkerProfile.fromJson(zero.toJson()).hasCashInHand, isTrue);
    });

    testWidgets('a real ₹0 from the server is shown', (tester) async {
      await show(tester, const WorkerProfile(cashInHandLoaded: true));
      expect(find.text('₹0'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('redaction', () {
    test('keeps error, close and database codes, layout sizes and "is null"', () {
      for (final text in const [
        'PlatformException(code: 10002, message: failed)',
        'PlatformException(code: 4100, message: failed)',
        'WebSocket closed, close code: 1006',
        'PostgresError { code: "23505" }',
        'duplicate key, code: 23505',
        'pin is null',
        'Rect.fromLTRB(0.000, 12.345, 100.000, 200.500)',
        'Size 12.345 67.890',
      ]) {
        expect(redactPii(text), text);
      }
    });

    test('removes one-time codes, passwords and coordinates', () {
      const secrets = {
        'code: 4821': '4821',
        'otpCode: 4821': '4821',
        '{"otpCode":"482913"}': '482913',
        'pin: 4821': '4821',
        'the code is 4821': '4821',
        'password is: hunter2': 'hunter2',
        'at 26.2183 78.1828 now': '1828',
      };
      secrets.forEach((input, secret) => expect(redactPii(input), isNot(contains(secret)), reason: redactPii(input)));
    });

    test('a long message is cut before the rules run, without leaving half a number', () {
      final long = '${'error ' * 665}call 9876543210 ${'x ' * 3000}';
      final out = redactPii(long);
      expect(out.length, lessThan(4100));
      expect(out, endsWith('[truncated]'));
      expect(out, isNot(contains('98765')));
      expect(redactPii('short message'), 'short message');
    });
  });
}
