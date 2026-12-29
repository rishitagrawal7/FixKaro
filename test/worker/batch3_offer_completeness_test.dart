import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/fake_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';

void main() {
  group('Batch 3 job offer completeness', () {
    testWidgets('Express badge, bonus, distance and ETA render on offer card', (tester) async {
      final repo = WorkerRepository.instance;
      final previous = List<WorkerTask>.from(repo.tasksNotifier.value);
      addTearDown(() => repo.tasksNotifier.value = previous);

      repo.tasksNotifier.value = [
        WorkerTask(
          id: 'exp-1',
          taskNumber: 'FXK-EXP1',
          title: 'AC Repair Express',
          category: 'AC',
          description: 'Urgent AC check',
          clientName: 'Amit',
          clientPhone: '9999999999',
          address: 'Vijay Nagar',
          city: 'Indore',
          pincode: '452010',
          scheduledDate: DateTime.now(),
          timeSlot: '10:00 AM - 11:00 AM',
          estimatedEarnings: 599,
          status: WorkerTaskStatus.pending,
          isExpress: true,
          expressBonusPaise: 10000,
          distanceKm: 5.2,
          etaMinutes: 15,
        ),
      ];

      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WorkerTasksView())));
      await tester.pump();

      expect(find.text('EXPRESS'), findsOneWidget);
      expect(find.text('+₹100'), findsOneWidget);
      expect(find.text('5.2 km · ~15 min'), findsOneWidget);
    });

    test('Double-tap guard prevents duplicate concurrent acceptTask calls', () async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
      final backend = FakeBackend();
      final repo = WorkerRepository.forTesting(WorkerApiClient(httpClient: backend.client()));
      final job = backend.addBooking();
      final f1 = repo.acceptTask(job.id);
      final f2 = repo.acceptTask(job.id);
      final results = await Future.wait([f1, f2]);
      expect(results, [true, true]);
      expect(backend.calls.where((c) => c.endsWith('/accept')), hasLength(1));
    });
  });
}
