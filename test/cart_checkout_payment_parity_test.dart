import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/payment_model.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/cart/presentation/checkout_screen.dart';
import 'package:fixkaro_app/features/cart/presentation/review_order_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleService = PopularService(
    id: 'tap-pipe',
    name: 'Tap & Pipe Repair',
    description: 'Leak fixes',
    price: 'Starting ₹299',
    rating: 4.8,
    duration: '45 min',
    categoryId: 'plumbing',
  );

  const sampleAddress = UserAddress(
    id: 'addr-1',
    title: 'Home',
    street: 'Flat 402, Green Glen Layout',
    area: 'Bellandur',
    landmark: 'Near Central Mall',
    city: 'Bengaluru',
    pincode: '560103',
    isDefault: true,
  );

  setUp(() {
    AuthRepository.instance.currentUserNotifier.value = const AuthUser(
      id: 'usr-101',
      phone: '+91 98765 43210',
      role: 'CUSTOMER',
    );
    ProfileRepository.instance.login(
      profile: UserProfile(
        id: 'usr-101',
        name: 'Test Customer',
        email: 'customer@fixkaro.com',
        phone: '+91 98765 43210',
        memberSince: DateTime(2025, 1, 15),
      ),
    );
    CartRepository.instance.clearCart();
    BookingRepository.instance.addressesNotifier.value = [sampleAddress];
    BookingRepository.instance.bookingsNotifier.value = [];
  });

  group('Cart Checkout Payment Method Parity Tests', () {
    testWidgets(
        'CheckoutScreen has Select Payment Method section with all PaymentMethodType options',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      CartRepository.instance.addToCart(sampleService, quantity: 1);

      await tester.pumpWidget(
        const MaterialApp(
          home: CheckoutScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll far down to reach the payment section
      await tester.drag(
          find.byType(SingleChildScrollView).first, const Offset(0, -3000));
      await tester.pumpAndSettle();

      // Verify 'Select Payment Method' heading exists
      expect(find.text('Select Payment Method'), findsOneWidget);

      // Verify all authoritative payment methods exist at least once
      for (final method in PaymentMethodType.values) {
        expect(find.text(method.displayName), findsAtLeastNWidgets(1),
            reason: '${method.displayName} not found in CheckoutScreen');
      }
    });

    testWidgets(
        'ReviewOrderScreen payment methods visible and online booking confirms with Paid Online status',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      CartRepository.instance.addToCart(sampleService, quantity: 1);
      final cartItems = CartRepository.instance.items;
      final sampleAddress = BookingRepository.instance.getAddresses().first;

      await tester.pumpWidget(
        MaterialApp(
          home: ReviewOrderScreen(
            cartItems: cartItems,
            address: sampleAddress,
            date: DateTime.now(),
            timeSlot: '09:00 AM - 11:00 AM',
            recipient: const BookingRecipient(isForSelf: true),
            instructions: const SpecialInstructions(),
            paymentMethod: PaymentMethodType.upi,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify selected payment method is displayed as summary
      expect(find.text(PaymentMethodType.upi.displayName),
          findsAtLeastNWidgets(1));

      // Tap Confirm & Book
      final confirmButton = find.byType(ElevatedButton);
      await tester.tap(confirmButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      // Verify booking was created with Paid Online
      final bookings = BookingRepository.instance.bookingsNotifier.value;
      expect(bookings.isNotEmpty, isTrue);
      expect(bookings.first.paymentMethod,
          equals(PaymentMethodType.upi.displayName));
      expect(bookings.first.paymentStatus, equals('Paid Online'));
    });

    testWidgets(
        'ReviewOrderScreen Pay on Completion creates booking with Pending status',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      CartRepository.instance.addToCart(sampleService, quantity: 1);
      final cartItems = CartRepository.instance.items;
      final sampleAddress = BookingRepository.instance.getAddresses().first;

      await tester.pumpWidget(
        MaterialApp(
          home: ReviewOrderScreen(
            cartItems: cartItems,
            address: sampleAddress,
            date: DateTime.now(),
            timeSlot: '09:00 AM - 11:00 AM',
            recipient: const BookingRecipient(isForSelf: true),
            instructions: const SpecialInstructions(),
            paymentMethod: PaymentMethodType.payOnCompletion,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final confirmButton = find.byType(ElevatedButton);
      await tester.tap(confirmButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      final bookings = BookingRepository.instance.bookingsNotifier.value;
      expect(bookings.isNotEmpty, isTrue);
      expect(bookings.first.paymentMethod,
          equals(PaymentMethodType.payOnCompletion.displayName));
      expect(bookings.first.paymentStatus, equals('Pending'));
    });
  });
}
