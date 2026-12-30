import 'package:flutter/foundation.dart';

import '../../../core/services/storage_service.dart';
import '../../booking/domain/pricing_engine.dart';
import '../../home/data/home_repository.dart';
import '../domain/cart_item.dart';

class CartRepository {
  CartRepository._internal() {
    _loadFromStorage();
  }

  static final CartRepository instance = CartRepository._internal();

  static const String _storageKey = 'fixkaro_customer_cart';

  final ValueNotifier<List<CartItem>> itemsNotifier =
      ValueNotifier<List<CartItem>>([]);

  final ValueNotifier<bool> isProcessingNotifier = ValueNotifier<bool>(false);

  DateTime? _lastAddTimestamp;
  String? _lastAddKey;

  List<CartItem> get items => List.unmodifiable(itemsNotifier.value);

  bool get isEmpty => itemsNotifier.value.isEmpty;

  int get totalItemCount {
    return itemsNotifier.value.fold(0, (sum, item) => sum + item.quantity);
  }

  double get subtotal {
    final rawSubtotal = itemsNotifier.value.fold(
      0.0,
      (sum, item) => sum + item.itemTotal,
    );
    return double.parse(rawSubtotal.toStringAsFixed(2));
  }

  /// Calculates full pricing breakdown for all active (non-saved) cart items.
  ///
  /// Delegates to [PricingEngine.calculateForItems] so both mobile and web
  /// checkout always produce identical platform-fee, GST and coupon results.
  PriceBreakdown calculatePricing({
    double discountAmount = 0.0,
    String? couponCode,
  }) {
    final activeItems = itemsNotifier.value.where((i) => !i.isSavedForLater);
    return PricingEngine.calculateForItems(
      activeItems.map((i) => (itemTotal: i.itemTotal)),
      discountAmount: discountAmount,
      couponCode: couponCode,
    );
  }

  bool containsService(String serviceId) {
    return itemsNotifier.value.any((item) => item.service.id == serviceId);
  }

  /// The server's limit per service in one booking.
  static const int maxQuantity = 10;

  int getServiceQuantity(String serviceId) {
    return itemsNotifier.value
        .where((item) => item.service.id == serviceId)
        .fold(0, (sum, item) => sum + item.quantity);
  }

  /// Adds a service to the cart. Includes accidental double-tap/duplicate addition protection.
  /// Returns `true` if item was added or updated, `false` if blocked by duplicate protection.
  bool addToCart(
    PopularService service, {
    String selectedOption = 'Standard Service',
    String? customNote,
    int quantity = 1,
    double? customUnitPrice,
  }) {
    if (isProcessingNotifier.value) {
      return false;
    }

    final key = '${service.id}_$selectedOption';
    final now = DateTime.now();

    // Prevent double taps within 500ms for exact same service & option
    if (_lastAddKey == key && _lastAddTimestamp != null) {
      final diff = now.difference(_lastAddTimestamp!);
      if (diff < const Duration(milliseconds: 500)) {
        return false;
      }
    }

    isProcessingNotifier.value = true;
    _lastAddKey = key;
    _lastAddTimestamp = now;

    try {
      final currentList = List<CartItem>.from(itemsNotifier.value);
      final index = currentList.indexWhere(
        (item) => item.service.id == service.id && item.selectedOption == selectedOption,
      );

      final unitPrice = customUnitPrice ?? PricingEngine.parsePriceString(service.price);

      if (index != -1) {
        // Item with same service and option exists -> update quantity and note
        final existing = currentList[index];
        final updatedQuantity = existing.quantity + quantity;
        currentList[index] = existing.copyWith(
          quantity: updatedQuantity > maxQuantity ? maxQuantity : updatedQuantity,
          customNote: customNote ?? existing.customNote,
          unitPrice: unitPrice,
        );
      } else {
        // Create new item
        final newItem = CartItem(
          id: 'cart_item_${service.id}_${DateTime.now().millisecondsSinceEpoch}',
          service: service,
          selectedOption: selectedOption,
          customNote: customNote,
          quantity: quantity < 1 ? 1 : quantity,
          unitPrice: unitPrice,
          addedAt: now,
        );
        currentList.add(newItem);
      }

      itemsNotifier.value = currentList;
      _saveToStorage();
      return true;
    } finally {
      isProcessingNotifier.value = false;
    }
  }

  void updateQuantity(String cartItemId, int newQuantity) {
    if (newQuantity <= 0) {
      removeItem(cartItemId);
      return;
    }

    final currentList = List<CartItem>.from(itemsNotifier.value);
    final index = currentList.indexWhere((item) => item.id == cartItemId);

    if (index != -1) {
      currentList[index] = currentList[index].copyWith(
        quantity: newQuantity > maxQuantity ? maxQuantity : newQuantity,
      );
      itemsNotifier.value = currentList;
      _saveToStorage();
    }
  }

