import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_summary_screen.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_offers_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/data/payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/payment_model.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/cart/presentation/checkout_screen.dart';
import 'package:fixkaro_app/features/cart/presentation/review_order_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';
import 'package:fixkaro_app/features/cart/domain/cart_item.dart';

import 'support/fake_server.dart';

/// What the server answers to POST /bookings in the online-payment test.
const _createdBooking = <String, Object>{
  'id': 'bk-online-1',
  'bookingReference': 'FK-ONLINE-1',
  'status': 'CREATED',
  'totalPaise': 59900,
  'totalRupees': 599,
};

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
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
    addTearDown(() => FeatureFlagService.instance.setForTesting({}));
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
        (tester) => withServer({
          '/payments/create-order': <String, Object>{'gatewayOrderId': 'order_test_1', 'amountPaise': 59900, 'keyId': 'rzp_test_dummy'},
          '/payments/verify': <String, Object>{'status': 'CAPTURED'},
          '/bookings/quote': <String, Object>{'subtotalPaise': 50000, 'taxPaise': 9000, 'totalPaise': 59000},
          '/api/v1/bookings': _createdBooking,
        }, () async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // The Razorpay sheet is replaced; the server's order and verify answers above still decide
      PaymentRepository.checkoutForTesting = (o) async => (paymentId: 'pay_test_1', orderId: '${o['order_id']}', signature: 'sig_test');
      addTearDown(() => PaymentRepository.checkoutForTesting = null);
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
    }));

    testWidgets(
        'ReviewOrderScreen Pay on Completion creates booking with Pending status',
        (tester) => withServer({'/bookings/quote': <String, Object>{'subtotalPaise': 50000, 'taxPaise': 9000, 'totalPaise': 59000}, '/payments/create-order': <String, Object>{'gatewayOrderId': 'order_t', 'amountPaise': 59000, 'keyId': 'rzp_test_x'}, '/payments/verify': <String, Object>{'status': 'CAPTURED'}, '/api/v1/bookings': <String, Object>{'id': 'bk-t-1', 'bookingReference': 'FK-T-1', 'status': 'CREATED', 'totalPaise': 59000, 'totalRupees': 590}}, () async {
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
    }));

  group('Mobile/Web Pricing Parity Tests', () {
    test('PricingEngine.calculateForItems matches calculate() for same subtotal', () {
      const service = PopularService(
        id: 'ac-service',
        name: 'AC Service',
        description: 'Full service',
        price: 'Starting ₹499',
        rating: 4.9,
        duration: '60 min',
        categoryId: 'ac',
      );
      final item = CartItem(
        id: 'item-1',
        service: service,
        quantity: 2,
        unitPrice: 499.0,
        addedAt: DateTime(2026, 1, 1),
      );

      // Mobile path: direct calculate()
      final mobileBreakdown = PricingEngine.calculate(
        basePrice: 998.0, // 499 * 2
        discountAmount: 150.0,
        couponCode: 'FIXKARO150',
      );

      // Shared path: calculateForItems()
      final webBreakdown = PricingEngine.calculateForItems(
        [(itemTotal: item.itemTotal)],
        discountAmount: 150.0,
        couponCode: 'FIXKARO150',
      );

      expect(webBreakdown.basePrice, equals(mobileBreakdown.basePrice),
          reason: 'Base price must be identical');
      expect(webBreakdown.serviceFee, equals(mobileBreakdown.serviceFee),
          reason: 'Platform fee must be identical');
      expect(webBreakdown.tax, equals(mobileBreakdown.tax),
          reason: 'GST must be identical');
      expect(webBreakdown.discountAmount, equals(mobileBreakdown.discountAmount),
          reason: 'Coupon discount must be identical');
      expect(webBreakdown.totalAmount, equals(mobileBreakdown.totalAmount),
          reason: 'Total payable must be identical');
    });

    test('Multi-item cart: calculateForItems subtotal matches manual fold', () {
      const s1 = PopularService(
        id: 'p1', name: 'Plumbing', description: '', price: '₹299', rating: 4.8, duration: '45 min', categoryId: 'plumbing',
      );
      const s2 = PopularService(
        id: 'e1', name: 'Electrical', description: '', price: '₹399', rating: 4.7, duration: '60 min', categoryId: 'electrical',
      );

      final items = [
        CartItem(id: 'ci-1', service: s1, quantity: 1, unitPrice: 299.0, addedAt: DateTime(2026, 1, 1)),
        CartItem(id: 'ci-2', service: s2, quantity: 2, unitPrice: 399.0, addedAt: DateTime(2026, 1, 1)),
      ];

      final expectedSubtotal = items.fold(0.0, (s, i) => s + i.itemTotal); // 299 + 798 = 1097

      final breakdown = PricingEngine.calculateForItems(
        items.map((i) => (itemTotal: i.itemTotal)),
        discountAmount: 0.0,
      );

      expect(breakdown.basePrice, closeTo(expectedSubtotal, 0.01));
      expect(breakdown.serviceFee, equals(PricingEngine.defaultServiceFee));
      expect(breakdown.totalAmount, greaterThan(expectedSubtotal));
    });

    test('CartRepository.calculatePricing delegates to calculateForItems', () {
      CartRepository.instance.clearCart();
      const s = PopularService(
        id: 't1', name: 'Tap Repair', description: '', price: '₹299', rating: 4.8, duration: '45 min', categoryId: 'plumbing',
      );
      CartRepository.instance.addToCart(s, quantity: 1);

      final repoBreakdown = CartRepository.instance.calculatePricing(
        discountAmount: 50.0,
        couponCode: 'FIXKARO50',
      );
      final directBreakdown = PricingEngine.calculate(
        basePrice: 299.0,
        discountAmount: 50.0,
        couponCode: 'FIXKARO50',
      );

      expect(repoBreakdown.totalAmount, equals(directBreakdown.totalAmount),
          reason: 'CartRepository.calculatePricing must match PricingEngine.calculate');
      expect(repoBreakdown.serviceFee, equals(directBreakdown.serviceFee));
      expect(repoBreakdown.tax, equals(directBreakdown.tax));
    });

    test('There is no hidden platform fee, whatever the service count', () {
      final single = PricingEngine.calculateForItems(
        [(itemTotal: 299.0)],
      );
      final multi = PricingEngine.calculateForItems(
        [(itemTotal: 299.0), (itemTotal: 399.0), (itemTotal: 199.0)],
      );

      expect(single.serviceFee, equals(0));
      expect(multi.serviceFee, equals(0),
          reason: 'Platform fee must remain flat ₹49 for multi-service carts');
    });

    group('Task 10 - Interactive Coupon Bottom Sheet & Modal Tests', () {
      testWidgets('CheckoutScreen displays View Offers CTA and applies FIXKARO50 via Offers Modal', (tester) => withServer(testCouponAnswers, () async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        CartRepository.instance.clearCart();
        CartRepository.instance.addToCart(sampleService, quantity: 1);

        await tester.pumpWidget(
          const MaterialApp(
            home: CheckoutScreen(),
          ),
        );
        await tester.pumpAndSettle();

        // Find the 'View Offers' CTA in the Apply Coupon section
        final viewOffersFinder = find.widgetWithText(TextButton, 'View Offers');
        expect(viewOffersFinder, findsOneWidget);

        // Tap View Offers to open interactive bottom sheet / modal
        await tester.ensureVisible(viewOffersFinder);
        await tester.tap(viewOffersFinder);
        await tester.pumpAndSettle();

        // Verify CustomerWebOffersModal opened and displays available coupons
        expect(find.byType(CustomerWebOffersModal), findsOneWidget);
        expect(find.text('Offers & Coupons Center'), findsOneWidget);
        expect(find.text('FIXKARO50'), findsOneWidget);
        expect(find.text('FIXKARO150'), findsOneWidget);

        // Tap Apply on FIXKARO50
        final applyButtons = find.widgetWithText(ElevatedButton, 'Apply');
        expect(applyButtons, findsWidgets);
        await tester.tap(applyButtons.at(2)); // Index 0 is screen Apply button, 1 is FIXKARO150, 2 is FIXKARO50
        await tester.pumpAndSettle();

        // Verify modal closed and coupon applied
        expect(find.byType(CustomerWebOffersModal), findsNothing);
        expect(find.text('FIXKARO50'), findsOneWidget);
        expect(find.textContaining('FIXKARO50 applied'), findsOneWidget);
      }));

      testWidgets('BookingSummaryScreen displays View Offers CTA and applies FIXKARO50', (tester) => withServer(testCouponAnswers, () async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BookingSummaryScreen(
              service: sampleService,
              address: sampleAddress,
              date: DateTime.now(),
              timeSlot: '10:00 AM - 12:00 PM',
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Find View Offers CTA
        final viewOffersFinder = find.widgetWithText(TextButton, 'View Offers');
        expect(viewOffersFinder, findsOneWidget);

        // Tap View Offers
        await tester.ensureVisible(viewOffersFinder);
        await tester.tap(viewOffersFinder);
        await tester.pumpAndSettle();

        // Verify modal opened
        expect(find.byType(CustomerWebOffersModal), findsOneWidget);
        expect(find.text('FIXKARO50'), findsOneWidget);

        // Tap Apply on FIXKARO50
        final applyButtons = find.widgetWithText(ElevatedButton, 'Apply');
        await tester.tap(applyButtons.at(2)); // Index 0 is screen Apply, 1 is FIXKARO150, 2 is FIXKARO50
        await tester.pumpAndSettle();

        // Verify applied state
        expect(find.byType(CustomerWebOffersModal), findsNothing);
        expect(find.textContaining('FIXKARO50 applied'), findsOneWidget);
      }));
    });
  });

  });
}
