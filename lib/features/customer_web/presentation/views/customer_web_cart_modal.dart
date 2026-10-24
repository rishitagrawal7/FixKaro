import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/booking/domain/pricing_engine.dart';
import '../../../cart/data/cart_repository.dart';
import '../../../cart/domain/cart_item.dart';
import '../../../home/data/home_repository.dart';
import 'customer_web_offers_modal.dart';

/// Service tier option definition.
class _TierOption {
  const _TierOption(this.label, this.extraCost);
  final String label;
  final double extraCost;
}

const List<_TierOption> _kTiers = [
  _TierOption('Standard Service', 0),
  _TierOption('Express Service (+₹100)', 100),
  _TierOption('Premium Service (+₹149)', 149),
];

class CustomerWebCartModal extends StatefulWidget {
  final ValueChanged<PopularService>? onProceedToBooking;

  const CustomerWebCartModal({
    super.key,
    this.onProceedToBooking,
  });

  static Future<void> show(
    BuildContext context, {
    ValueChanged<PopularService>? onProceedToBooking,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 760),
          child: CustomerWebCartModal(onProceedToBooking: onProceedToBooking),
        ),
      ),
    );
  }

  @override
  State<CustomerWebCartModal> createState() => _CustomerWebCartModalState();
}

class _CustomerWebCartModalState extends State<CustomerWebCartModal> {
  final CartRepository _cartRepo = CartRepository.instance;
  final TextEditingController _couponController = TextEditingController();
  String? _appliedCoupon;
  double _discountAmount = 0.0;
  String? _couponError;

  // Track which item has expanded notes editor
  String? _expandedNoteItemId;
  final Map<String, TextEditingController> _noteControllers = {};

