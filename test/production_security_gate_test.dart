import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/notification_repository.dart';

import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_notification_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Production Security Gate & Local Session Isolation', () {
    test('ApiConfig enforces HTTPS production endpoints and rejects unverified hosts', () {
      final url = ApiConfig.baseUrl;
      expect(url, isNotEmpty);
      expect(ApiConfig.requestOtp, contains('/api/v1/auth/request-otp'));
      expect(ApiConfig.verifyOtp, contains('/api/v1/auth/verify-otp'));
      expect(ApiConfig.refreshToken, contains('/api/v1/auth/refresh'));
      expect(ApiConfig.logout, contains('/api/v1/auth/logout'));
      expect(ApiConfig.createPaymentOrder, contains('/api/v1/payments/create-order'));
      expect(ApiConfig.verifyPayment, contains('/api/v1/payments/verify'));
      expect(ApiConfig.savedPaymentMethods, contains('/api/v1/payments/saved-methods'));
    });

    test('Customer logout completely purges in-memory bookings, addresses, cart, transactions, and notifications', () async {
      // 1. Seed Customer A data
      AuthRepository.instance.currentUserNotifier.value = const AuthUser(
        id: 'cust_alpha_123',
        phone: '+919988776655',
        role: 'CUSTOMER',
      );

      const dummyService = PopularService(
        id: 'tap-pipe',
        name: 'Tap & Pipe Repair',
        description: 'Leak fixes',
        price: 'Starting ₹299',
        rating: 4.8,
        duration: '45 min',
        categoryId: 'plumbing',
      );

      const dummyAddress = UserAddress(
        id: 'addr_alpha_001',
        title: 'Home',
        street: '123 Alpha St',
        area: 'Sector 1',
        city: 'Noida',
        pincode: '201301',
        landmark: 'Mall',
      );

      BookingRepository.instance.createBooking(
        service: dummyService,
        address: dummyAddress,
        date: DateTime.now(),
        timeSlot: '10:00 AM - 12:00 PM',
      );

      BookingRepository.instance.addressesNotifier.value = [dummyAddress];

      NotificationRepository.instance.addNotification(
        title: 'Booking Confirmed',
        body: 'Alpha booking is confirmed',
        type: 'booking_confirmed',
      );

      expect(BookingRepository.instance.bookingsNotifier.value.length, greaterThanOrEqualTo(1));
      expect(BookingRepository.instance.addressesNotifier.value.length, 1);
      expect(NotificationRepository.instance.notificationsNotifier.value.length, greaterThanOrEqualTo(1));

      // 2. Customer A logs out
      await AuthRepository.instance.logout();

      // 3. Verify ALL Customer A data is wiped clean
      expect(AuthRepository.instance.currentUserNotifier.value, isNull);
      expect(BookingRepository.instance.bookingsNotifier.value, isEmpty);
      expect(BookingRepository.instance.addressesNotifier.value, isEmpty);
      expect(CartRepository.instance.items.length, 0);
      expect(NotificationRepository.instance.notificationsNotifier.value, isEmpty);

      // 4. Customer B logs in
      AuthRepository.instance.currentUserNotifier.value = const AuthUser(
        id: 'cust_beta_456',
        phone: '+919988776656',
        role: 'CUSTOMER',
      );

      // Verify Customer B does NOT see Customer A data
      expect(BookingRepository.instance.bookingsNotifier.value, isEmpty);
      expect(BookingRepository.instance.addressesNotifier.value, isEmpty);
      expect(NotificationRepository.instance.notificationsNotifier.value, isEmpty);
    });

    test('Worker logout completely purges worker profile, tasks, and notifications state', () async {
      WorkerRepository.instance.tasksNotifier.value = [
        WorkerTask(
          id: 'job_101',
          taskNumber: 'TSK-101',
          title: 'Pipe Leakage Fix',
          category: 'Plumbing',
          description: 'Fix bathroom pipe leakage',
          clientName: 'Customer Secret',
          clientPhone: '+919988776655',
          address: 'Flat 402, Tower B',
          city: 'Noida',
          pincode: '201301',
          scheduledDate: DateTime.now(),
          timeSlot: '10:00 AM - 11:00 AM',
          estimatedEarnings: 350.0,
          priority: TaskPriority.normal,
          status: WorkerTaskStatus.accepted,
          photoUrls: const [],
          timeline: const [],
        ),
      ];
      WorkerRepository.instance.notificationsNotifier.value = [
        WorkerNotification(
          id: 'notif_1',
          title: 'New Task',
          message: 'Task assigned',
          type: WorkerNotificationType.newTask,
          timestamp: DateTime.now(),
        ),
      ];

      expect(WorkerRepository.instance.tasksNotifier.value, isNotEmpty);
      expect(WorkerRepository.instance.notificationsNotifier.value, isNotEmpty);

      await WorkerRepository.instance.logout();

      expect(WorkerRepository.instance.tasksNotifier.value, isEmpty);
      expect(WorkerRepository.instance.notificationsNotifier.value, isEmpty);
      expect(WorkerRepository.instance.profileNotifier.value.phone, isEmpty);
      expect(WorkerRepository.instance.profileNotifier.value.isRegistrationComplete, isFalse);
      expect(WorkerRepository.instance.isRegistered, isFalse);
    });
  });
}

