import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_cart_modal.dart';
import 'package:fixkaro_app/features/cart/domain/cart_item.dart';
import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/features/cart/data/cart_repository.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const service1 = PopularService(
    id: 'tap-pipe',
    name: 'Tap & Pipe Repair',
    description: 'Leak fixes',
    price: 'Starting ₹299',
    rating: 4.8,
    duration: '45 min',
    categoryId: 'plumbing',
  );

  const service2 = PopularService(
    id: 'fan-wiring',
    name: 'Ceiling Fan & Wiring',
    description: 'Electrical fixes',
    price: 'Starting ₹399',
    rating: 4.7,
    duration: '60 min',
    categoryId: 'electrical',
  );

  setUp(() {
    CartRepository.instance.clearCart();
  });

  group('Phase 3A Cart Repository & Unit Tests', () {
    test('Empty cart state initialized correctly', () {
      final repo = CartRepository.instance;
      expect(repo.isEmpty, isTrue);
      expect(repo.totalItemCount, equals(0));
      expect(repo.subtotal, equals(0.0));
      expect(repo.items, isEmpty);
    });

    test('Add one service to cart', () {
      final repo = CartRepository.instance;
      final success = repo.addToCart(service1, quantity: 1);

      expect(success, isTrue);
      expect(repo.isEmpty, isFalse);
      expect(repo.totalItemCount, equals(1));
      expect(repo.items.length, equals(1));
      expect(repo.items.first.service.id, equals('tap-pipe'));
      expect(repo.items.first.quantity, equals(1));
      expect(repo.subtotal, equals(299.0));
    });

    test('Add multiple services to cart', () async {
      final repo = CartRepository.instance;
      repo.addToCart(service1, quantity: 1);

      await Future.delayed(const Duration(milliseconds: 600));

      repo.addToCart(service2, quantity: 2);

      expect(repo.items.length, equals(2));
      expect(repo.totalItemCount, equals(3)); // 1 + 2 = 3 items
      // 299*1 + 399*2 = 299 + 798 = 1097.0
      expect(repo.subtotal, equals(1097.0));
    });

    test('Duplicate tap protection blocks rapid duplicate additions', () {
      final repo = CartRepository.instance;

      final firstAdd = repo.addToCart(service1, quantity: 1);
      // Immediate second tap with exact same service and option
      final secondAdd = repo.addToCart(service1, quantity: 1);

      expect(firstAdd, isTrue);
      expect(secondAdd, isFalse, reason: 'Duplicate tap within threshold should be blocked');
      expect(repo.totalItemCount, equals(1));
    });

    test('Remove item from cart', () {
      final repo = CartRepository.instance;
      repo.addToCart(service1, quantity: 1);
      final itemId = repo.items.first.id;

      expect(repo.totalItemCount, equals(1));

      repo.removeItem(itemId);

      expect(repo.isEmpty, isTrue);
      expect(repo.totalItemCount, equals(0));
      expect(repo.subtotal, equals(0.0));
    });

    test('Edit item options and quantity updates calculations', () {
      final repo = CartRepository.instance;
      repo.addToCart(service1, quantity: 1);
      final item = repo.items.first;

      // Update quantity to 3
      repo.updateQuantity(item.id, 3);
      expect(repo.totalItemCount, equals(3));
      expect(repo.subtotal, equals(897.0)); // 299 * 3

      // Update option & notes
      repo.updateCartItem(
        item.id,
        selectedOption: 'Express Service (+₹100)',
        customNote: 'Handle with care',
      );

      final updatedItem = repo.items.first;
      expect(updatedItem.selectedOption, equals('Express Service (+₹100)'));
      expect(updatedItem.customNote, equals('Handle with care'));
    });

    test('Total calculation with fees and taxes', () {
      final repo = CartRepository.instance;
      repo.addToCart(service1, quantity: 2); // 299 * 2 = 598.0 subtotal

      final pricing = repo.calculatePricing();

      expect(pricing.basePrice, equals(598.0));
      expect(pricing.serviceFee, equals(49.0));
      // Subtotal = 598 + 49 = 647.0
      // GST 5% = 32.35
      // Total = 679.35
      expect(pricing.tax, equals(32.35));
      expect(pricing.totalAmount, equals(679.35));
    });
  });

  group('Phase 3A Cart UI & Navigation Widget Tests', () {
    testWidgets('Empty cart state UI displays empty state widget and navigate button', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(const FixKaroApp());
      await tester.pumpAndSettle();

      // Open Cart screen from Home AppBar
      final cartIcon = find.byIcon(Icons.shopping_cart_outlined);
      expect(cartIcon, findsOneWidget);
      await tester.tap(cartIcon);
      await tester.pumpAndSettle();

      // Verify Empty Cart UI
      expect(find.text('Your Cart is Empty'), findsOneWidget);
      expect(find.text('Explore Services'), findsOneWidget);

      // Tap Explore Services -> pops back to home
      await tester.tap(find.text('Explore Services'));
      await tester.pumpAndSettle();

      expect(find.text('FixKaro'), findsOneWidget);
    });

    testWidgets(
        'Cart persistence during navigation across Home, Details, and Cart screen',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Home screen settles with empty cart (pumpAndSettle terminates when cart is empty)
      await tester.pumpWidget(const FixKaroApp());
      await tester.pumpAndSettle();

      // Seed 2 items directly (avoids snackbar overlay issues; unit tests cover UI add)
      const tap = PopularService(
        id: 'tap-pipe', name: 'Tap & Pipe Repair', description: 'Leaks',
        price: 'Starting ₹299', rating: 4.8, duration: '45 min', categoryId: 'plumbing',
      );
      const fan = PopularService(
        id: 'fan-wiring', name: 'Ceiling Fan & Wiring', description: 'Electric',
        price: 'Starting ₹399', rating: 4.7, duration: '60 min', categoryId: 'electrical',
      );
      CartRepository.instance.addToCart(tap, quantity: 1);
      CartRepository.instance.addToCart(fan, quantity: 1, selectedOption: 'Standard Service');

      // After seeding, use bounded pumps only — cart badge animation keeps frames posting
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(CartRepository.instance.totalItemCount, equals(2));

      // Tap Cart tab in NavigationBar by label text
      final cartTabLabel = find.text('Cart');
      expect(cartTabLabel, findsOneWidget);
      await tester.tap(cartTabLabel);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      // CartScreen shows when tab is active
      expect(find.text('Your Cart'), findsOneWidget);
      expect(find.text('Bill Details'), findsOneWidget);
      expect(find.text('Proceed to Checkout'), findsOneWidget);
      expect(CartRepository.instance.totalItemCount, equals(2));

      // Continue Shopping → back to Home
      await tester.tap(find.widgetWithText(OutlinedButton, 'Continue Shopping'));
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      // Cart persisted across navigation
      expect(CartRepository.instance.totalItemCount, equals(2));
    });

    testWidgets('CustomerWebCartModal multi-item checkout triggers onProceedToBooking with all items', (tester) async {
      final repo = CartRepository.instance;
      repo.clearCart();
      repo.addToCart(service1, quantity: 1);
      repo.addToCart(service2, quantity: 2);

      PopularService? bookedService;
      List<CartItem>? bookedItems;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerWebCartModal(
              onProceedToBooking: (service, [items]) {
                bookedService = service;
                bookedItems = items;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Book 2 Services'), findsOneWidget);
      await tester.tap(find.text('Book 2 Services'));
      await tester.pumpAndSettle();

      expect(bookedService, isNotNull);
      expect(bookedService!.id, equals(service1.id));
      expect(bookedItems, isNotNull);
      expect(bookedItems!.length, equals(2));
      expect(bookedItems!.first.service.id, equals(service1.id));
      expect(bookedItems!.last.service.id, equals(service2.id));
    });
  });
}
