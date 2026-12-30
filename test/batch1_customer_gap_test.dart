import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/cart/domain/cart_item.dart';
import 'package:fixkaro_app/features/cart/presentation/review_order_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testService = PopularService(
    id: 'test-service-1',
    name: 'Ceiling Fan Repair',
    description: 'Expert repair',
    price: '₹199',
    rating: 4.8,
    duration: '45 min',
    categoryId: 'electrical',
  );

  final testAddress = UserAddress(
    id: 'addr-1',
    title: 'Home',
    street: 'Test Lane',
    area: 'Connaught Place',
    city: 'Delhi',
    pincode: '110001',
  );

  final unserviceableAddress = UserAddress(
    id: 'addr-2',
    title: 'Other',
    street: 'Remote Village',
    area: 'Outskirts',
    city: 'Nowhere',
    pincode: '999999',
  );

  final testRecipient = BookingRecipient(
    recipientName: 'Rishi Test',
    recipientPhone: '+919999999999',
    isForSelf: false,
  );

  final testInstructions = SpecialInstructions();

  group('Batch 1: Customer Gap Fill Flutter Tests', () {
    testWidgets('4.3 & 2.2: ReviewOrderScreen displays server quote breakdown and enables booking',
        (tester) async {
      final mockQuote = BookingQuote(
        subtotalPaise: 19900,
        subtotalRupees: 199.0,
        taxPaise: 3582,
        taxRupees: 35.82,
        discountPaise: 0,
        discountRupees: 0.0,
        expressFeePaise: 0,
        expressFeeRupees: 0.0,
        totalPaise: 23482,
        totalRupees: 234.82,
        items: [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ReviewOrderScreen(
            cartItems: [
              CartItem(
                id: 'ci-1',
                service: testService,
                quantity: 1,
                unitPrice: 199.0,
                addedAt: DateTime.now(),
              ),
            ],
            address: testAddress,
            date: DateTime.now().add(const Duration(days: 1)),
            timeSlot: '10:00 AM - 11:00 AM',
            recipient: testRecipient,
            instructions: testInstructions,
            initialQuote: mockQuote,
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Review Booking'), findsOneWidget);
      expect(find.text('Final Booking Review'), findsOneWidget);
      expect(find.text('Ceiling Fan Repair'), findsOneWidget);
      expect(find.text('Payment & Bill Details'), findsOneWidget);
      expect(find.text('Item Subtotal'), findsOneWidget);
      expect(find.text('₹199.00'), findsWidgets);
      expect(find.text('₹35.82'), findsOneWidget);
      expect(find.text('₹234.82'), findsWidgets);

      final button = find.widgetWithText(ElevatedButton, 'Confirm & Book (₹234.82)');
      expect(button, findsOneWidget);
    });

    testWidgets('2.2: ReviewOrderScreen displays unserviceable banner and disables checkout button',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewOrderScreen(
            cartItems: [
              CartItem(
                id: 'ci-2',
                service: testService,
                quantity: 1,
                unitPrice: 199.0,
                addedAt: DateTime.now(),
              ),
            ],
            address: unserviceableAddress,
            date: DateTime.now().add(const Duration(days: 1)),
            timeSlot: '10:00 AM - 11:00 AM',
            recipient: testRecipient,
            instructions: testInstructions,
            initialIsServiceable: false,
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.textContaining('999999 is currently not serviceable'), findsOneWidget);
      expect(find.text('Area Not Serviceable'), findsOneWidget);

      final elevatedBtn = tester.widget<ElevatedButton>(find.byType(ElevatedButton).last);
      expect(elevatedBtn.onPressed, isNull);
    });

    testWidgets('5.4: ActiveBookingTrackingScreen displays startJobOtp and completionPin when provided by server',
        (tester) async {
      final bookingId = 'book-test-123';
      final booking = BookingModel(
        id: bookingId,
        service: testService,
        date: DateTime.now(),
        timeSlot: '10:00 AM - 11:00 AM',
        address: testAddress,
        recipient: testRecipient,
        status: 'Professional Assigned',
        basePrice: 199.0,
        serviceFee: 49.0,
        tax: 9.95,
        totalPrice: 257.95,
        createdAt: DateTime.now(),
        paymentMethod: 'Pay on Completion',
      );

      BookingRepository.instance.bookingsNotifier.value = [booking];

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveBookingTrackingScreen(
            bookingId: bookingId,
            initialStartJobOtp: '4321',
            initialCompletionPin: '8765',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Security Verification Codes'), findsOneWidget);
      expect(find.text('Start Job OTP'), findsOneWidget);
      expect(find.text('4321'), findsOneWidget);
      expect(find.text('Completion PIN'), findsOneWidget);
      expect(find.text('8765'), findsOneWidget);
    });
  });
}
