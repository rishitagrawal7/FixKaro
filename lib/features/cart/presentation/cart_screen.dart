import 'package:fixkaro_app/features/profile/presentation/customer_auth_gate.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/cart_repository.dart';
import '../domain/cart_item.dart';
import 'checkout_screen.dart';
import '../../../core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key, this.onExplorePressed});

  /// Set when the cart is a Home tab: switches to the first tab. Otherwise the screen is closed.
  final VoidCallback? onExplorePressed;

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final CartRepository _cartRepository = CartRepository.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
      }
    });
  }

  void _showEditItemSheet(CartItem item) {
    int quantity = item.quantity;
    final noteController = TextEditingController(text: item.customNote ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.only(
                left: FixKaroDesignSystem.spacingMd,
                right: FixKaroDesignSystem.spacingMd,
                top: FixKaroDesignSystem.spacingMd,
                bottom: viewInsetsBottom + FixKaroDesignSystem.spacingLg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        tr('cart.edit_cart_item'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.service.name,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),

                  Text(
                    tr('cart.quantity'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton.outlined(
                        icon: const Icon(Icons.remove_rounded),
                        onPressed: quantity > 1
                            ? () {
                                setModalState(() {
                                  quantity--;
                                });
                              }
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          tr('cart.fmt_quantity', {'quantity': quantity}),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      IconButton.outlined(
                        icon: const Icon(Icons.add_rounded),
                        onPressed: quantity < CartRepository.maxQuantity
                            ? () {
                                setModalState(() {
                                  quantity++;
                                });
                              }
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),

                  Text(
                    tr('cart.special_notes_instructions'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: noteController,
                    decoration: InputDecoration(
                      hintText: tr('cart.e_g_bring_extra_ladder'),
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        _cartRepository.updateCartItem(
                          item.id,
                          quantity: quantity,
                          customNote: noteController.text.trim().isEmpty
                              ? null
                              : noteController.text.trim(),
                        );
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(tr('cart.cart_item_updated')),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      child: Text(tr('cart.save_changes')),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('cart.your_cart')),
        actions: [
          ValueListenableBuilder<List<CartItem>>(
            valueListenable: _cartRepository.itemsNotifier,
            builder: (context, items, _) {
              if (items.isEmpty) return const SizedBox.shrink();
              return IconButton(
                tooltip: tr('cart.clear_cart'),
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(tr('cart.clear_cart_2')),
                      content: Text(
                        tr('cart.are_you_sure_you_want'),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: Text(tr('cart.cancel')),
                        ),
                        ElevatedButton(
                          onPressed: () {
                            _cartRepository.clearCart();
                            ScaffoldMessenger.of(context).clearSnackBars();
                            Navigator.of(ctx).pop();
                          },
                          child: Text(tr('cart.clear_all')),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ValueListenableBuilder<List<CartItem>>(
          valueListenable: _cartRepository.itemsNotifier,
          builder: (context, items, _) {
            if (items.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FixKaroEmptyState(
                        title: tr('cart.your_cart_is_empty'),
                        description: tr('cart.browse_services'),
                      ),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      ElevatedButton.icon(
                        key: const Key('cart_explore_services'),
                        onPressed: () {
                          final goHome = widget.onExplorePressed;
                          if (goHome != null) {
                            goHome();
                          } else {
                            Navigator.of(context).popUntil((route) => route.isFirst);
                          }
                        },
                        icon: const Icon(Icons.search_rounded),
                        label: Text(tr('cart.explore_services')),
                      ),
                    ],
                  ),
                ),
              );
            }

            final pricing = _cartRepository.calculatePricing();

            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 800),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Marketplace Rule Banner
                            FixKaroSectionCard(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline_rounded,
                                    color: FixKaroTheme.softFawn,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      tr('cart.multi_service_cart_services_may'),
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingMd),

                            // Items List Header
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tr('cart.cart_items', {'totalItemCount': _cartRepository.totalItemCount}),
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                ),
                                Text(
                                  tr(items.length == 1 ? 'cart.unique_service' : 'cart.unique_services', {'items': items.length}),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingSm),

                            // Cart Item List
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: items.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final item = items[index];
                                return _CartItemCard(
                                  item: item,
                                  onEdit: () => _showEditItemSheet(item),
                                  onQuantityChanged: (newQty) {
                                    _cartRepository.updateQuantity(
                                      item.id,
                                      newQty,
                                    );
                                  },
                                  onRemove: () {
                                    _cartRepository.removeItem(item.id);
                                    ScaffoldMessenger.of(context)
                                      ..hideCurrentSnackBar()
                                      ..showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            tr('cart.removed_from_cart', {'service': item.service.name}),
                                          ),
                                          duration: const Duration(seconds: 2),
                                        ),
                                      );
                                  },
                                );
                              },
                            ),

                            const SizedBox(height: FixKaroDesignSystem.spacingLg),

                            // Price Summary Section
                            FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('cart.bill_details'),
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          tr('cart.item_subtotal_items', {'totalItemCount': _cartRepository.totalItemCount}),
                                          style: Theme.of(context).textTheme.bodyMedium,
                                        ),
                                      ),
                                      Text(
                                        tr('cart.fmt_amount_baseprice', {'basePrice': pricing.basePrice.toStringAsFixed(2)}),
                                        style: Theme.of(context).textTheme.bodyMedium,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          tr('cart.taxes_gst_18', {'gst': PricingEngine.gstPercentLabel}),
                                          style: Theme.of(context).textTheme.bodyMedium,
                                        ),
                                      ),
                                      Text(
                                        tr('cart.fmt_amount_tax', {'tax': pricing.tax.toStringAsFixed(2)}),
                                        style: Theme.of(context).textTheme.bodyMedium,
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 24),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          tr('cart.to_pay'),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ),
                                      Text(
                                        tr('cart.fmt_amount_totalamount', {'totalAmount': pricing.totalAmount.toStringAsFixed(2)}),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: FixKaroTheme.carbonBlack,
                                            ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Sticky Bottom Action Bar
                Container(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  decoration: const BoxDecoration(
                    color: FixKaroDesignSystem.cardSurface,
                    border: Border(
                      top: BorderSide(color: FixKaroDesignSystem.cardBorder),
                    ),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 800),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                              },
                              child: Text(tr('cart.continue_shopping')),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                // Addresses and prices need an account: ask before checkout, not at the end of it
                                if (!await ensureCustomerAuthenticated(context) || !context.mounted) return;
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const CheckoutScreen(),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                              label: Text(tr('cart.proceed_to_checkout')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CartItemCard extends StatelessWidget {
  const _CartItemCard({
    required this.item,
    required this.onEdit,
    required this.onQuantityChanged,
    required this.onRemove,
  });

  final CartItem item;
  final VoidCallback onEdit;
  final ValueChanged<int> onQuantityChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.softSand,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.build_rounded,
                  color: FixKaroTheme.softFawn,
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
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      children: [
                        FixKaroStatusBadge(
                          label: item.selectedOption,
                          color: FixKaroTheme.softFawn,
                        ),
                        FixKaroStatusBadge(
                          label: item.estimatedDuration,
                          color: FixKaroTheme.mutedText,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('cart.remove_item'),
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                onPressed: onRemove,
              ),
            ],
          ),
          if (item.customNote != null && item.customNote!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.softSand,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.note_alt_outlined,
                    size: 14,
                    color: FixKaroTheme.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr('cart.note', {'customNote': item.customNote}),
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 20),
          Row(
            children: [
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(tr('cart.edit')),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const Spacer(),
              // Quantity selector
              Container(
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.softSand,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onQuantityChanged(item.quantity - 1),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(Icons.remove_rounded, size: 18),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        '${item.quantity}',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onQuantityChanged(item.quantity + 1),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(Icons.add_rounded, size: 18),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    tr('cart.fmt_amount_itemtotal', {'itemTotal': item.itemTotal.toStringAsFixed(2)}),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  if (item.quantity > 1)
                    Text(
                      tr('cart.ea', {'unitPrice': item.unitPrice.toStringAsFixed(2)}),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
