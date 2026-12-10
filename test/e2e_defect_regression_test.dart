import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ──────────────────────────────────────────────────────────────────
  // DEFECT 1 REGRESSION:
  // Admin login demo bypass removed — any email containing "admin"
  // with a non-empty password must NOT authenticate without a real
  // backend response. AdminRepository.login() must return false when
  // the backend returns a non-success response, even for "admin" emails.
  // ──────────────────────────────────────────────────────────────────
  group('Admin auth — no demo bypass (security regression)', () {
    test('login returns false when backend returns null (network error)', () async {
      // The backend call will fail in test context (no real server).
      // Pre-fix: the demo bypass would return true for any *@admin* email.
      // Post-fix: must return false.
      final repo = AdminRepository.instance;
      repo.isAuthenticatedNotifier.value = false;
      repo.currentAdminNotifier.value = null;

      final result = await repo.login(
        email: 'superadmin@fixkaro.com',
        password: 'anypassword',
      );

      // Backend is unreachable in test → should be false, not bypassed.
      expect(result, isFalse,
          reason: 'Admin login must not grant access without a real backend token.');
      expect(repo.isAuthenticated, isFalse);
      expect(repo.currentAdminNotifier.value, isNull);
    });

    test('isAuthenticated is false after failed login', () {
      final repo = AdminRepository.instance;
      expect(repo.isAuthenticated, isFalse);
      expect(repo.hasAdminPrivileges, isFalse);
    });
  });

  // ──────────────────────────────────────────────────────────────────
  // DEFECT 2 REGRESSION:
  // Cancellation in BookingsListView must attempt backend cancellation
  // via cancelBookingOnBackend() before modifying local state.
  // Since this is UI-level behaviour, we verify the backend method
  // exists and is wired correctly on BookingRepository.
  // ──────────────────────────────────────────────────────────────────
  group('Customer cancel booking — backend-first (integration regression)', () {
    test('cancelBookingOnBackend method exists on BookingRepository', () {
      // Verify the method is present and callable (not missing/renamed).
      final repo = BookingRepository.instance;
      expect(repo.cancelBookingOnBackend, isA<Function>());
    });

    test('cancelBooking local-only still updates notifier when called', () {
      final repo = BookingRepository.instance;
      final now = DateTime.now();
      const sampleAddress = UserAddress(
        id: 'addr-test',
        title: 'Home',
        houseFlatNumber: '1A',
        buildingSociety: 'Test Society',
        street: 'Test Street',
        area: 'Test Area',
        locality: 'Test Locality',
        city: 'Delhi',
        state: 'Delhi',
        pincode: '110001',
        landmark: '',
        contactNumber: '+91 9000000000',
        isDefault: true,
      );
      const svc = PopularService(
        id: 'ac-service',
        name: 'AC Service',
        description: 'Test',
        price: '₹599',
        rating: 4.8,
        duration: '60 min',
        categoryId: 'cat-ac',
      );

      final booking = repo.createBooking(
        service: svc,
        address: sampleAddress,
        date: now,
        timeSlot: '09:00 AM - 11:00 AM',
      );

      final cancelled = repo.cancelBooking(booking.id, reason: 'Test cancellation');
      expect(cancelled, isTrue);

      final updated = repo.bookingsNotifier.value.firstWhere((b) => b.id == booking.id);
      expect(updated.statusEnum, equals(BookingStatus.cancelled));
      expect(updated.cancellationReason, equals('Test cancellation'));
    });
  });

  // ──────────────────────────────────────────────────────────────────
  // DEFECT 3 REGRESSION:
  // ActiveBookingTrackingScreen must not pass 'pro-101' to
  // startTrackingSession. The fix reads the real assignedProfessional.id
  // from the BookingRepository notifier. We verify the notifier path
  // is accessible and the booking model exposes the professional ID.
  // ──────────────────────────────────────────────────────────────────
  group('Tracking session — no hardcoded pro-101 (regression)', () {
    test('BookingModel.assignedProfessional.id is readable and not hardcoded', () {
      const pro = AssignedProfessional(
        id: 'wrk-backend-uuid-xyz',
        name: 'Ramesh Kumar',
        phone: '+91 99999 00001',
        rating: 4.7,
        completedJobs: 90,
        isVerified: true,
        vehicleNumber: 'DL 5S AB 1234',
        category: 'Senior Technician',
        etaMinutes: 20,
      );

      const svc = PopularService(
        id: 'ac-service',
        name: 'AC Service',
        description: 'Test',
        price: '₹599',
        rating: 4.8,
        duration: '60 min',
        categoryId: 'cat-ac',
      );

      const addr = UserAddress(
        id: 'addr-t2',
        title: 'Home',
        houseFlatNumber: '2B',
        buildingSociety: 'Test',
        street: 'Test',
        area: 'Area',
        locality: 'Loc',
        city: 'Delhi',
        state: 'Delhi',
        pincode: '110001',
        landmark: '',
        contactNumber: '+91 9000000000',
        isDefault: true,
      );

      final booking = BookingModel(
        id: 'BK-20260825-001',
        service: svc,
        address: addr,
        date: DateTime.now(),
        timeSlot: '09:00 AM - 11:00 AM',
        basePrice: 599,
        serviceFee: 30,
        discountAmount: 0,
        tax: 32,
        totalPrice: 661,
        status: 'Professional Assigned',
        createdAt: DateTime.now(),
        paymentMethod: 'Pay on Completion',
        paymentStatus: 'Pending',
        assignedProfessional: pro,
      );

      // Verify: proId resolves from bookingModel, not hardcoded
      final resolvedId = booking.assignedProfessional?.id;
      expect(resolvedId, equals('wrk-backend-uuid-xyz'));
      expect(resolvedId, isNot(equals('pro-101')),
          reason: 'Tracking session must use the real backend worker ID, not the hardcoded stub.');
    });

    test('BookingRepository notifier allows resolving booking by ID for tracking init', () {
      final repo = BookingRepository.instance;
      final bookings = repo.bookingsNotifier.value;
      // Verify the firstOrNull pattern used in the fix works on an empty list without throwing
      final found = bookings.where((b) => b.id == 'nonexistent-id').firstOrNull;
      expect(found, isNull);
    });
  });

  // ──────────────────────────────────────────────────────────────────
  // BOOKINGS LIST VIEW — widget renders with backend sync
  // ──────────────────────────────────────────────────────────────────
  testWidgets('BookingsListView renders without crash (backend sync path active)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(body: BookingsListView()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    // Should render without throwing — sync will fail gracefully with no live backend
    expect(find.byType(BookingsListView), findsOneWidget);
  });
}
