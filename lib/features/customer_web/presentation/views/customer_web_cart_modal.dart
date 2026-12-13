import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../booking/data/coupon_repository.dart';
import '../../../cart/data/cart_repository.dart';
import '../../../cart/domain/cart_item.dart';
import '../../../home/data/home_repository.dart';
import 'customer_web_offers_modal.dart';
import '../../../../core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';

class CustomerWebCartModal extends StatefulWidget {
  final void Function(PopularService service, [List<CartItem>? cartItems])? onProceedToBooking;

  const CustomerWebCartModal({
    super.key,
    this.onProceedToBooking,
  });

  static Future<void> show(
    BuildContext context, {
    void Function(PopularService service, [List<CartItem>? cartItems])? onProceedToBooking,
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

  Future<void> _applyCoupon() async {
    final code = _couponController.text.trim().toUpperCase();
    if (code.isEmpty) return;
    final result = await CouponRepository.instance.validateCoupon(code, _cartRepo.subtotal);
    if (!mounted) return;
    setState(() {
      _appliedCoupon = result.isValid ? code : null;
      _discountAmount = result.isValid ? result.discountAmount : 0.0;
      _couponError = result.isValid ? null : result.message;
    });
  }

  void _removeCoupon() {
    setState(() {
      _appliedCoupon = null;
      _discountAmount = 0.0;
      _couponError = null;
      _couponController.clear();
    });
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
    Navigator.of(context).pop();
    widget.onProceedToBooking?.call(items.first.service, items);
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
                            tr('web.cart.your_service_cart'),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                          Text(
                            items.isEmpty
                                ? tr('web.cart.no_services_added')
                                : tr(_cartRepo.totalItemCount == 1 ? 'web.cart.item_selected_one' : 'web.cart.item_selected_many', {'count': _cartRepo.totalItemCount}),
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
                          child: Text(tr('clear_all'), style: TextStyle(fontSize: 12)),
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
                          tr('web.cart.your_cart_is_empty'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr('web.cart.explore_our_catalog_and_add'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.search, size: 16),
                          label: Text(tr('web.cart.browse_services')),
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
                        Text(
                          tr('web.cart.saved_for_later'),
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
                                ? tr('web.cart.coupon_applied', {'appliedCoupon': _appliedCoupon})
                                : tr('web.cart.enter_coupon'),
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
                          tooltip: tr('web.cart.remove_coupon'),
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
                          child: Text(tr('web.cart.apply'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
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
                          tr('web.cart.view_available_offers'),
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
                      _billRow(tr('web.cart.items_subtotal'), '₹${breakdown.basePrice.toStringAsFixed(0)}'),
                      if (breakdown.discountAmount > 0)
                        _billRow(
                          tr('web.cart.promo_discount', {'code': breakdown.appliedCouponCode ?? tr('web.cart.coupon')}),
                          '-₹${breakdown.discountAmount.toStringAsFixed(0)}',
                          isDiscount: true,
                        ),
                      _billRow(tr('web.cart.taxes_gst_18', {'gst': PricingEngine.gstPercentLabel}), '₹${breakdown.tax.toStringAsFixed(0)}'),
                      const Divider(color: FixKaroDesignSystem.cardBorder, height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            tr('web.cart.estimated_total'),
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroDesignSystem.brandNavy),
                          ),
                          Text(
                            tr('web.cart.text', {'totalAmount': breakdown.totalAmount.toStringAsFixed(0)}),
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
                              ? tr('web.cart.book_services', {'activeItemsCount': activeItems.length})
                              : tr('web.cart.proceed_to_book'),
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
                    tr('web.cart.text_2', {'itemTotal': item.itemTotal.toStringAsFixed(0)}),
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
                              : tr('web.cart.add_note'),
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
                          isSaved ? tr('web.cart.saved') : tr('web.cart.save_for_later'),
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
                    hintText: tr('web.cart.any_special_instructions_for_this'),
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

