import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/data/payment_repository.dart';
import '../../booking/domain/booking_model.dart';
import '../../booking/domain/payment_model.dart';
import '../../booking/domain/pricing_engine.dart';
import '../../booking/presentation/booking_confirmation_screen.dart';
import '../data/cart_repository.dart';
import '../domain/cart_item.dart';

class ReviewOrderScreen extends StatefulWidget {
  const ReviewOrderScreen({
    super.key,
    required this.cartItems,
    required this.address,
    required this.date,
    required this.timeSlot,
    required this.recipient,
    required this.instructions,
    this.couponCode,
    this.discountAmount = 0.0,
    this.paymentMethod = PaymentMethodType.payOnCompletion,
  });

  final List<CartItem> cartItems;
  final UserAddress address;
  final DateTime date;
  final String timeSlot;
  final BookingRecipient recipient;
  final SpecialInstructions instructions;
  final String? couponCode;
  final double discountAmount;
  final PaymentMethodType paymentMethod;

  @override
  State<ReviewOrderScreen> createState() => _ReviewOrderScreenState();
}

class _ReviewOrderScreenState extends State<ReviewOrderScreen> {
  final BookingRepository _bookingRepository = BookingRepository.instance;
  final CartRepository _cartRepository = CartRepository.instance;

  late PaymentMethodType _selectedPaymentMethod;
  bool _isSubmitting = false;
  String? _submissionError;
  late final String _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _selectedPaymentMethod = widget.paymentMethod;
    _idempotencyKey =
        'idemp_cart_${DateTime.now().millisecondsSinceEpoch}_${widget.cartItems.length}';
  }

  Future<void> _confirmAndBook() async {
    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _submissionError = null;
    });

    try {
      final rawSubtotal =
          widget.cartItems.fold(0.0, (sum, item) => sum + item.itemTotal);
      final pricing = PricingEngine.calculate(
        basePrice: rawSubtotal,
        discountAmount: widget.discountAmount,
        couponCode: widget.couponCode,
      );

      final paymentStatus =
          _selectedPaymentMethod == PaymentMethodType.payOnCompletion
              ? 'Pending'
              : 'Paid Online';

      final createdBooking = _bookingRepository.createCartBooking(
        cartItems: widget.cartItems,
        address: widget.address,
        date: widget.date,
        timeSlot: widget.timeSlot,
        recipient: widget.recipient,
        instructions: widget.instructions,
        couponCode: widget.couponCode,
        discountAmount: widget.discountAmount,
        paymentMethod: _selectedPaymentMethod.displayName,
        paymentStatus: paymentStatus,
        idempotencyKey: _idempotencyKey,
      );

      // Process payment through PaymentRepository (parity with Direct Book)
      final paymentResult = await PaymentRepository.instance.processPayment(
        bookingId: createdBooking.id,
        method: _selectedPaymentMethod,
        amount: pricing.totalAmount,
      );

      if (!paymentResult.isSuccess) {
        if (mounted) {
          setState(() {
            _isSubmitting = false;
            _submissionError = paymentResult.message ??
                'Payment verification failed. Please try again.';
          });
        }
        return;
      }

      // Clear customer cart after booking confirmation
      _cartRepository.clearCart();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => BookingConfirmationScreen(booking: createdBooking),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submissionError =
              'Unable to process your order right now. Please tap retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawSubtotal =
        widget.cartItems.fold(0.0, (sum, item) => sum + item.itemTotal);
    final pricing = PricingEngine.calculate(
      basePrice: rawSubtotal,
      discountAmount: widget.discountAmount,
      couponCode: widget.couponCode,
    );

    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final formattedDate =
        '${widget.date.day} ${months[widget.date.month - 1]}, ${widget.date.year}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Order'),
      ),
      body: SafeArea(
        child: Column(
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
                        // Final Confirmation Banner
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.shield_rounded,
                                color: FixKaroDesignSystem.successGreen,
                                size: 24,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Final Order Review',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            color: FixKaroDesignSystem.successGreen,
                                          ),
                                    ),
                                    Text(
                                      'Please double-check all details below before tapping Confirm & Book.',
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingMd),

                        if (_submissionError != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: FixKaroDesignSystem.errorRose,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: FixKaroDesignSystem.errorRose,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _submissionError!,
                                    style: const TextStyle(
                                      color: FixKaroDesignSystem.errorRose,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: FixKaroDesignSystem.spacingMd),
                        ],

                        // Selected Services Summary
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Services Summary (${widget.cartItems.length})',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 12),
                              ...widget.cartItems.map((item) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.service.name,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                            Text(
                                              'Option: ${item.selectedOption} | Qty: ${item.quantity}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium,
                                            ),
                                            if (item.customNote != null &&
                                                item.customNote!.isNotEmpty)
                                              Text(
                                                'Note: ${item.customNote}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '₹${item.itemTotal.toStringAsFixed(2)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),

                        const SizedBox(height: FixKaroDesignSystem.spacingMd),

                        // Service Address & Recipient Details
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Fulfillment & Address',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Icon(Icons.location_on_rounded,
                                      size: 18, color: FixKaroTheme.softFawn),
                                  const SizedBox(width: 8),
                                  Text(
                                    widget.address.title,
                                    style: Theme.of(context).textTheme.labelLarge,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(left: 26),
                                child: Text(
                                  widget.address.fullAddress,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                              const Divider(height: 20),
                              Row(
                                children: [
                                  const Icon(Icons.person_outline_rounded,
                                      size: 18, color: FixKaroTheme.softFawn),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Recipient:',
                                    style: Theme.of(context).textTheme.labelLarge,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      widget.recipient.displaySummary,
                                      style: Theme.of(context).textTheme.bodyMedium,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Icon(Icons.calendar_month_rounded,
                                      size: 18, color: FixKaroTheme.softFawn),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Schedule:',
                                    style: Theme.of(context).textTheme.labelLarge,
                                  ),
                                  const SizedBox(width: 6),
                                   Expanded(
                                     child: Text(
                                     '$formattedDate (${widget.timeSlot})',
                                       style: Theme.of(context).textTheme.bodyMedium,
                                       overflow: TextOverflow.ellipsis,
                                     ),
                                   ),
                                ],
                              ),
                              if (widget.instructions.gateInstructions != null &&
                                      widget.instructions.gateInstructions!
                                          .isNotEmpty ||
                                  widget.instructions.houseNotes != null &&
                                      widget.instructions.houseNotes!
                                          .isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: FixKaroDesignSystem.softSand,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Instructions: ${widget.instructions.gateInstructions ?? ''} ${widget.instructions.houseNotes ?? ''}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: FixKaroDesignSystem.spacingMd),

                        // Multi-Service Marketplace Notice
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.storefront_rounded,
                                color: FixKaroTheme.softFawn,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Multi-Service Dispatch: Specialized professionals will be assigned per service category.',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: FixKaroDesignSystem.spacingMd),

                        // Final Bill Breakdown
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Payment & Bill Details',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Item Subtotal',
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                  Text(
                                    '₹${pricing.basePrice.toStringAsFixed(2)}',
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Platform / Service Fee',
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                  Text(
                                    '₹${pricing.serviceFee.toStringAsFixed(2)}',
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'GST / Taxes (5%)',
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                  Text(
                                    '₹${pricing.tax.toStringAsFixed(2)}',
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                              if (widget.discountAmount > 0) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Coupon Discount',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: FixKaroDesignSystem.successGreen,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      '-₹${widget.discountAmount.toStringAsFixed(2)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: FixKaroDesignSystem.successGreen,
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                              const Divider(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Total Payable',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    '₹${pricing.totalAmount.toStringAsFixed(2)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: FixKaroTheme.carbonBlack,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Divider(height: 1),
                              const SizedBox(height: 12),
                              Text(
                                'Payment Method',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              ...PaymentMethodType.values.map((method) {
                                final isSelected =
                                    _selectedPaymentMethod == method;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: InkWell(
                                    onTap: () {
                                      setState(() {
                                        _selectedPaymentMethod = method;
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(
                                        FixKaroDesignSystem.radiusMd),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? FixKaroDesignSystem.heroSurface
                                                .withValues(alpha: 0.4)
                                            : FixKaroDesignSystem.cardSurface,
                                        borderRadius: BorderRadius.circular(
                                            FixKaroDesignSystem.radiusMd),
                                        border: Border.all(
                                          color: isSelected
                                              ? FixKaroTheme.softFawn
                                              : FixKaroDesignSystem.cardBorder,
                                          width: isSelected ? 1.5 : 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            isSelected
                                                ? Icons
                                                    .radio_button_checked_rounded
                                                : Icons
                                                    .radio_button_off_rounded,
                                            color: isSelected
                                                ? FixKaroTheme.carbonBlack
                                                : FixKaroTheme.mutedText,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              method.displayName,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: isSelected
                                                        ? FontWeight.w600
                                                        : FontWeight.normal,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                        if (_submissionError != null) ...[
                          const SizedBox(height: FixKaroDesignSystem.spacingMd),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.errorRose
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(
                                  FixKaroDesignSystem.radiusMd),
                              border: Border.all(
                                color: FixKaroDesignSystem.errorRose
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: FixKaroDesignSystem.errorRose,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _submissionError!,
                                    style: const TextStyle(
                                      color: FixKaroDesignSystem.errorRose,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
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
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isSubmitting ? null : _confirmAndBook,
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: FixKaroTheme.carbonBlack,
                              ),
                            )
                          : const Icon(Icons.check_circle_rounded, size: 20),
                      label: Text(
                        _isSubmitting
                            ? 'Creating Booking...'
                            : 'Confirm & Book (₹${pricing.totalAmount.toStringAsFixed(2)})',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
