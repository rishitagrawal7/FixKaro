import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app never shows a job as accepted, declined or cancelled unless the server did it,
/// and never signs anyone in without the server.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<String> calls;

  WorkerRepository repoAnswering(int status, Map<String, Object?> body) {
    calls = [];
    final client = MockClient((request) async {
      calls.add('${request.method} ${request.url.path}');
      return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
    });
    return WorkerRepository.withApi(WorkerApiClient(httpClient: client));
  }

  WorkerTask job(WorkerTaskStatus status) => WorkerTask(
        id: 'job-1', taskNumber: 'FXK-1', title: 'Tap repair', category: 'Plumbing', description: '',
        clientName: 'Asha', clientPhone: '', address: 'Phool Bagh', city: 'Gwalior', pincode: '474001',
        scheduledDate: DateTime(2030), timeSlot: '09:00 AM', estimatedEarnings: 529, status: status,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token');
  });

  const busy = {'success': false, 'error': {'code': 'WORKER_ALREADY_BUSY', 'message': 'Finish your current job first.'}};
  const down = {'success': false, 'error': {'code': 'INTERNAL', 'message': 'Server error'}};

  test('a refused accept stays an offer, with the reason', () async {
    final repo = repoAnswering(409, busy);
    repo.tasksNotifier.value = [job(WorkerTaskStatus.pending)];
    expect(await repo.acceptTask('job-1'), isFalse);
    expect(repo.lastAcceptError, 'Finish your current job first.');
    expect(repo.tasksNotifier.value.single.status, WorkerTaskStatus.pending);
  });

  test('a failed accept is not shown as accepted either', () async {
    final repo = repoAnswering(500, down);
    repo.tasksNotifier.value = [job(WorkerTaskStatus.pending)];
    expect(await repo.acceptTask('job-1'), isFalse);
    expect(repo.tasksNotifier.value.single.status, WorkerTaskStatus.pending);
  });

  test('declining an assigned job that the server refuses keeps the job', () async {
    final repo = repoAnswering(400, {'success': false, 'error': {'code': 'INVALID', 'message': 'Already on the way.'}});
    repo.tasksNotifier.value = [job(WorkerTaskStatus.onTheWay)];
    expect(await repo.rejectTask('job-1', 'Bike broke down'), isFalse);
    expect(repo.lastActionError, 'Already on the way.');
    expect(repo.tasksNotifier.value.single.status, WorkerTaskStatus.onTheWay);
  });

  test('hiding an open offer needs no server', () async {
    final repo = repoAnswering(500, down);
    repo.tasksNotifier.value = [job(WorkerTaskStatus.pending)];
    expect(await repo.rejectTask('job-1', 'Too far'), isTrue);
    expect(calls, isEmpty);
    expect(repo.tasksNotifier.value.single.status, WorkerTaskStatus.rejected);
  });

  test('a wrong or unreachable sign-in never creates a session', () async {
    await FixKaroStorageService.instance.remove(WorkerApiClient.keyAccessToken);
    final repo = repoAnswering(400, {'success': false, 'error': {'code': 'INVALID_OTP', 'message': 'Wrong code'}});
    expect(await repo.verifyOtp(phone: '9999000002', otp: '123456'), isFalse);
    expect(repo.isLoggedInNotifier.value, isFalse);
    expect(FixKaroStorageService.instance.getString(WorkerApiClient.keyAccessToken), isNull);
  });

  test('requests that find the session expired share one refresh', () async {
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyRefreshToken, 'refresh-1');
    var refreshes = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/auth/refresh')) {
        refreshes++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return http.Response(jsonEncode({'success': true, 'data': {'accessToken': 'new', 'refreshToken': 'refresh-2'}}), 200);
      }
      final fresh = request.headers['Authorization'] == 'Bearer new';
      return http.Response(jsonEncode(fresh ? {'success': true, 'data': {}} : {'success': false, 'error': {'code': 'INVALID_TOKEN', 'message': 'expired'}}), fresh ? 200 : 401);
    });
    final api = WorkerApiClient(httpClient: client);
    await Future.wait([api.fetchProfile(), api.fetchServiceAreas(), api.fetchPayouts()]);
    expect(refreshes, 1);
    expect(api.refreshToken, 'refresh-2');
  });

  test('jobs given by dispatch appear in the list, parsed from the real response', () async {
    final assigned = File('test/fixtures/worker/jobs_assigned.json').readAsStringSync();
    final client = MockClient((request) async {
      final path = request.url.path;
      final body = path.endsWith('/jobs/assigned')
          ? assigned
          : jsonEncode({'success': true, 'data': path.endsWith('/jobs/eligible') ? [] : null});
      return http.Response(body, 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final repo = WorkerRepository.withApi(WorkerApiClient(httpClient: client));
    await repo.refreshTasksFromBackend();
    final expected = (jsonDecode(assigned)['data'] as List).single as Map<String, dynamic>;
    final task = repo.tasksNotifier.value.singleWhere((t) => t.id == expected['id']);
    expect(task.status, WorkerTaskStatus.accepted);
    expect(task.clientName, expected['clientName']);
    expect(task.estimatedEarnings, (expected['estimatedEarningsPaise'] as num) / 100);
  });

  test('a server error while refreshing keeps the worker signed in', () async {
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyRefreshToken, 'refresh-1');
    final client = MockClient((request) async => request.url.path.endsWith('/auth/refresh')
        ? http.Response('{"success":false}', 503)
        : http.Response(jsonEncode({'success': false, 'error': {'code': 'INVALID_TOKEN', 'message': 'expired'}}), 401));
    final api = WorkerApiClient(httpClient: client);
    await expectLater(api.fetchProfile(), throwsA(anything));
    expect(api.refreshToken, 'refresh-1');
    expect(api.accessToken, 'token');
  });

  test('a second tap on accept gets the first answer', () async {
    var accepts = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/accept')) {
        accepts++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return http.Response(jsonEncode(busy), 409);
      }
      return http.Response(jsonEncode({'success': true, 'data': null}), 200);
    });
    final repo = WorkerRepository.withApi(WorkerApiClient(httpClient: client));
    repo.tasksNotifier.value = [job(WorkerTaskStatus.pending)];
    final answers = await Future.wait([repo.acceptTask('job-1'), repo.acceptTask('job-1')]);
    expect(answers, [false, false]);
    expect(accepts, 1);
  });
}
