import '../../../core/services/app_config_service.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/cart_repository.dart';
import '../domain/cart_item.dart';
import 'checkout_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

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
    String selectedOption = item.selectedOption;
    int quantity = item.quantity;
    final noteController = TextEditingController(text: item.customNote ?? '');

    final availableOptions = [
      'Standard Service',
      'Express Service (+₹${AppConfigService.instance.expressSurcharge.toInt()})',
      'Inspection & Consultation',
    ];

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
                        'Edit Cart Item',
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
                    'Select Customization / Option',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: availableOptions.map((opt) {
                      final isSelected = opt == selectedOption;
                      return ChoiceChip(
                        label: Text(opt),
                        selected: isSelected,
                        selectedColor: FixKaroTheme.softFawn,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? FixKaroDesignSystem.cardSurface
                              : FixKaroTheme.carbonBlack,
                        ),
                        onSelected: (selected) {
                          if (selected) {
                            setModalState(() {
                              selectedOption = opt;
                            });
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),

                  Text(
                    'Quantity',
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
                          '$quantity',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      IconButton.outlined(
                        icon: const Icon(Icons.add_rounded),
                        onPressed: quantity < 99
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
                    'Special Notes / Instructions',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Bring extra ladder, check master bath tap',
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        _cartRepository.updateCartItem(
                          item.id,
                          selectedOption: selectedOption,
                          quantity: quantity,
                          customNote: noteController.text.trim().isEmpty
                              ? null
                              : noteController.text.trim(),
                        );
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Cart item updated'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      child: const Text('Save Changes'),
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
        title: const Text('Your Cart'),
        actions: [
          ValueListenableBuilder<List<CartItem>>(
            valueListenable: _cartRepository.itemsNotifier,
            builder: (context, items, _) {
              if (items.isEmpty) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'Clear Cart',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Clear Cart?'),
                      content: const Text(
                        'Are you sure you want to remove all items from your cart?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          onPressed: () {
                            _cartRepository.clearCart();
                            ScaffoldMessenger.of(context).clearSnackBars();
                            Navigator.of(ctx).pop();
                          },
                          child: const Text('Clear All'),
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
                      const FixKaroEmptyState(
                        title: 'Your Cart is Empty',
                        description:
                            'Browse our home services and add items to your cart.',
                      ),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).popUntil((route) => route.isFirst);
                        },
                        icon: const Icon(Icons.search_rounded),
                        label: const Text('Explore Services'),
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
                                      'Multi-service Cart: Services may be scheduled and fulfilled by certified specialists independently.',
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
                                Text(
                                  'Cart Items (${_cartRepository.totalItemCount})',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const Spacer(),
                                Text(
                                  '${items.length} unique ${items.length == 1 ? 'service' : 'services'}',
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
                                            '${item.service.name} removed from cart',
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
                                    'Bill Details',
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Text(
                                        'Item Subtotal (${_cartRepository.totalItemCount} items)',
                                        style: Theme.of(context).textTheme.bodyMedium,
                                      ),
                                      const Spacer(),
                                      Text(
                                        '₹${pricing.basePrice.toStringAsFixed(2)}',
                                        style: Theme.of(context).textTheme.bodyMedium,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Estimated Service Fee',
                                          style: Theme.of(context).textTheme.bodyMedium,
                                        ),
                                      ),
                                      Text(
                                        '₹${pricing.serviceFee.toStringAsFixed(2)}',
                                        style: Theme.of(context).textTheme.bodyMedium,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Taxes & Regulatory Fees (5% GST)',
                                          style: Theme.of(context).textTheme.bodyMedium,
                                        ),
                                      ),
                                      Text(
                                        '₹${pricing.tax.toStringAsFixed(2)}',
                                        style: Theme.of(context).textTheme.bodyMedium,
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 24),
                                  Row(
                                    children: [
                                      Text(
                                        'To Pay',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '₹${pricing.totalAmount.toStringAsFixed(2)}',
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
                              child: const Text('Continue Shopping'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const CheckoutScreen(),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                              label: const Text('Proceed to Checkout'),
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
                tooltip: 'Remove item',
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
                      'Note: ${item.customNote}',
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
                label: const Text('Edit'),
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
                    '₹${item.itemTotal.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  if (item.quantity > 1)
                    Text(
                      '₹${item.unitPrice.toStringAsFixed(2)} ea',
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
