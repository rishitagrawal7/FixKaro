import 'dart:io';

import 'package:fixkaro_app/core/config/app_version.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/app_config_service.dart';
import 'package:fixkaro_app/core/widgets/app_status_views.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_maintenance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final service = AppConfigService.instance;

  Future<void> loadWith(String body, {int status = 200, String version = '1.0.0'}) async {
    final client = ApiClient(httpClient: MockClient((_) async => http.Response(body, status)));
    await service.initialize(currentVersion: version, client: client);
  }

  String config(String fields) => '{"success":true,"data":{"app":"CUSTOMER_APP","version":1,"config":{$fields}}}';

  tearDown(() {
    service.configNotifier.value = null;
    service.isForceUpdateRequiredNotifier.value = false;
    service.isUpdateAvailableNotifier.value = false;
  });

  test('kAppVersion matches pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.split(':')[1].trim().split('+').first, kAppVersion);
  });

  test('forced without a download link never locks out: a dismissible banner instead', () async {
    for (final link in ['', ',"storeUrl":""', ',"storeUrl":"http://example.com/a.apk"']) {
      await loadWith(config('"forceUpdate":true,"minAppVersion":"9.0.0"$link'));
      expect(service.isForceUpdateRequiredNotifier.value, isFalse, reason: link);
      expect(service.isUpdateAvailableNotifier.value, isTrue, reason: link);
    }
  });

  test('a link but forcing off is a banner, not a block', () async {
    await loadWith(config('"minAppVersion":"9.0.0","storeUrl":"https://example.com/a.apk"'));
    expect(service.isForceUpdateRequiredNotifier.value, isFalse);
    expect(service.isUpdateAvailableNotifier.value, isTrue);
  });

  test('below the minimum blocks; below only the latest offers a banner', () async {
    await loadWith(config(
        '"forceUpdate":true,"minAppVersion":"1.1.0","latestAppVersion":"1.2.0","storeUrl":"https://example.com/a.apk"'));
    expect(service.isForceUpdateRequiredNotifier.value, isTrue);
    expect(service.isUpdateAvailableNotifier.value, isFalse);

    await loadWith(config('"forceUpdate":true,"minAppVersion":"1.0.0","latestAppVersion":"1.2.0"'));
    expect(service.isForceUpdateRequiredNotifier.value, isFalse);
    expect(service.isUpdateAvailableNotifier.value, isTrue);
  });

  test('a dismissed version is not offered again, a newer one is', () async {
    await loadWith(config('"latestAppVersion":"1.3.0"'));
    service.dismissUpdateBanner();
    await loadWith(config('"latestAppVersion":"1.3.0"'));
    expect(service.isUpdateAvailableNotifier.value, isFalse);
    await loadWith(config('"latestAppVersion":"1.4.0"'));
    expect(service.isUpdateAvailableNotifier.value, isTrue);
  });

  test('errors and garbage fail open', () async {
    for (final (body, status) in [
      ('not json', 200),
      ('{"success":false}', 500),
      ('[]', 200),
      (config('"forceUpdate":true,"minAppVersion":"9.x","latestAppVersion":"soon"'), 200),
      (config('"forceUpdate":"yes","minAppVersion":{"a":1}'), 200),
    ]) {
      service.isForceUpdateRequiredNotifier.value = false;
      await loadWith(body, status: status);
      expect(service.isForceUpdateRequiredNotifier.value, isFalse, reason: body);
      expect(service.isUpdateAvailableNotifier.value, isFalse, reason: body);
    }
  });

  test('only an https link from config is used', () async {
    await loadWith(config('"storeUrl":"javascript:alert(1)"'));
    expect(service.updateUrl, isNull);
    await loadWith(config('"storeUrl":"https://example.com/a.apk"'));
    expect(service.updateUrl.toString(), 'https://example.com/a.apk');
  });

  testWidgets('without a link the blocking screens explain, with no dead button', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AppUpdateRequiredView(onCheckAgain: () {})));
    expect(find.byKey(const Key('app_status_update_now')), findsNothing);
    expect(find.textContaining('Ask the FixKaro team'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: WorkerMaintenanceScreen(isForceUpdate: true)));
    expect(find.byKey(const Key('worker_update_now')), findsNothing);
    expect(find.textContaining('Ask the FixKaro team'), findsOneWidget);
  });

  testWidgets('update banner opens the link and can be dismissed', (tester) async {
    service.configNotifier.value = {'storeUrl': 'https://example.com/a.apk'};
    service.isUpdateAvailableNotifier.value = true;
    final opened = <Uri>[];
    await tester.pumpWidget(MaterialApp(
      home: UpdateAvailableHost(
        openLink: (url) async {
          opened.add(url);
          return true;
        },
        child: const Scaffold(body: Text('home')),
      ),
    ));
    await tester.tap(find.byKey(const Key('update_banner_update')));
    expect(opened.single.host, 'example.com');
    await tester.tap(find.byKey(const Key('update_banner_later')));
    await tester.pump();
    expect(find.byKey(const Key('update_banner')), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });
}
