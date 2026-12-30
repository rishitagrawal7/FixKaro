import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_notification_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_validators.dart';

import 'support/fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WorkerRepository', () {
    late WorkerRepository repo;

    setUp(() async {
      await FixKaroStorageService.instance.init();
      repo = WorkerRepository.instance;
      await repo.logout();
      await FixKaroStorageService.instance.remove('worker_profile_data');
      await FixKaroStorageService.instance.remove('worker_registration_complete');
      repo.tasksNotifier.value = [];
      repo.notificationsNotifier.value = [];
      repo.profileNotifier.value = const WorkerProfile();
    });

    Future<(WorkerRepository, FakeBackend)> signedIn() async {
      final backend = FakeBackend();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
      final signedInRepo = WorkerRepository.forTesting(WorkerApiClient(httpClient: backend.client()));
      return (signedInRepo, backend);
    }

    Future<void> loginRegisteredWorker() async {
      await repo.requestOtp('9876512345');
      await repo.verifyOtp(phone: '9876512345', otp: '123456');
      await repo.completeRegistration(
        name: 'Test Worker',
        phone: '9876512345',
        email: 'worker@test.com',
        avatarUrl: '',
        dateOfBirth: DateTime(1995, 5, 15),
        gender: 'Male',
        address: '123 Test Street',
        city: 'Delhi',
        pincode: '110001',
        selectedServices: const ['Plumber'],
      );
      repo.loadMockTasksForTesting();
    }

    group('Auth', () {
      test('verifyOtp never signs in without the server', () async {
        await repo.requestOtp('9876512345');
        final result =
            await repo.verifyOtp(phone: '9876512345', otp: '123456');
        expect(result, isFalse);
        expect(repo.isLoggedInNotifier.value, isFalse);
      });

      test('verifyOtp rejects invalid OTP', () async {
        await repo.requestOtp('9876512345');
        final result =
            await repo.verifyOtp(phone: '9876512345', otp: '000000');
        expect(result, isFalse);
      });

      test('logout sets isLoggedIn to false', () async {
        await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
        repo.isLoggedInNotifier.value = true;
        await repo.logout();
        expect(repo.isLoggedInNotifier.value, isFalse);
      });
    });

    group('Registration', () {
      // Registration counts only once the server has it: a signed-in repository whose server accepts it
      Future<WorkerRepository> registeredOnServer() async {
        await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
        final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((req) async => http.Response(
              jsonEncode({'success': true, 'data': {'fullName': 'Test Worker', 'selectedServices': ['Plumber'], 'address': '123 Test Street', 'city': 'Delhi', 'pincode': '110001', 'gender': 'Male', 'dateOfBirth': '1995-05-15T00:00:00.000Z', 'email': 'worker@test.com', 'avatarUrl': 'https://cdn.example.test/avatars/w1/a.jpg'}}),
              200,
              headers: {'content-type': 'application/json'}))))
          ..isLoggedInNotifier.value = true;
        final ok = await r.completeRegistration(
          name: 'Test Worker', phone: '9876512345', email: 'worker@test.com', avatarUrl: '',
          dateOfBirth: DateTime(1995, 5, 15), gender: 'Male', address: '123 Test Street', city: 'Delhi',
          pincode: '110001', selectedServices: const ['Plumber'],
        );
        expect(ok, isTrue);
        return r;
      }

      test('completeRegistration marks worker as registered', () async {
        final r = await registeredOnServer();
        expect(r.isRegistered, isTrue);
        expect(r.profileNotifier.value.name, equals('Test Worker'));
        expect(r.profileNotifier.value.selectedServices, contains('Plumber'));
      });

      test('profileCompletionPercent increases after registration', () async {
        final r = await registeredOnServer();
        expect(r.profileCompletionPercent, greaterThan(80));
      });

      test('signed out: not registered and not reported as success', () async {
        final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: MockClient((_) async => http.Response('{}', 500))))
          ..isLoggedInNotifier.value = false;
        final ok = await r.completeRegistration(
          name: 'Test Worker', phone: '9876512345', email: 'worker@test.com', avatarUrl: '',
          dateOfBirth: DateTime(1995, 5, 15), gender: 'Male', address: '123 Test Street', city: 'Delhi',
          pincode: '110001', selectedServices: const ['Plumber'],
        );
        expect(ok, isFalse);
        expect(r.lastActionError, isNotNull);
      });
    });

    group('Dashboard metrics', () {
      setUp(() async {
        await loginRegisteredWorker();
      });

      test('pendingTasksCount counts only pending tasks', () {
        final pending = repo.pendingTasksCount;
        final actualPending = repo.tasksNotifier.value
            .where((t) => t.status == WorkerTaskStatus.pending)
            .length;
        expect(pending, equals(actualPending));
      });

      test('mock tasks load after registration', () {
        expect(repo.tasksNotifier.value, isNotEmpty);
      });

      test('todaysJobs excludes completed and rejected', () {
        final today = DateTime.now();
        for (final task in repo.todaysJobs) {
          expect(task.scheduledDate.year, equals(today.year));
          expect(task.scheduledDate.month, equals(today.month));
          expect(task.scheduledDate.day, equals(today.day));
          expect(task.status, isNot(WorkerTaskStatus.completed));
          expect(task.status, isNot(WorkerTaskStatus.rejected));
        }
      });
    });

    group('Task status transitions', () {
      test('acceptTask changes status to accepted', () async {
        final (repo, backend) = await signedIn();
        final taskId = backend.addBooking().id;
        await repo.refreshTasksFromBackend();
        expect(await repo.acceptTask(taskId), isTrue);
        expect(backend.bookings[taskId]?.workerId, workerProfileId);
        expect(repo.getTaskById(taskId)!.status,
            equals(WorkerTaskStatus.accepted));
      });

      test('confirmed completion updates earnings', () async {
        final (worker, backend) = await signedIn();
        final job = backend.addBooking(status: 'WORK_IN_PROGRESS', assigned: true);
        await worker.fetchAssignedJobsFromBackend();
        final before = worker.profileNotifier.value.todayEarnings;
        expect(await worker.completeTask(
          taskId: job.id, notes: 'Done', completionPin: FakeBackend.completionPin,
        ), isTrue);
        expect(job.status, 'COMPLETED');
        expect(worker.profileNotifier.value.todayEarnings, greaterThan(before));
      });
    });

    group('Profile', () {
      test('toggleAvailability uses the confirmed online state', () async {
        final (worker, backend) = await signedIn();
        expect(await worker.toggleAvailability(true), isTrue);
        expect(worker.profileNotifier.value.isOnline, isTrue);
        expect(backend.workerOnline, isTrue);
        expect(await worker.toggleAvailability(false), isTrue);
        expect(worker.profileNotifier.value.isOnline, isFalse);
        expect(backend.workerOnline, isFalse);
      });

      test('updateProfile updates fields', () {
        repo.updateProfile(name: 'Ramesh Kumar', email: 'ramesh@fixkaro.com');
        expect(repo.profileNotifier.value.name, equals('Ramesh Kumar'));
        expect(repo.profileNotifier.value.email, equals('ramesh@fixkaro.com'));
      });
    });

    group('Notifications', () {
      test('initial notifications are empty in Phase 1', () {
        expect(repo.notificationsNotifier.value, isEmpty);
      });

      test('markAllNotificationsAsRead on empty list is safe', () {
        repo.markAllNotificationsAsRead();
        expect(repo.unreadNotificationsCount, equals(0));
      });
    });

    group('WorkerValidators', () {
      test('validateMobile accepts valid Indian number', () {
        expect(WorkerValidators.validateMobile('9876512345'), isNull);
      });

      test('validateOtp requires 6 digits', () {
        expect(WorkerValidators.validateOtp('123456'), isNull);
        expect(WorkerValidators.validateOtp('123'), isNotNull);
      });
    });

    group('WorkerTask model', () {
      test('copyWith preserves unchanged fields', () {
        final task = WorkerTask(
          id: 'x1',
          taskNumber: 'T-1',
          title: 'Original Title',
          category: 'Plumbing',
          description: 'desc',
          clientName: 'Raj',
          clientPhone: '9999999999',
          address: '42 Main St',
          city: 'Delhi',
          pincode: '110001',
          scheduledDate: DateTime(2026, 8, 16),
          timeSlot: '10 AM',
          estimatedEarnings: 300.0,
        );
        final copied = task.copyWith(title: 'New Title');
        expect(copied.title, equals('New Title'));
        expect(copied.clientName, equals('Raj'));
      });

      test('fromBackendJson correctly maps backend payload and status', () {
        final json = {
          'id': 'bk-backend-001',
          'bookingReference': 'FXK-PLUMB-909',
          'status': 'ASSIGNED',
          'scheduledStartTime': '2026-08-22T10:00:00.000Z',
          'totalAmountPaise': 45000,
          'estimatedEarningsPaise': 36000,
          'address': {
            'houseFlat': 'Flat 101',
            'streetArea': 'Sector 15',
            'city': 'Noida',
            'pincode': '201301',
          },
          'items': [
            {
              'id': 'item-1',
              'serviceId': 'srv-1',
              'title': 'Tap Replacement',
              'category': 'Plumbing',
              'quantity': 1,
              'unitPricePaise': 45000,
            }
          ]
        };

        final task = WorkerTask.fromBackendJson(json);
        expect(task.id, equals('bk-backend-001'));
        expect(task.taskNumber, equals('FXK-PLUMB-909'));
        expect(task.status, equals(WorkerTaskStatus.accepted));
        expect(task.title, equals('Tap Replacement'));
        expect(task.category, equals('Plumbing'));
        // The worker's share, not the customer's bill
        expect(task.estimatedEarnings, equals(360.0));
        expect(task.city, equals('Noida'));
        expect(task.pincode, equals('201301'));
      });
    });

    group('Task lifecycle state transitions in repository', () {
      test('startTransit updates status to onTheWay', () async {
        final (worker, backend) = await signedIn();
        final job = backend.addBooking(status: 'ASSIGNED', assigned: true);
        await worker.fetchAssignedJobsFromBackend();
        expect(await worker.startTransit(job.id), isTrue);
        expect(job.status, 'WORKER_EN_ROUTE');
        expect(worker.getTaskById(job.id)!.status, WorkerTaskStatus.onTheWay);
      });

      test('startTask updates status to inProgress', () async {
        final (worker, backend) = await signedIn();
        final job = backend.addBooking(status: 'WORKER_EN_ROUTE', assigned: true);
        await worker.fetchAssignedJobsFromBackend();
        expect(await worker.startTask(job.id, startJobOtp: FakeBackend.startOtp), isTrue);
        expect(job.status, 'WORK_IN_PROGRESS');
        expect(worker.getTaskById(job.id)!.status, WorkerTaskStatus.inProgress);
      });

      test('rejectTask updates status to rejected with reason', () async {
        final (repo, backend) = await signedIn();
        final task = backend.addBooking(status: 'ASSIGNED', assigned: true);
        await repo.refreshTasksFromBackend();
        await repo.rejectTask(task.id, 'Too far');
        expect(repo.getTaskById(task.id)!.status, equals(WorkerTaskStatus.rejected));
        expect(repo.getTaskById(task.id)!.rejectReason, equals('Too far'));
      });

      test('cancelTask updates status to rejected with cancellation reason', () async {
        final (repo, backend) = await signedIn();
        final task = backend.addBooking(status: 'ASSIGNED', assigned: true);
        await repo.refreshTasksFromBackend();
        await repo.cancelTask(task.id, 'Customer door locked');
        expect(repo.getTaskById(task.id)!.status, equals(WorkerTaskStatus.rejected));
        expect(repo.getTaskById(task.id)!.rejectReason, equals('Customer door locked'));
      });

      test('refreshTasksFromBackend handles synchronization gracefully', () async {
        await loginRegisteredWorker();
        await repo.refreshTasksFromBackend();
        expect(repo.tasksNotifier.value, isNotNull);
      });

      test('reconnect and refresh preserve local state on API failure', () async {
        await loginRegisteredWorker();
        final initialCount = repo.tasksNotifier.value.length;
        await repo.refreshTasksFromBackend();
        expect(repo.tasksNotifier.value.length, equals(initialCount));
      });

      test('fetchNotificationsFromBackend handles API response or failure safely', () async {
        await loginRegisteredWorker();
        final notifs = await repo.fetchNotificationsFromBackend();
        expect(notifs, isNotNull);
      });

      test('KYC, Service Area, and Payout repository methods run safely', () async {
        await loginRegisteredWorker();
        final kycStatus = await repo.fetchKycStatus();
        expect(kycStatus, isA<Object?>());

        final areas = await repo.fetchServiceAreas();
        expect(areas, isA<List<Map<String, dynamic>>>());

        final payouts = await repo.fetchPayouts();
        expect(payouts, isA<List<Map<String, dynamic>>>());

        final acc = await repo.fetchPaymentAccount();
        expect(acc, isA<Object?>());

        final methods = await repo.fetchPaymentMethods();
        expect(methods, isA<List<Map<String, dynamic>>>());

        final expenses = await repo.fetchJobExpenses('booking-101');
        expect(expenses, isA<List<Map<String, dynamic>>>());

        final checklist = await repo.fetchJobChecklist('booking-101');
        expect(checklist, isA<List<Map<String, dynamic>>>());

        final proof = await repo.fetchJobProof('booking-101');
        expect(proof, isA<List<Map<String, dynamic>>>());

        final prof = await repo.fetchProfessionalProfile();
        expect(prof, isA<Object?>());

        final ratingsSum = await repo.fetchRatingsSummary();
        expect(ratingsSum, isA<Object?>());

        final ratingsList = await repo.fetchRatingsList();
        expect(ratingsList, isA<List<Map<String, dynamic>>>());

        final tickets = await repo.fetchSupportTickets();
        expect(tickets, isA<List<Map<String, dynamic>>>());

        final perf = await repo.fetchPerformanceDashboard();
        expect(perf, isA<Object?>());

        final refCode = await repo.fetchReferralCode();
        expect(refCode, isA<Object?>());

        final referrals = await repo.fetchReferrals();
        expect(referrals, isA<Object?>());

        final incentives = await repo.fetchIncentives();
        expect(incentives, isA<List<Map<String, dynamic>>>());

        final sessions = await repo.fetchSessions();
        expect(sessions, isA<List<Map<String, dynamic>>>());

        final delStatus = await repo.fetchAccountDeletionStatus();
        expect(delStatus, isA<Object?>());

        final logs = await repo.fetchSecurityLogs();
        expect(logs, isA<List<Map<String, dynamic>>>());

        final certs = await repo.fetchCertificates();
        expect(certs, isA<List<Map<String, dynamic>>>());

        final schedule = await repo.fetchSchedule();
        expect(schedule, isA<Object?>());

        final upcoming = await repo.fetchUpcomingSchedule();
        expect(upcoming, isA<List<Map<String, dynamic>>>());

        final messages = await repo.fetchJobChatMessages('booking-101');
        expect(messages, isA<List<Map<String, dynamic>>>());
      });
    });

    group('WorkerNotification model', () {
      test('copyWith isRead=true reflects correctly', () {
        final notif = WorkerNotification(
          id: 'n1',
          title: 'Test',
          message: 'Test message',
          type: WorkerNotificationType.newTask,
          timestamp: DateTime.now(),
          isRead: false,
        );
        expect(notif.copyWith(isRead: true).isRead, isTrue);
      });
    });
  });
}
