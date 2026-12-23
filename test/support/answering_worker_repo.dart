import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A signed-in worker repository whose server answers every request with `{success: true, data: [data]}`.
/// Screens that load data show an error when offline, so "renders" tests need a server that answered.
Future<WorkerRepository> answeringWorkerRepo(WidgetTester tester, Object data) async =>
    (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
      final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((_) async => http.Response(
            jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json'}))));
      r.isLoggedInNotifier.value = true;
      return r;
    }))!;
