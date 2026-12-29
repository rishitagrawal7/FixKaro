import 'dart:typed_data';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_support_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_fcm_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:fixkaro_app/features/worker/presentation/widgets/worker_consent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late WorkerRepository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.setString(
      WorkerApiClient.keyAccessToken, 'worker-token',
    );
    backend = FakeBackend();
    repository = WorkerRepository.forTesting(
      WorkerApiClient(httpClient: backend.client()),
    );
  });

  test('foreground worker push refreshes jobs when the server changes an assignment', () {
    for (final type in ['JOB_RESCHEDULED', 'JOB_REMOVED', 'JOB_CANCELLED']) {
      expect(WorkerFcmService.refreshesJobsForPayload({
        'type': type,
        'bookingId': 'aaaaaaaa-0000-4000-8000-000000000001',
      }), isTrue);
    }
    expect(WorkerFcmService.refreshesJobsForPayload({'type': 'PAYOUT_PAID'}), isFalse);
  });

  test('partner chat copy tells the worker to keep payment details private', () {
    const key = 'worker.job_chat.safe_job_chat_phone';
    final localization = FixKaroLocalization.instance;
    addTearDown(() => localization.setLanguage('English', saveToProfile: false));
    localization.setLanguage('English', saveToProfile: false);
    expect(tr(key), contains('Keep phone numbers and payment details private.'));
    localization.setLanguage('Hindi', saveToProfile: false);
    expect(tr(key), contains('साझा न करें'));
  });

  testWidgets('a failed KYC read shows retry before the actual status', (tester) async {
    backend.down.add('/kyc/status');
    await tester.pumpWidget(MaterialApp(home: WorkerKycScreen(repository: repository)));
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.kyc.status_unavailable')), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    backend.down.clear();
    backend.calls.clear();
    await tester.tap(find.text(tr('worker.common.retry')));
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.kyc.status_unavailable')), findsNothing);
    expect(backend.calls.where((call) => call == 'GET /worker/kyc/status'), hasLength(1));
  });

  testWidgets('an empty KYC response does not say no document was submitted', (tester) async {
    final client = MockClient((_) async => http.Response(
      '{"success":true,"data":{}}', 200,
      headers: {'content-type': 'application/json'},
    ));
    final worker = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
    await tester.pumpWidget(MaterialApp(home: WorkerKycScreen(repository: worker)));
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.kyc.status_unavailable')), findsOneWidget);
  });

  testWidgets('a retained document cannot retry upload when consent is unchecked', (tester) async {
    await tester.runAsync(WorkerConsent.recordIdConsent);
    var uploadCount = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/uploads/kyc')) {
        uploadCount++;
        return http.Response(
          '{"success":false,"error":{"code":"UPLOADS_UNAVAILABLE","message":"Upload unavailable"}}',
          503,
          headers: {'content-type': 'application/json'},
        );
      }
      return backend.handle(request);
    });
    final worker = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
    tester.view.physicalSize = const Size(1000, 1700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: WorkerKycScreen(
      repository: worker,
      pickDocumentImage: (_) async => XFile('assets/branding/fixkaro_symbol.png'),
      prepareDocumentImage: (_) async =>
          Uint8List.fromList([
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // signature, then the end chunk
          0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
        ]),
    )));
    await tester.pumpAndSettle();
    final addPhoto = find.text(tr('worker.kyc.add_document_photo'));
    await tester.ensureVisible(addPhoto);
    await tester.tap(addPhoto);
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr('worker.common.choose_from_gallery')));
    await tester.pumpAndSettle();
    final retry = find.widgetWithText(TextButton, tr('worker.common.retry'));
    expect(tester.widget<TextButton>(retry).onPressed, isNotNull);

    final checkbox = find.byType(Checkbox);
    await tester.ensureVisible(checkbox);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(retry).onPressed, isNull);
    expect(uploadCount, 1);
  });

  testWidgets('failed support thread read offers retry without claiming zero replies', (tester) async {
    final ticket = await tester.runAsync(() => repository.createSupportTicket(
      category: 'JOB_ISSUE', subject: 'Help', description: 'Cannot open a job.',
    ));
    expect(ticket, isNotNull);
    backend.down.add('/messages');
    await tester.pumpWidget(MaterialApp(home: WorkerTicketDetailScreen(
      ticket: ticket!, repository: repository,
    )));
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.support.messages_unavailable')), findsOneWidget);
    expect(find.text(tr('worker.support.no_response_messages_yet')), findsNothing);

    backend.down.clear();
    await tester.tap(find.text(tr('worker.common.retry')));
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.support.messages_unavailable')), findsNothing);
    expect(find.text('Cannot open a job.'), findsWidgets);
  });

  testWidgets('legacy deletion request stays pending if cancellation fails', (tester) async {
    backend.workerDeletionStatus = 'PENDING';
    await tester.pumpWidget(MaterialApp(home: WorkerAccountDeletionDialog(repository: repository)));
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.profile.deletion_pending')), findsOneWidget);
    expect(find.text(tr('worker.profile.submit_request')), findsNothing);

    backend.down.add('/deletion-request/cancel');
    await tester.tap(find.text(tr('worker.profile.cancel_deletion_request')));
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.profile.deletion_cancel_failed')), findsOneWidget);
    expect(backend.workerDeletionStatus, 'PENDING');

    backend.down.clear();
    await tester.tap(find.text(tr('worker.profile.cancel_deletion_request')));
    await tester.pumpAndSettle();
    expect(find.text(tr('worker.profile.deletion_cancelled')), findsOneWidget);
    expect(backend.workerDeletionStatus, 'CANCELLED');
  });
}
