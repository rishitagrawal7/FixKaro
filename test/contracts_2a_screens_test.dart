import 'dart:convert';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/network/user_message.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/address_form_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_tracking_sheet.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_auth_modal.dart';
import 'package:fixkaro_app/features/profile/presentation/customer_support_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_certificates_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_job_chat_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_reviews_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_support_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_task_details_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_language_voice_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/real_font.dart';

/// flutter-contracts-2a screens: the fake server answers with the shapes the real backend sends.

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

http.Response _ok(Object data) => _json(200, {'success': true, 'data': data});

http.Response _fail(int status, String code) =>
    _json(status, {'success': false, 'error': {'code': code, 'message': 'refused by test server'}});

http.Response Function(http.Request) _answer = (_) => _fail(404, 'NOT_FOUND');
final _sent = <http.Request>[];
final _client = MockClient((request) async {
  _sent.add(request);
  return _answer(request);
});

Future<T> _onServer<T>(Future<T> Function() body) => http.runWithClient(body, () => _client);

Map<String, dynamic> _bodyOf(String method, String pathEnd) {
  final request = _sent.singleWhere((r) => r.method == method && r.url.path.endsWith(pathEnd));
  return jsonDecode(request.body) as Map<String, dynamic>;
}

void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(600, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _createdAt = '2026-01-05T04:30:00.000Z';

WorkerTask _jobInProgress() => WorkerTask(
      id: 'job-9', taskNumber: 'FXK-9', title: 'Tap repair', category: 'Plumbing', description: '',
      clientName: 'Asha', clientPhone: '', address: '14-B Phool Bagh', city: 'Gwalior', pincode: '474001',
      scheduledDate: DateTime(2030), timeSlot: '09:00 AM', estimatedEarnings: 529,
      status: WorkerTaskStatus.inProgress,
    );

/// A WorkerJobChecklistItem row: `id` is the row's UUID, `itemKey` is what the server keys on.
Map<String, Object?> _checklistRow(String id, String itemKey, String title) => {
      'id': id, 'bookingId': 'job-9', 'workerId': 'worker-1', 'itemKey': itemKey, 'title': title,
      'required': true, 'completed': false, 'completedAt': null, 'createdAt': _createdAt, 'updatedAt': _createdAt,
    };

/// GET /bookings/:id/tracking
Map<String, Object?> _tracking(String progress) => {
      'bookingId': 'bk-1', 'bookingReference': 'FXK-BK-1', 'bookingStatus': 'WORK_IN_PROGRESS', 'isAssigned': true,
      'worker': {'fullName': 'Ramesh', 'ratingAvg': 4.5, 'totalJobs': 12},
      'eta': null, 'lastKnownLocation': null, 'workerLocation': null, 'lastUpdatedAt': _createdAt,
      'workerArrival': {'hasArrived': false, 'arrivedAt': null, 'waitingPeriodMinutes': 15, 'waitingExpiredAt': null, 'waitingExpired': false},
      'executionProgress': progress, 'customerConfirmedAt': null,
    };

void main() {
  setUpAll(() async {
    await loadRealFont();
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
    // The shared repositories keep the HTTP client they are first built with: give them the test server
    await _onServer(() async {
      WorkerRepository.instance.isLoggedInNotifier.value = true;
      AuthRepository.instance;
    });
  });

  setUp(() {
    _sent.clear();
    _answer = (_) => _fail(404, 'NOT_FOUND');
  });

  testWidgets('B-03: ticking a checklist row sends its itemKey, not the row id', (tester) => _onServer(() async {
        _tallScreen(tester);
        _answer = (r) => r.url.path.contains('/checklist')
            ? _ok([_checklistRow('7b0c2f4e-1111-4222-8333-944455556666', 'chk_inspect', 'Inspect job site & tools')])
            : _fail(404, 'NOT_FOUND');
        WorkerRepository.instance.tasksNotifier.value = [_jobInProgress()];
        await tester.pumpWidget(const MaterialApp(home: WorkerTaskDetailsScreen(taskId: 'job-9')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Inspect job site & tools'));
        await tester.tap(find.text('Inspect job site & tools'));
        await tester.pumpAndSettle();

        expect(_sent.where((r) => r.method == 'PATCH').map((r) => r.url.path.split('/').last), ['chk_inspect']);
        await tester.pumpWidget(const SizedBox());
      }));

  testWidgets('B-04: ready for completion is sent only on the explicit confirm, never on opening the sheet', (tester) => _onServer(() async {
        _tallScreen(tester);
        _answer = (r) => r.url.path.endsWith('/progress')
            ? _ok({'bookingId': 'job-9', 'progress': 'READY_FOR_COMPLETION'})
            : _fail(404, 'NOT_FOUND');
        WorkerRepository.instance.tasksNotifier.value = [_jobInProgress()];
        await tester.pumpWidget(const MaterialApp(home: WorkerTaskDetailsScreen(taskId: 'job-9')));
        await tester.pumpAndSettle();
        expect(_sent.where((r) => r.url.path.endsWith('/progress')), isEmpty);

        await tester.tap(find.text(WorkerLanguageVoiceService.instance.t('complete_service')));
        await tester.pumpAndSettle();
        expect(_sent.where((r) => r.url.path.endsWith('/progress')), isEmpty, reason: 'opening the sheet says nothing');

        // Cancelling the question sends nothing either
        await tester.tap(find.byKey(const Key('ask_customer_confirm')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(tr('worker.common.cancel')));
        await tester.pumpAndSettle();
        expect(_sent.where((r) => r.url.path.endsWith('/progress')), isEmpty);

        await tester.tap(find.byKey(const Key('ask_customer_confirm')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ask_customer_confirm_yes')));
        await tester.pumpAndSettle();
        expect(_bodyOf('PATCH', '/api/v1/bookings/job-9/progress'), {'progress': 'READY_FOR_COMPLETION'});
        expect(tester.widget<Text>(find.byKey(const Key('ask_customer_result'))).data, tr('worker.task_details.customer_can_confirm_now'));
        await tester.pumpWidget(const SizedBox());
      }));

  testWidgets('B-04: the customer can confirm only once the work is marked ready', (tester) => _onServer(() async {
        _tallScreen(tester);
        var progress = 'IN_PROGRESS';
        _answer = (_) => _ok(_tracking(progress));
        await tester.pumpWidget(const MaterialApp(
            home: Scaffold(body: BookingTrackingSheet(bookingId: 'bk-1', bookingReference: 'FXK-BK-1'))));
        await tester.pumpAndSettle();
        expect(find.text(tr('booking_tracking.confirm_completed')), findsNothing);

        progress = 'READY_FOR_COMPLETION';
        await tester.tap(find.byIcon(Icons.refresh_rounded));
        await tester.pumpAndSettle();
        expect(find.text(tr('booking_tracking.confirm_completed')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }));

  testWidgets('B-06: worker tickets use the server categories', (tester) => _onServer(() async {
        _tallScreen(tester);
        _answer = (r) => r.method == 'POST' ? _ok({'id': 't-1', 'category': 'PAYMENT', 'status': 'OPEN'}) : _ok(<Object>[]);
        await tester.pumpWidget(const MaterialApp(home: WorkerSupportScreen()));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.add_comment_rounded));
        await tester.pumpAndSettle();

        final categories = tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>).first);
        // VALID_TICKET_CATEGORIES in the backend
        expect(categories.items!.map((i) => i.value), ['PAYMENT', 'JOB_ISSUE', 'ACCOUNT', 'TECHNICAL', 'OTHER']);

        await tester.enterText(find.byKey(const Key('worker_ticket_subject')), 'Payment missing');
        await tester.enterText(find.byKey(const Key('worker_ticket_description')), 'Details');
        await tester.ensureVisible(find.byKey(const Key('worker_ticket_submit')));
        await tester.tap(find.byKey(const Key('worker_ticket_submit')));
        await tester.pumpAndSettle();
        expect(_bodyOf('POST', '/worker/support/tickets')['category'], 'PAYMENT');
        await tester.pumpWidget(const SizedBox());
      }));

  testWidgets('B-07: a certificate is sent with type and issue date, and shown with its status', (tester) => _onServer(() async {
        _tallScreen(tester);
        _answer = (r) {
          if (r.method == 'POST') {
            final body = jsonDecode(r.body) as Map<String, dynamic>;
            // The backend refuses the request without all three
            if (body['certificateType'] == null || body['issuingAuthority'] == null || body['issueDate'] == null) {
              return _fail(400, 'BAD_REQUEST');
            }
            return _json(201, {'success': true, 'data': {...body, 'id': 'c-2', 'status': 'PENDING'}});
          }
          return _ok([
            {
              'id': 'c-1', 'workerId': 'worker-1', 'serviceId': null, 'certificateType': 'ITI Electrician',
              'certificateNumber': 'NSDC-1', 'issuingAuthority': 'NSDC', 'issueDate': '2024-05-01T00:00:00.000Z',
              'expiryDate': null, 'documentUrl': null, 'status': 'VERIFIED', 'rejectionReason': null,
              'createdAt': _createdAt, 'updatedAt': _createdAt,
            }
          ]);
        };
        await tester.pumpWidget(const MaterialApp(home: WorkerCertificatesScreen()));
        await tester.pumpAndSettle();
        expect(find.text('ITI Electrician'), findsOneWidget);
        expect(find.text('Verified'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.add_rounded).first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'Wireman Licence');
        await tester.enterText(find.byType(TextField).at(1), 'MP Licensing Board');
        await tester.tap(find.byKey(const Key('worker_certificate_issue_date')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('worker_certificate_submit')));
        await tester.tap(find.byKey(const Key('worker_certificate_submit')));
        await tester.pumpAndSettle();

        final body = _bodyOf('POST', '/worker/certificates');
        expect(body['certificateType'], 'Wireman Licence');
        expect(body['issuingAuthority'], 'MP Licensing Board');
        expect(body['issueDate'], DateTime.now().toIso8601String().split('T').first);
        expect(find.byKey(const Key('worker_certificate_submit')), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }));

  testWidgets('B-08: reviews show the score, text and review count the server sends', (tester) => _onServer(() async {
        _tallScreen(tester);
        _answer = (r) => r.url.path.endsWith('/ratings/summary')
            ? _ok({'averageRating': 4.5, 'totalReviews': 2})
            : _ok([
                {'id': 'r-1', 'bookingId': 'b-1', 'score': 5, 'reviewText': 'Very neat work', 'createdAt': _createdAt, 'customerName': 'Customer (3210)'},
                {'id': 'r-2', 'bookingId': 'b-2', 'score': 4, 'reviewText': null, 'createdAt': _createdAt, 'customerName': 'Customer'},
              ]);
        await tester.pumpWidget(const MaterialApp(home: WorkerReviewsScreen()));
        await tester.pumpAndSettle();

        expect(find.text(tr('worker.reviews.totalratings_total_reviews', {'totalRatings': 2})), findsOneWidget);
        expect(find.text('Very neat work'), findsOneWidget);
        expect(find.text('5.0'), findsOneWidget);
        expect(find.text('4.0'), findsOneWidget);
        // Breakdown: nothing from 1 to 3 stars, one each for 4 and 5
        expect(tester.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).map((b) => b.value),
            [0.5, 0.5, 0, 0, 0]);
        await tester.pumpWidget(const SizedBox());
      }));

  testWidgets('B-12: the office reply (agentNotes) shows on the ticket', (tester) => _onServer(() async {
        _tallScreen(tester);
        _answer = (_) => _ok({
              'tickets': [
                {
                  'id': 't-1', 'customerId': 'u-1', 'bookingId': null, 'category': 'PAYMENT', 'subject': 'Charged twice',
                  'description': 'Please check', 'status': 'RESOLVED', 'agentNotes': 'Refund sent to your UPI',
                  'createdAt': _createdAt, 'updatedAt': _createdAt,
                }
              ],
              'total': 1, 'page': 1, 'limit': 20, 'totalPages': 1,
            });
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: CustomerTicketsTab())));
        await tester.pumpAndSettle();
        expect(find.text('Refund sent to your UPI'), findsOneWidget);
      }));

  testWidgets('B-13: chat times are the phone\'s time, not UTC', (tester) => _onServer(() async {
        _tallScreen(tester);
        _answer = (r) => r.method == 'GET'
            ? _ok([
                {'id': 'm-1', 'bookingId': 'job-9', 'senderId': 'u-1', 'senderRole': 'CUSTOMER',
                  'messageText': 'Please ring the bell', 'attachmentUrl': null, 'createdAt': _createdAt}
              ])
            : _ok(<String, Object>{});
        await tester.pumpWidget(const MaterialApp(home: WorkerJobChatScreen(jobId: 'job-9', clientName: 'Asha', taskNumber: 'FXK-9')));
        await tester.pumpAndSettle();

        // Meaningful wherever the test machine is not on UTC (India is +05:30)
        final local = DateTime.parse(_createdAt).toLocal();
        final shown = '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
        expect(find.text(shown), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }));

  test('B-15: a disputed booking is finished, not upcoming', () {
    final booking = BookingModel.fromJson({'id': 'b-1', 'status': 'DISPUTED', 'createdAt': _createdAt});
    expect(booking.statusEnum, BookingStatus.serviceCompleted);
    expect(booking.statusEnum.isTerminal, isTrue);
  });

  testWidgets('A-03: a refused address change shows an error and is not kept on the phone', (tester) => _onServer(() async {
        _tallScreen(tester);
        const saved = UserAddress(
          id: 'addr-1', title: 'Home', houseFlatNumber: '12', street: 'MG Road', area: 'Lashkar', city: 'Gwalior',
          state: 'Madhya Pradesh', pincode: '474001', contactNumber: '9876543210',
        );
        BookingRepository.instance.addressesNotifier.value = [saved];
        _answer = (_) => _fail(400, 'VALIDATION_ERROR');
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: AddressFormSheet(addressToEdit: saved.copyWith(street: 'Station Road')))));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(tr('address_form.update_address')));
        await tester.tap(find.text(tr('address_form.update_address')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('address_save_error')), findsOneWidget);
        expect(BookingRepository.instance.addressesNotifier.value.single.street, 'MG Road');

        // Adding one is the same: nothing without a server id is kept
        await expectLater(BookingRepository.instance.createAddressOnBackend(saved.copyWith(id: '')), throwsA(isA<ApiException>()));
        expect(BookingRepository.instance.addressesNotifier.value, hasLength(1));
      }));

  testWidgets('A-13: web sign-in explains the daily OTP limit and a professional\'s number', (tester) => _onServer(() async {
        _tallScreen(tester);
        var sendRefused = true;
        _answer = (r) {
          if (r.url.path.endsWith('/verify-otp')) return _fail(409, 'PHONE_REGISTERED_AS_WORKER');
          return sendRefused ? _fail(429, 'DAILY_OTP_LIMIT') : _ok({'message': 'OTP sent'});
        };
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: CustomerWebAuthModal())));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '9876543210');
        await tester.tap(find.text(tr('web.auth.send_otp')));
        await tester.pumpAndSettle();
        const dailyLimit = ApiException(code: 'DAILY_OTP_LIMIT', message: '', statusCode: 429);
        expect(userMessage(dailyLimit), isNot(tr('err_generic')));
        expect(find.text(userMessage(dailyLimit)), findsOneWidget);

        sendRefused = false;
        await tester.tap(find.text(tr('web.auth.send_otp')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, '123456');
        await tester.tap(find.text(tr('web.auth.verify_log_in')));
        await tester.pumpAndSettle();
        expect(find.text(tr('err_phone_is_worker')), findsOneWidget);
      }));
}
