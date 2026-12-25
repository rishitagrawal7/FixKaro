import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/payment_model.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_catalog.dart';

import 'support/fake_backend.dart';

/// TEST_GAP_AUDIT.md top-30, Agent 1 items (money, booking and worker steps first).
/// Every test drives a fake server with the backend's response shapes; no network, no shared state.

http.Response json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response fail(int status, String code) =>
    json(status, {'success': false, 'error': {'code': code, 'message': 'refused by test server'}});

/// Runs [body] with every HTTP call answered by [handler].
Future<void> withHandler(Future<http.Response> Function(http.Request req) handler, Future<void> Function() body) =>
    http.runWithClient(body, () => MockClient(handler));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  group('TG-22: a failed booking create never shows "Booking Confirmed!"', () {
    setUp(() {
      AuthRepository.instance.currentUserNotifier.value = const AuthUser(id: 'usr-gap', phone: '+91 90000 00001', role: 'CUSTOMER');
      ProfileRepository.instance.login(
        profile: UserProfile(id: 'usr-gap', name: 'Test', email: 't@example.com', phone: '+91 90000 00001', memberSince: DateTime(2025, 1, 1)),
      );
    });

    for (final (label, handler) in <(String, Future<http.Response> Function(http.Request))>[
      ('server error 500', (req) async => fail(500, 'INTERNAL_ERROR')),
      ('slot refused 409', (req) async => fail(409, 'SLOT_UNAVAILABLE')),
      ('no network', (req) async => throw const SocketException('offline')),
    ]) {
      testWidgets(label, (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        // The price is answered so that the create is what fails
        await withHandler((req) async => req.url.path.endsWith('/bookings/quote')
            ? json(200, {'success': true, 'data': FakeBackend.quoteFor(29900)})
            : handler(req), () async {
          final address = BookingRepository.instance.getAddresses().first;
          await tester.pumpWidget(MaterialApp(
            home: BookingSummaryScreen(
              service: testServices.first,
              address: address,
              date: DateTime.now().add(const Duration(days: 2)),
              timeSlot: '09:00 AM - 11:00 AM',
            ),
          ));
          await tester.pumpAndSettle();
          final confirm = find.text('Confirm Booking');
          await tester.ensureVisible(confirm);
          await tester.tap(confirm);
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(find.text('Booking Confirmed!'), findsNothing);
          expect(find.byType(SnackBar), findsOneWidget, reason: 'the failure is said, not silent');
        });
      });
    }
  });

  group('TG-23: a failed reschedule or cancel is a failure', () {
    for (final (label, handler) in <(String, Future<http.Response> Function(http.Request))>[
      ('404', (req) async => fail(404, 'NOT_FOUND')),
      ('409', (req) async => fail(409, 'RESCHEDULE_NOT_ALLOWED')),
      ('offline', (req) async => throw const SocketException('offline')),
    ]) {
      test('reschedule $label: false, booking time unchanged', () => withHandler(handler, () async {
            final repo = BookingRepository.instance;
            final booking = repo.createBooking(
              service: testServices.first,
              address: repo.getAddresses().first,
              date: DateTime(2030, 1, 15),
              timeSlot: '09:00 AM - 11:00 AM',
            );
            final ok = await repo.rescheduleBooking(booking.id, newScheduledDate: '2030-01-20', newScheduledSlot: '01:00 PM - 03:00 PM');
            expect(ok, isFalse);
            final after = repo.bookingsNotifier.value.firstWhere((b) => b.id == booking.id);
            expect(after.date, DateTime(2030, 1, 15));
            expect(after.timeSlot, '09:00 AM - 11:00 AM');
          }));

      test('cancel $label: throws, never a made-up success', () => withHandler(handler, () async {
            await expectLater(BookingRepository.instance.cancelBookingOnBackend('bk-1', reason: 'test'), throwsA(anything));
          }));
    }
  });

  group('TG-24: a payment that did not happen is never shown as paid', () {
    tearDown(() => PaymentRepository.checkoutForTesting = null);

    test('create-order fails', () => withHandler((req) async => fail(500, 'INTERNAL_ERROR'), () async {
          final res = await PaymentRepository.instance.processPayment(bookingId: 'bk-pay-1', method: PaymentMethodType.upi, amount: 599);
          expect(res.isSuccess, isFalse);
          expect(res.transaction.status, isNot(PaymentStatus.successful));
        }));

    test('the customer closes the payment sheet', () => withHandler(
          (req) async => req.url.path.endsWith('/payments/create-order')
              ? json(200, {'success': true, 'data': {'gatewayOrderId': 'order_1', 'amountPaise': 59900, 'keyId': 'rzp_test_x'}})
              : fail(500, 'UNEXPECTED'),
          () async {
            PaymentRepository.checkoutForTesting = (_) async => null;
            final res = await PaymentRepository.instance.processPayment(bookingId: 'bk-pay-2', method: PaymentMethodType.upi, amount: 599);
            expect(res.isSuccess, isFalse);
          },
        ));

    test('the server does not confirm the capture', () => withHandler(
          (req) async => req.url.path.endsWith('/payments/create-order')
              ? json(200, {'success': true, 'data': {'gatewayOrderId': 'order_2', 'amountPaise': 59900, 'keyId': 'rzp_test_x'}})
              : json(200, {'success': true, 'data': {'status': 'FAILED'}}),
          () async {
            PaymentRepository.checkoutForTesting = (o) async => (paymentId: 'pay_x', orderId: '${o['order_id']}', signature: 'bad');
            final res = await PaymentRepository.instance.processPayment(bookingId: 'bk-pay-3', method: PaymentMethodType.upi, amount: 599);
            expect(res.isSuccess, isFalse);
          },
        ));

    test('only a server-confirmed capture is a success', () => withHandler(
          (req) async => req.url.path.endsWith('/payments/create-order')
              ? json(200, {'success': true, 'data': {'gatewayOrderId': 'order_3', 'amountPaise': 59900, 'keyId': 'rzp_test_x'}})
              : json(200, {'success': true, 'data': {'status': 'CAPTURED'}}),
          () async {
            PaymentRepository.checkoutForTesting = (o) async => (paymentId: 'pay_y', orderId: '${o['order_id']}', signature: 'good');
            final res = await PaymentRepository.instance.processPayment(bookingId: 'bk-pay-4', method: PaymentMethodType.upi, amount: 599);
            expect(res.isSuccess, isTrue);
          },
        ));
  });

  group('TG-25: a worker step the server refuses changes nothing', () {
    Future<WorkerRepository> repoAnswering(http.Response Function(http.Request) answer) async {
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
      final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((req) async => answer(req))));
      r.isLoggedInNotifier.value = true;
      return r;
    }

    WorkerTask job(String status) => WorkerTask.fromBackendJson({
          'id': 'job-1',
          'bookingReference': 'FK-1',
          'status': status,
          'scheduledStartTime': '2030-01-15T04:30:00Z',
          'estimatedEarningsPaise': 45000,
        });

    for (final code in [403, 409]) {
      test('on the way, start and complete refused with $code', () async {
        WorkerOfflineSyncService.instance.queueNotifier.value = [];
        final repo = await repoAnswering((_) => fail(code, code == 409 ? 'INVALID_STATUS_TRANSITION' : 'FORBIDDEN'));
        repo.profileNotifier.value = repo.profileNotifier.value.copyWith(todayEarnings: 100, weekEarnings: 200, totalJobsCompleted: 4);

        repo.tasksNotifier.value = [job('ASSIGNED')];
        expect(await repo.startTransit('job-1'), isFalse);
        expect(repo.getTaskById('job-1')!.status, WorkerTaskStatus.accepted);
        expect(repo.lastActionError, isNotNull);

        repo.tasksNotifier.value = [job('WORKER_EN_ROUTE')];
        expect(await repo.startTask('job-1', startJobOtp: '1234'), isFalse);
        expect(repo.getTaskById('job-1')!.status, WorkerTaskStatus.onTheWay);

        repo.tasksNotifier.value = [job('WORK_IN_PROGRESS')];
        expect(await repo.completeTask(taskId: 'job-1', notes: '', completionPin: '9999'), isFalse);
        expect(repo.getTaskById('job-1')!.status, WorkerTaskStatus.inProgress);

        expect(repo.profileNotifier.value.todayEarnings, 100, reason: 'no earnings for a refused complete');
        expect(repo.profileNotifier.value.totalJobsCompleted, 4);
        expect(WorkerOfflineSyncService.instance.queueNotifier.value, isEmpty, reason: 'a refusal is never queued to retry');
      });
    }

    test('offline is different: the step is queued and shown pending', () async {
      WorkerOfflineSyncService.instance.queueNotifier.value = [];
      final repo = await repoAnswering((_) => throw const SocketException('offline'));
      repo.tasksNotifier.value = [job('ASSIGNED')];
      expect(await repo.startTransit('job-1'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(WorkerOfflineSyncService.instance.queueNotifier.value.map((a) => a.payload['status']), contains('WORKER_EN_ROUTE'));
      WorkerOfflineSyncService.instance.queueNotifier.value = [];
    });
  });
}