  @override
  void dispose() {
    _couponController.dispose();
    for (final c in _noteControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _noteController(CartItem item) {
    return _noteControllers.putIfAbsent(
      item.id,
      () => TextEditingController(text: item.customNote ?? ''),
    );
  }

  void _applyCoupon() {
    final code = _couponController.text.trim().toUpperCase();
    if (code.isEmpty) return;

    final subtotal = _cartRepo.subtotal;
    if (code == 'FIXKARO150') {
      if (subtotal < 500) {
        setState(() {
          _couponError = 'FIXKARO150 requires a minimum order of ₹500';
          _appliedCoupon = null;
          _discountAmount = 0.0;
        });
        return;
      }
      setState(() {
        _appliedCoupon = code;
        _discountAmount = 150.0;
        _couponError = null;
      });
    } else if (code == 'FIXKARO50') {
      setState(() {
        _appliedCoupon = code;
        _discountAmount = 50.0;
        _couponError = null;
      });
    } else if (code == 'WELCOME10') {
      final discount = (subtotal * 0.10).clamp(0.0, 200.0);
      setState(() {
        _appliedCoupon = code;
        _discountAmount = double.parse(discount.toStringAsFixed(2));
        _couponError = null;
      });
    } else {
      setState(() {
        _couponError = 'Invalid coupon code. Try FIXKARO150 or FIXKARO50';
        _appliedCoupon = null;
        _discountAmount = 0.0;
      });
    }
  }

  void _removeCoupon() {
    setState(() {
      _appliedCoupon = null;
      _discountAmount = 0.0;
      _couponError = null;
      _couponController.clear();
    });
  }

  void _changeOption(CartItem item, _TierOption tier) {
    final basePrice = PricingEngine.parsePriceString(item.service.price);
    _cartRepo.updateCartItem(
      item.id,
      selectedOption: tier.label.split(' (')[0], // strip pricing suffix
      unitPrice: basePrice + tier.extraCost,
    );
    setState(() {});
  }

  void _toggleSaveForLater(CartItem item) {
    final currentList = List<CartItem>.from(_cartRepo.itemsNotifier.value);
    final idx = currentList.indexWhere((i) => i.id == item.id);
    if (idx != -1) {
      currentList[idx] =
          currentList[idx].copyWith(isSavedForLater: !item.isSavedForLater);
      _cartRepo.itemsNotifier.value = currentList;
    }
    setState(() {});
  }

  void _commitNote(CartItem item) {
    final note = _noteControllers[item.id]?.text.trim();
    _cartRepo.updateCartItem(item.id, customNote: note?.isEmpty == true ? null : note);
    setState(() => _expandedNoteItemId = null);
  }

  Future<void> _handleCheckout(List<CartItem> items) async {
    if (items.length == 1) {
      Navigator.of(context).pop();
      widget.onProceedToBooking?.call(items.first.service);
      return;
    }

    // Multi-item: show combined booking confirmation
    await showDialog<void>(
      context: context,
      builder: (ctx) => _MultiServiceSummaryDialog(
        items: items,
        appliedCoupon: _appliedCoupon,
        discountAmount: _discountAmount,
        onConfirm: () async {
          Navigator.of(ctx).pop();
          Navigator.of(context).pop();
          try {
            final address = BookingRepository.instance.getAddresses().firstOrNull ??
                const UserAddress(
                  id: 'addr-cart-default',
                  title: 'Home',
                  street: 'Flat 402, Lotus Heights',
                  area: 'Indiranagar',
                  city: 'Delhi',
                  pincode: '110070',
                );

            final newBooking = BookingRepository.instance.createCartBooking(
              cartItems: items,
              address: address,
              date: DateTime.now().add(const Duration(days: 1)),
              timeSlot: '10:00 AM - 12:00 PM',
              couponCode: _appliedCoupon,
            );
            CartRepository.instance.clearCart();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Combined order #${newBooking.id} confirmed for ${items.length} services! Check My Bookings.'),
                ),
              );
            }
          } catch (_) {
            widget.onProceedToBooking?.call(items.first.service);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<CartItem>>(
      valueListenable: _cartRepo.itemsNotifier,
      builder: (context, items, _) {
        final breakdown = _cartRepo.calculatePricing(
          discountAmount: _discountAmount,
          couponCode: _appliedCoupon,
        );

        final activeItems = items.where((i) => !i.isSavedForLater).toList();
        final savedItems = items.where((i) => i.isSavedForLater).toList();

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.shopping_bag_outlined,
                          color: FixKaroDesignSystem.brandNavy,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your Service Cart',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                          Text(
                            items.isEmpty
                                ? 'No services added'
                                : '${_cartRepo.totalItemCount} item${_cartRepo.totalItemCount == 1 ? '' : 's'} selected',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (items.isNotEmpty)
                        TextButton(
                          onPressed: () => _cartRepo.clearCart(),
                          style: TextButton.styleFrom(
                            foregroundColor: FixKaroDesignSystem.errorRose,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: const Text('Clear All', style: TextStyle(fontSize: 12)),
                        ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(color: FixKaroDesignSystem.cardBorder, height: 28),

              // Content Area
              if (items.isEmpty)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.remove_shopping_cart_outlined,
                          size: 64,
                          color: const Color(0xFF64748B).withValues(alpha: 0.35),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Your cart is empty',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Explore our catalog and add repairs or maintenance services to your cart.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.search, size: 16),
                          label: const Text('Browse Services'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroDesignSystem.brandNavy,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                // Active Item List
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      ...activeItems.map((item) => _buildCartItemRow(item)),
                      if (savedItems.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Saved for Later',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 6),
                        ...savedItems.map((item) => _buildCartItemRow(item)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Promo Code Section
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.local_offer_outlined, size: 16, color: FixKaroDesignSystem.brandNavy),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _couponController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            hintText: _appliedCoupon != null
                                ? 'Coupon applied: $_appliedCoupon'
                                : 'Enter coupon (e.g. FIXKARO150)',
                            hintStyle: TextStyle(
                              color: _appliedCoupon != null
                                  ? FixKaroDesignSystem.successGreen
                                  : const Color(0xFF64748B),
                              fontSize: 12,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_appliedCoupon != null)
                        IconButton(
                          icon: const Icon(Icons.close, size: 16, color: FixKaroDesignSystem.errorRose),
                          onPressed: _removeCoupon,
                          tooltip: 'Remove Coupon',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                        )
                      else
                        TextButton(
                          onPressed: _applyCoupon,
                          style: TextButton.styleFrom(
                            foregroundColor: FixKaroDesignSystem.brandOrange,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('Apply', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                    ],
                  ),
                ),
                if (_couponError != null) ...[
                  const SizedBox(height: 4),
                  Text(_couponError!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 11)),
                ],
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: InkWell(
                    onTap: () {
                      CustomerWebOffersModal.show(
                        context,
                        onApplyCoupon: (code) {
                          _couponController.text = code;
                          _applyCoupon();
                        },
                      );
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.percent_rounded, size: 12, color: FixKaroDesignSystem.brandOrange),
                        const SizedBox(width: 4),
                        Text(
                          'View Available Offers',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Bill Details
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Column(
                    children: [
                      _billRow('Items Subtotal', '₹${breakdown.basePrice.toStringAsFixed(0)}'),
                      _billRow('Platform Convenience Fee', '₹${breakdown.serviceFee.toStringAsFixed(0)}'),
                      if (breakdown.discountAmount > 0)
                        _billRow(
                          'Promo Discount (${breakdown.appliedCouponCode ?? "Coupon"})',
                          '-₹${breakdown.discountAmount.toStringAsFixed(0)}',
                          isDiscount: true,
                        ),
                      _billRow('Taxes & GST (5%)', '₹${breakdown.tax.toStringAsFixed(0)}'),
                      const Divider(color: FixKaroDesignSystem.cardBorder, height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Estimated Total',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroDesignSystem.brandNavy),
                          ),
                          Text(
                            '₹${breakdown.totalAmount.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Checkout Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: activeItems.isEmpty
                        ? null
                        : () => _handleCheckout(activeItems),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroDesignSystem.brandOrange,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFF94A3B8),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 2,
                      shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          activeItems.length > 1
                              ? 'Book ${activeItems.length} Services'
                              : 'Proceed to Book',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_rounded, size: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildCartItemRow(CartItem item) {
    final isSaved = item.isSavedForLater;
    final isNoteExpanded = _expandedNoteItemId == item.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: isSaved ? 0.5 : 1.0,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.heroSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: FixKaroDesignSystem.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.build_circle_outlined,
                      color: FixKaroDesignSystem.brandNavy,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.service.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        // Option selector
                        InkWell(
                          onTap: isSaved ? null : () => _showOptionPicker(item),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.selectedOption,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              if (!isSaved) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.expand_more, size: 14, color: Color(0xFF64748B)),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Quantity Controls (hidden when saved)
                  if (!isSaved)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () {
                            if (item.quantity > 1) {
                              _cartRepo.updateQuantity(item.id, item.quantity - 1);
                            } else {
                              _cartRepo.removeItem(item.id);
                            }
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                            ),
                            child: Icon(
                              item.quantity == 1
                                  ? Icons.delete_outline
                                  : Icons.remove,
                              size: 14,
                              color: item.quantity == 1
                                  ? FixKaroDesignSystem.errorRose
                                  : FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            '${item.quantity}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => _cartRepo.updateQuantity(item.id, item.quantity + 1),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                            ),
                            child: const Icon(
                              Icons.add,
                              size: 14,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(width: 12),
                  Text(
                    '₹${item.itemTotal.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                ],
              ),

              // Action row: Notes + Save for Later
              const SizedBox(height: 8),
              Row(
                children: [
                  // Note toggle
                  InkWell(
                    onTap: () {
                      setState(() {
                        if (_expandedNoteItemId == item.id) {
                          _commitNote(item);
                        } else {
                          _expandedNoteItemId = item.id;
                        }
                      });
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.customNote?.isNotEmpty == true
                              ? Icons.edit_note
                              : Icons.note_add_outlined,
                          size: 14,
                          color: const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.customNote?.isNotEmpty == true
                              ? item.customNote!
                              : 'Add note',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: item.customNote?.isNotEmpty == true
                                ? FixKaroDesignSystem.brandNavy
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  // Save for later toggle
                  GestureDetector(
                    onTap: () => _toggleSaveForLater(item),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isSaved ? Icons.bookmark : Icons.bookmark_border,
                          size: 14,
                          color: isSaved ? FixKaroDesignSystem.brandOrange : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isSaved ? 'Saved' : 'Save for later',
                          style: TextStyle(
                            fontSize: 11,
                            color: isSaved ? FixKaroDesignSystem.brandOrange : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Inline note editor
              if (isNoteExpanded) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController(item),
                  autofocus: true,
                  maxLines: 2,
                  maxLength: 200,
                  style: TextStyle(fontSize: 12, color: FixKaroDesignSystem.brandNavy),
                  decoration: InputDecoration(
                    hintText: 'Any special instructions for this service...',
                    hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.all(8),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.check, size: 16, color: FixKaroDesignSystem.successGreen),
                      onPressed: () => _commitNote(item),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showOptionPicker(CartItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Select Service Tier',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: FixKaroDesignSystem.brandNavy,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.service.name,
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            ..._kTiers.map((tier) {
              final basePrice = PricingEngine.parsePriceString(item.service.price);
              final total = basePrice + tier.extraCost;
              final isSelected = item.selectedOption == tier.label.split(' (')[0];
              return ListTile(
                dense: true,
                leading: Icon(
                  isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: isSelected ? FixKaroDesignSystem.brandOrange : const Color(0xFF64748B),
                ),
                title: Text(
                  tier.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    color: isSelected ? FixKaroDesignSystem.brandNavy : const Color(0xFF334155),
                  ),
                ),
                trailing: Text(
                  '₹${total.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: FixKaroDesignSystem.brandNavy,
                  ),
                ),
                onTap: () {
                  _changeOption(item, tier);
                  Navigator.of(ctx).pop();
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _billRow(String label, String value, {bool isDiscount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isDiscount ? FontWeight.bold : FontWeight.w500,
              color: isDiscount ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.brandNavy,
            ),
          ),
        ],
      ),
    );
  }
}

/// Multi-service combined booking confirmation dialog.
class _MultiServiceSummaryDialog extends StatelessWidget {
  final List<CartItem> items;
  final String? appliedCoupon;
  final double discountAmount;
  final VoidCallback onConfirm;

  const _MultiServiceSummaryDialog({
    required this.items,
    required this.appliedCoupon,
    required this.discountAmount,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final subtotal = items.fold(0.0, (s, i) => s + i.itemTotal);
    final breakdown = PricingEngine.calculate(
      basePrice: subtotal,
      discountAmount: discountAmount,
      couponCode: appliedCoupon,
    );

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Confirm Combined Booking',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: FixKaroDesignSystem.brandNavy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${items.length} services will be booked in a single visit.',
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              ...items.map((item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, size: 16, color: FixKaroDesignSystem.successGreen),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${item.service.name} × ${item.quantity}',
                            style: TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy),
                          ),
                        ),
                        Text(
                          '₹${item.itemTotal.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                      ],
                    ),
                  )),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total Payable',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: FixKaroDesignSystem.brandNavy),
                  ),
                  Text(
                    '₹${breakdown.totalAmount.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF64748B),
                        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Go Back'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onConfirm,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 2,
                        shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                      ),
                      child: const Text(
                        'Confirm Booking',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
