import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/pdf_receipt_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/warranty_claim_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/bookings_list_view.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';

import 'support/fake_server.dart';

BookingModel _createTestBooking({
  required String id,
  required BookingStatus status,
  DateTime? date,
}) {
  return BookingModel(
    id: id,
    service: const PopularService(
      id: 'srv_tap_repair',
      name: 'Kitchen Tap Leakage Repair',
      description: 'Fixing kitchen sink tap and valve seals',
      price: '₹299',
      rating: 4.9,
      duration: '45 mins',
      categoryId: 'plumbing',
    ),
    address: const UserAddress(
      id: 'addr_1',
      title: 'Home',
      street: 'Flat 402, Sunshine Heights',
      area: 'Andheri West',
      city: 'Mumbai',
      pincode: '400053',
      isDefault: true,
    ),
    recipient: const BookingRecipient(
      recipientName: 'Rishi Agrawal',
      recipientPhone: '+91 98765 43210',
    ),
    date: date ?? DateTime.now().subtract(const Duration(days: 3)),
    timeSlot: '10:00 AM - 12:00 PM',
    status: status.displayName,
    basePrice: 299.0,
    serviceFee: 49.0,
    tax: 17.4,
    totalPrice: 365.4,
    createdAt: date ?? DateTime.now().subtract(const Duration(days: 3)),
    paymentMethod: 'UPI Online',
    paymentStatus: 'Paid Online',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Batch 3A — PDF Receipt Generator (5.9)', () {
    test('generateReceiptPdfBytes produces valid PDF-1.4 format binary', () {
      final booking = _createTestBooking(
        id: 'FK-20261028-001234',
        status: BookingStatus.serviceCompleted,
      );

      final Uint8List pdfBytes = PdfReceiptService.generateReceiptPdfBytes(booking);
      expect(pdfBytes, isNotEmpty);

      final pdfString = utf8.decode(pdfBytes, allowMalformed: true);
      expect(pdfString.startsWith('%PDF-1.4'), isTrue);
      expect(pdfString.contains('%%EOF'), isTrue);
      expect(pdfString.contains('FixKaro Home Services'), isTrue);
      expect(pdfString.contains('FK-20261028-001234'), isTrue);
      expect(pdfString.contains('Kitchen Tap Leakage Repair'), isTrue);
      expect(pdfString.contains('30-Day Service Guarantee'), isTrue);
    });
  });

  group('Batch 3A — Warranty Claim UI (6.2)', () {
    testWidgets('WarrantyClaimSheet renders warranty details and allows inputting defect description', (tester) => withServer({'/warranty-eligibility': {'isEligible': true, 'daysRemaining': 25}}, () async {
      final completedBooking = _createTestBooking(
        id: 'FK-20261028-COMPLETED',
        status: BookingStatus.serviceCompleted,
        date: DateTime.now().subtract(const Duration(days: 5)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WarrantyClaimSheet(booking: completedBooking),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('30-Day FixKaro Guarantee'), findsOneWidget);
      expect(find.text('Kitchen Tap Leakage Repair'), findsOneWidget);
      expect(find.text('Issue Category'), findsOneWidget);
      expect(find.text('Describe the Problem'), findsOneWidget);
      expect(find.text('Submit Warranty Claim'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, ''),
        'Water began dripping profusely from the replaced mixer tap valve.',
      );
      await tester.pumpAndSettle();

      expect(find.text('Water began dripping profusely from the replaced mixer tap valve.'), findsOneWidget);
    }));
  });

  group('Batch 3A — Bookings Pagination & Claim Warranty Button (5.1 & 6.2)', () {
    test('BookingRepository maintains pagination state', () {
      final repo = BookingRepository.instance;
      expect(repo.currentBookingsPage, isNotNull);
      expect(repo.hasMoreBookings, isNotNull);
      expect(repo.isLoadingMoreBookings, isFalse);
    });

    testWidgets('BookingsListView displays Claim Warranty button for completed bookings', (tester) async {
      final repo = BookingRepository.instance;
      final profileRepo = ProfileRepository.instance;

      profileRepo.setProfile(
        UserProfile(
          id: 'usr_claim_test',
          name: 'Warranty Test User',
          email: 'warranty@test.com',
          phone: '+91 99999 88888',
          memberSince: DateTime.now(),
        ),
      );

      final completedBooking = _createTestBooking(
        id: 'FK-COMPLETED-WARRANTY',
        status: BookingStatus.serviceCompleted,
      );
      repo.bookingsNotifier.value = [completedBooking];

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BookingsListView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Completed (1)'), findsOneWidget);
      await tester.tap(find.text('Completed (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Claim Warranty'), findsOneWidget);
      expect(find.text('Receipt'), findsOneWidget);
    });
  });
}
