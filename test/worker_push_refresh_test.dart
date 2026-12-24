import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/services/worker_fcm_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A push that says a job left or moved must reload the job list (review batch 8, F6).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('job pushes, including removed and rescheduled, reload the jobs', () async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    var calls = 0;
    await http.runWithClient(() async {
      WorkerRepository.instance.isLoggedInNotifier.value = true;
      for (final type in ['JOB_REMOVED', 'JOB_RESCHEDULED', 'JOB_ASSIGNED', 'JOB_CANCELLED']) {
        calls = 0;
        WorkerFcmService.instance.handleForegroundPayload({'type': type});
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(calls, greaterThan(0), reason: type);
      }
    }, () => MockClient((_) async {
          calls++;
          return http.Response(jsonEncode({'success': true, 'data': <Object>[]}), 200);
        }));
  });
}
