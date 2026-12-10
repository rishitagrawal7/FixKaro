import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';

void main() {
  group('Item 3: Offline Cache & Queue Privacy, Encryption & Purge', () {
    test('minimizes PII, encrypts offline queue, and purges on logout & session expiry', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      FixKaroStorageService.instance.setPrefsForTesting(prefs);

      final sync = WorkerOfflineSyncService.instance;
      final repo = WorkerRepository.instance;
      WorkerConnectivityService.instance.isOnlineNotifier.value = false;
      sync.queueNotifier.value = [];

      final action = await sync.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'job_priv_1',
        payload: {
          'status': 'IN_PROGRESS',
          'customerPhone': '+919876543210',
          'fullAddress': '42 Secret Street',
        },
      );

      expect(action.payload.containsKey('customerPhone'), isFalse);
      expect(action.payload.containsKey('fullAddress'), isFalse);

      final rawStored = prefs.getString('worker_offline_sync_queue_v1');
      expect(rawStored, isNotNull);
      expect(rawStored!.contains('job_priv_1'), isFalse);
      expect(rawStored.contains('IN_PROGRESS'), isFalse);

      repo.profileNotifier.value = const WorkerProfile(name: 'Test Worker');
      await repo.logout();
      expect(sync.queueNotifier.value, isEmpty);
      expect(prefs.getString('worker_offline_sync_queue_v1'), isNull);
      expect(repo.profileNotifier.value.name, isNot('Test Worker'));

      await sync.enqueueAction(
        actionType: 'UPDATE_JOB_STATUS',
        targetId: 'job_priv_2',
        payload: {'status': 'COMPLETED'},
      );
      expect(sync.queueNotifier.value.length, 1);

      repo.handleSessionExpired();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sync.queueNotifier.value, isEmpty);
      expect(prefs.getString('worker_offline_sync_queue_v1'), isNull);
    });

    test('WorkerTask.minimizedForCache masks phone and full address for non-active jobs', () {
      final completed = WorkerTask(
        id: 't_min',
        taskNumber: 'FK-MIN',
        title: 'Plumbing',
        category: 'Plumbing',
        description: 'Fix tap',
        clientName: 'Asha',
        clientPhone: '+919876543210',
        address: 'House 12, Sector 18, Noida',
        city: 'Noida',
        pincode: '201301',
        scheduledDate: DateTime.now(),
        timeSlot: '10:00 AM',
        estimatedEarnings: 300,
        status: WorkerTaskStatus.completed,
      );
      final min = completed.minimizedForCache();
      expect(min.clientPhone, '••••3210');
      expect(min.address, 'Noida');
    });
  });
}
