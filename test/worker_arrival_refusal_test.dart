import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/services/worker_location_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';

// A refused arrival (2 km away, or no GPS fix) used to be queued as an "offline" action
// and the app carried on as if the worker had arrived.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  WorkerTask task(String id) => WorkerTask(
        id: id,
        taskNumber: 'FK-ARR',
        title: 'AC Service',
        description: '',
        category: 'AC',
        address: 'Phool Bagh',
        city: 'Gwalior',
        pincode: '474001',
        clientName: 'Priya',
        clientPhone: '9999000003',
        status: WorkerTaskStatus.onTheWay,
        estimatedEarnings: 500,
        timeSlot: '10:00 AM',
        scheduledDate: DateTime.now(),
        photoUrls: const [],
        timeline: const [],
      );

  Future<WorkerRepository> repoAnswering(int status, Map<String, dynamic> body, List<String> calls) async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    final client = MockClient((req) async {
      if (req.url.path.endsWith('/arrive')) {
        calls.add(req.body);
        return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'success': true, 'data': []}), 200, headers: {'content-type': 'application/json'});
    });
    final repo = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
    repo.isLoggedInNotifier.value = true;
    return repo;
  }

  for (final code in ['NOT_AT_LOCATION', 'LOCATION_REQUIRED']) {
    test('$code is shown to the worker, not queued, and not marked arrived', () async {
      final calls = <String>[];
      final repo = await repoAnswering(
        422,
        {'success': false, 'error': {'code': code, 'message': 'You are 2214m from the job location (limit: 300m).'}},
        calls,
      );
      repo.tasksNotifier.value = [task('job-$code')];
      final queuedBefore = WorkerOfflineSyncService.instance.pendingCount;

      await expectLater(
        repo.arriveAtLocation('job-$code', latitude: 26.23, longitude: 78.17),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', code)),
      );
      expect(calls, hasLength(1));
      expect(WorkerOfflineSyncService.instance.pendingCount, queuedBefore);
      expect(repo.getTaskById('job-$code')!.timeline.any((t) => t.title.contains('Arrived')), isFalse);
    });
  }

  test('an override is sent as manualOverride and records arrival', () async {
    final calls = <String>[];
    final repo = await repoAnswering(200, {'success': true, 'data': {'flaggedForReview': true}}, calls);
    repo.tasksNotifier.value = [task('job-ovr')];

    expect(await repo.arriveAtLocation('job-ovr', manualOverride: true), isTrue);
    expect(jsonDecode(calls.single), containsPair('manualOverride', true));
    expect(repo.getTaskById('job-ovr')!.timeline.any((t) => t.title.contains('Arrived')), isTrue);
  });

  test('arrival can fall back to a live-tracking fix under 2 minutes old', () {
    final at = DateTime(2026, 12, 11, 10);
    final pos = Position(
      latitude: 26.2124, longitude: 78.1772, timestamp: at, accuracy: 8, altitude: 0,
      altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0,
    );
    final service = WorkerLocationService.instance..recordFixForTesting(pos, at);
    expect(service.recentFix(now: at.add(const Duration(seconds: 90)))?.latitude, 26.2124);
    expect(service.recentFix(now: at.add(const Duration(minutes: 3))), isNull);
  });
}
