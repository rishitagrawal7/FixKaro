import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_main_navigation.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_reliability_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_reliability_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final service = WorkerReliabilityService.instance;
  final opened = <String>[];
  var openAnswer = 'page';
  late Map<String, Object> phone;

  final requests = <String>[];
  // The shared repository keeps the client it was created with
  http.runWithClient(
    () => WorkerRepository.instance,
    () => MockClient((req) async {
      requests.add(req.url.path);
      return http.Response(jsonEncode({'success': true, 'data': <Object>[]}), 200,
          headers: {'content-type': 'application/json'});
    }),
  );

  Map<String, Object> xiaomi({bool optimised = true, bool notifications = true}) => {
        'manufacturer': 'Xiaomi',
        'brand': 'Redmi',
        'ignoringBatteryOptimizations': !optimised,
        'notificationsEnabled': notifications,
        'backgroundRestricted': false,
      };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    service.reset();
    opened.clear();
    requests.clear();
    openAnswer = 'page';
    phone = xiaomi();
  });

  void fakePhone(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(WorkerReliabilityService.channel, (call) async {
      if (call.method == 'getStatus') return phone;
      opened.add((call.arguments as Map)['page'] as String);
      return openAnswer;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(WorkerReliabilityService.channel, null));
  }

  test('brands are recognised', () {
    expect(workerPhoneFamily('Xiaomi', 'POCO'), WorkerPhoneFamily.xiaomi);
    expect(workerPhoneFamily('OPPO'), WorkerPhoneFamily.oppo);
    expect(workerPhoneFamily('OPPO', 'realme'), WorkerPhoneFamily.realme);
    expect(workerPhoneFamily('vivo', 'iQOO'), WorkerPhoneFamily.vivo);
    expect(workerPhoneFamily('samsung'), WorkerPhoneFamily.samsung);
    expect(workerPhoneFamily('Google', 'google'), WorkerPhoneFamily.other);
  });

  Future<void> send(WidgetTester tester, List<AppLifecycleState> states) async {
    for (final state in states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  Future<void> leave(WidgetTester tester) =>
      send(tester, const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
  Future<void> comeBack(WidgetTester tester) =>
      send(tester, const [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);

  testWidgets('first run shows the guide once, it can be skipped, and the job poll runs underneath', (tester) async {
    fakePhone(tester);
    final repo = WorkerRepository.instance;
    repo.isLoggedInNotifier.value = true;
    repo.profileNotifier.value = repo.profileNotifier.value.copyWith(isOnline: true);

    await tester.pumpWidget(const MaterialApp(home: WorkerMainNavigation()));
    await tester.pumpAndSettle();
    expect(find.byType(WorkerReliabilityScreen), findsOneWidget);
    expect(service.guideSeen, isTrue);

    // PJ-01: the poll keeps reading jobs with the guide on top
    requests.clear();
    await tester.pump(const Duration(seconds: 26));
    await tester.pumpAndSettle();
    expect(requests.where((p) => p.contains('tasks') || p.contains('jobs') || p.contains('bookings')), isNotEmpty);

    // Back from the phone's settings (app paused, then resumed): the poll starts again
    await leave(tester);
    requests.clear();
    await tester.pump(const Duration(seconds: 60));
    expect(requests, isEmpty);
    await comeBack(tester);
    await tester.pumpAndSettle();
    expect(requests, isNotEmpty);

    await tester.scrollUntilVisible(find.byKey(const Key('worker_reliability_done')), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.byKey(const Key('worker_reliability_done')));
    await tester.pumpAndSettle();
    expect(find.byType(WorkerReliabilityScreen), findsNothing);
    expect(find.byKey(const Key('worker_reliability_banner')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    // Next start: no guide again
    await tester.pumpWidget(const MaterialApp(home: WorkerMainNavigation()));
    await tester.pumpAndSettle();
    expect(find.byType(WorkerReliabilityScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the banner checks again on return, and can be closed', (tester) async {
    fakePhone(tester);
    await service.markGuideSeen();
    phone = xiaomi(optimised: false, notifications: false);

    await tester.pumpWidget(const MaterialApp(home: WorkerMainNavigation()));
    await tester.pumpAndSettle();
    expect(find.text('Notifications are off. You can miss new jobs.'), findsOneWidget);

    phone = xiaomi(optimised: false);
    await leave(tester);
    await comeBack(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worker_reliability_banner')), findsNothing);

    phone = xiaomi();
    await service.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('worker_reliability_banner_close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worker_reliability_banner')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('buttons ask for the right settings page and say when only app settings opened', (tester) async {
    fakePhone(tester);
    await tester.pumpWidget(const MaterialApp(home: WorkerReliabilityScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worker_reliability_warning_battery')), findsOneWidget);

    Future<void> press(String key) async {
      final button = find.byKey(Key(key));
      await tester.scrollUntilVisible(button, 100, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await press('worker_reliability_open_battery');
    expect(find.byType(SnackBar), findsNothing);
    openAnswer = 'app';
    await press('worker_reliability_open_autostart');
    expect(find.textContaining('app settings page'), findsOneWidget);
    await press('worker_reliability_open_notifications');
    await press('worker_reliability_app_settings');
    expect(opened, ['battery', 'autostart', 'notifications', 'app']);
  });

  testWidgets('a phone with no maker screen has no autostart card', (tester) async {
    fakePhone(tester);
    phone = {...xiaomi(), 'manufacturer': 'Google', 'brand': 'google'};
    await tester.pumpWidget(const MaterialApp(home: WorkerReliabilityScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worker_reliability_open_autostart')), findsNothing);
  });

  testWidgets('without the Android channel nothing is shown and nothing crashes', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WorkerMainNavigation()));
    await tester.pumpAndSettle();
    expect(find.byType(WorkerReliabilityScreen), findsNothing);
    expect(find.byKey(const Key('worker_reliability_banner')), findsNothing);
    expect(await tester.runAsync(() => service.open(WorkerSettingsPage.battery)), WorkerSettingsResult.failed);
    await tester.pumpWidget(const SizedBox());
  });
}
