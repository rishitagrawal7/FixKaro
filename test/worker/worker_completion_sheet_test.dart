import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/real_font.dart';

/// Completing a job asks for the customer's PIN once, in the field that is actually sent.
void main() {
  setUpAll(loadRealFont);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  testWidgets('the completion sheet has one PIN field', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    WorkerRepository.instance.tasksNotifier.value = [
      WorkerTask(
        id: 'job-9', taskNumber: 'FXK-9', title: 'Tap repair', category: 'Plumbing', description: '',
        clientName: 'Asha', clientPhone: '', address: '14-B Phool Bagh', city: 'Gwalior', pincode: '474001',
        scheduledDate: DateTime(2030), timeSlot: '09:00 AM', estimatedEarnings: 529,
        status: WorkerTaskStatus.inProgress,
      ),
    ];
    await tester.pumpWidget(const MaterialApp(home: WorkerTaskDetailsScreen(taskId: 'job-9')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(tr('worker_complete_job')).last);
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.byKey(const Key('completion_pin_field')), findsOneWidget);
    final pinFields = find.byWidgetPredicate((w) =>
        w is TextField && (w.decoration?.labelText ?? '').toLowerCase().contains('pin'));
    expect(pinFields, findsOneWidget);
  });

  testWidgets('a completed job offers to confirm cash, and does not claim it is settled', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    WorkerRepository.instance.tasksNotifier.value = [
      WorkerTask(
        id: 'job-10', taskNumber: 'FXK-10', title: 'Tap repair', category: 'Plumbing', description: '',
        clientName: 'Asha', clientPhone: '', address: '14-B Phool Bagh', city: 'Gwalior', pincode: '474001',
        scheduledDate: DateTime(2030), timeSlot: '09:00 AM', estimatedEarnings: 529,
        status: WorkerTaskStatus.completed,
      ),
    ];
    await tester.pumpWidget(const MaterialApp(home: WorkerTaskDetailsScreen(taskId: 'job-10')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('confirm_cash_button')), findsOneWidget);
    expect(find.textContaining('Settled'), findsNothing);
    expect(find.byKey(const Key('view_receipt_button')), findsOneWidget);
  });
}