  void updateCartItem(
    String cartItemId, {
    String? selectedOption,
    String? customNote,
    int? quantity,
    double? unitPrice,
  }) {
    final currentList = List<CartItem>.from(itemsNotifier.value);
    final index = currentList.indexWhere((item) => item.id == cartItemId);

    if (index != -1) {
      final existing = currentList[index];
      currentList[index] = existing.copyWith(
        selectedOption: selectedOption ?? existing.selectedOption,
        customNote: customNote ?? existing.customNote,
        quantity: quantity ?? existing.quantity,
        unitPrice: unitPrice ?? existing.unitPrice,
      );
      itemsNotifier.value = currentList;
      _saveToStorage();
    }
  }

  void removeItem(String cartItemId) {
    final currentList = List<CartItem>.from(itemsNotifier.value);
    currentList.removeWhere((item) => item.id == cartItemId);
    itemsNotifier.value = currentList;
    _saveToStorage();
  }

  static const String _ownerStorage = 'fixkaro_cart_owner';

  /// The cart and the checkout key outlive an ended session, so a booking whose answer was lost is
  /// retried with the same key. Someone else signing in starts empty.
  void claimFor(String userId) {
    try {
      final owner = FixKaroStorageService.instance.getString(_ownerStorage);
      if (owner != null && owner.isNotEmpty && owner != userId) {
        clearCart();
        unansweredBookingKey = null;
      }
      FixKaroStorageService.instance.setString(_ownerStorage, userId);
    } catch (_) {}
  }

  /// Logout: nothing is kept, and whoever comes next is not compared with this person.
  void forgetOwner() {
    clearCart();
    unansweredBookingKey = null;
    try {
      FixKaroStorageService.instance.setString(_ownerStorage, '');
    } catch (_) {}
  }

  static const String _unansweredStorage = 'fixkaro_unanswered_booking_key';

  /// The key of a booking that was sent and not answered: that booking may exist. Unlike the checkout
  /// key, emptying the cart or starting another checkout does not forget it.
  String? get unansweredBookingKey {
    try {
      final key = FixKaroStorageService.instance.getString(_unansweredStorage);
      return key == null || key.isEmpty ? null : key;
    } catch (_) {
      return null;
    }
  }

  set unansweredBookingKey(String? key) {
    try {
      FixKaroStorageService.instance.setString(_unansweredStorage, key ?? '');
    } catch (_) {}
  }

  static const String _checkoutKeyStorage = 'fixkaro_checkout_key';
  static int _checkoutKeySeq = 0;

  /// PJ-17: one booking key per checkout (same items, address and slot), kept on the phone until the
  /// booking succeeds. A retry after a 2G timeout, or after the app was killed mid-request, sends the
  /// same key, so the server returns the first booking instead of making a second one.
  String checkoutKeyFor(String fingerprint) {
    try {
      final saved = FixKaroStorageService.instance.getString(_checkoutKeyStorage);
      if (saved != null) {
        final i = saved.indexOf('|');
        if (i > 0 && saved.substring(i + 1) == fingerprint) return saved.substring(0, i);
      }
    } catch (_) {}
    // The counter keeps two keys made in the same clock tick apart (Windows and some phones tick coarsely)
    final key = 'idemp_cart_${DateTime.now().microsecondsSinceEpoch}_${++_checkoutKeySeq}_${fingerprint.hashCode.toUnsigned(32)}';
    try {
      FixKaroStorageService.instance.setString(_checkoutKeyStorage, '$key|$fingerprint');
    } catch (_) {}
    return key;
  }

  void clearCheckoutKey() {
    try {
      FixKaroStorageService.instance.setString(_checkoutKeyStorage, '');
    } catch (_) {}
  }

  void clearCart() {
    clearCheckoutKey();
    _lastAddKey = null;
    _lastAddTimestamp = null;
    itemsNotifier.value = [];
    _saveToStorage();
  }

  void _saveToStorage() {
    try {
      final listJson = itemsNotifier.value.map((e) => e.toJson()).toList();
      FixKaroStorageService.instance.setJsonList(_storageKey, listJson);
    } catch (e) {
      debugPrint('CartRepository: error saving cart to storage: $e');
    }
  }

  void _loadFromStorage() {
    try {
      final listJson = FixKaroStorageService.instance.getJsonList(_storageKey);
      if (listJson != null && listJson.isNotEmpty) {
        final items = listJson.map((json) => CartItem.fromJson(json)).toList();
        itemsNotifier.value = items;
      }
    } catch (e) {
      debugPrint('CartRepository: error loading cart from storage: $e');
    }
  }
}
