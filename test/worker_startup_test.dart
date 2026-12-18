import 'dart:async';
import 'dart:io';

import 'package:fixkaro_app/features/worker/services/worker_startup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const quick = Duration(milliseconds: 60);

  test('runApp comes before any Firebase, notification or connectivity work', () {
    final source = File('lib/worker_main.dart').readAsStringSync();
    final beforeRunApp = source.substring(source.indexOf('Future<void> main()'), source.indexOf('runApp(const WorkerApp())'));
    for (final slow in ['Firebase.initializeApp', 'WorkerFcmService', 'WorkerConnectivityService']) {
      expect(beforeRunApp.contains(slow), isFalse, reason: '$slow must start after runApp');
    }
    final afterRunApp = source.substring(source.indexOf('runApp(const WorkerApp())'));
    expect(afterRunApp.contains('WorkerStartup.startBackgroundServices'), isTrue);
  });

  test('services that never answer cannot hold anything: each gives up after its own limit and nothing throws', () async {
    final never = Completer<void>().future;
    final started = DateTime.now();
    await WorkerStartup.startBackgroundServices(
      initFirebase: () => never,
      initNotifications: () => never,
      initConnectivity: () => never,
      firebaseLimit: quick,
      notificationsLimit: quick,
      connectivityLimit: quick,
    );
    expect(DateTime.now().difference(started), lessThan(const Duration(seconds: 2)));
  });

  test('a slow Firebase is not given up on: notifications and crash reporting start when it finishes', () async {
    final order = <String>[];
    await WorkerStartup.startBackgroundServices(
      initFirebase: () async { await Future<void>.delayed(const Duration(milliseconds: 150)); order.add('firebase'); },
      initNotifications: () async => order.add('notifications'),
      initConnectivity: () async => order.add('connectivity'),
      onFirebaseReady: () => order.add('crash reporting on'),
      firebaseLimit: const Duration(milliseconds: 40),
    );
    expect(order, ['connectivity']);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(order, ['connectivity', 'firebase', 'crash reporting on', 'notifications']);
  });

  test('notifications wait for Firebase and are skipped when it failed; connectivity does not wait for either', () async {
    final calls = <String>[];
    await WorkerStartup.startBackgroundServices(
      initFirebase: () async { calls.add('firebase'); throw StateError('no play services'); },
      initNotifications: () async => calls.add('notifications'),
      initConnectivity: () async => calls.add('connectivity'),
    );
    expect(calls, ['firebase', 'connectivity']);
  });

  test('a slow notification permission dialog does not delay the connectivity check', () async {
    final order = <String>[];
    final permission = Completer<void>();
    final done = WorkerStartup.startBackgroundServices(
      initFirebase: () async => order.add('firebase'),
      initNotifications: () async { order.add('notifications asked'); await permission.future; order.add('notifications answered'); },
      initConnectivity: () async => order.add('connectivity'),
      onFirebaseReady: () => order.add('crash reporting on'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(order, ['firebase', 'crash reporting on', 'connectivity', 'notifications asked']);
    permission.complete();
    await done;
    expect(order.last, 'notifications answered');
  });
}
