import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../home/data/home_repository.dart';
import '../data/booking_repository.dart';
import '../data/coupon_repository.dart';
import '../data/payment_repository.dart';
import '../domain/booking_model.dart';
import '../domain/coupon_model.dart';
import '../domain/payment_model.dart';
import '../domain/pricing_engine.dart';
import 'booking_confirmation_screen.dart';

class SelectPaymentScreen extends StatefulWidget {
  const SelectPaymentScreen({
    super.key,
    required this.service,
    required this.address,
    required this.date,
    required this.timeSlot,
  });

  final PopularService service;
  final UserAddress address;
  final DateTime date;
  final String timeSlot;

  @override
  State<SelectPaymentScreen> createState() => _SelectPaymentScreenState();
}

class _SelectPaymentScreenState extends State<SelectPaymentScreen> {
  final TextEditingController _couponController = TextEditingController();
  PaymentMethodType _selectedMethod = PaymentMethodType.payOnCompletion;

  CouponModel? _appliedCoupon;
  double _discountAmount = 0.0;
  String? _couponMessage;
  bool _isCouponError = false;
  bool _isProcessing = false;

  @override
  void dispose() {
    _couponController.dispose();
    super.dispose();
  }

  void _applyCoupon() {
    final code = _couponController.text.trim();
    final basePrice = PricingEngine.parsePriceString(widget.service.price);
    final subtotal = basePrice + PricingEngine.defaultServiceFee;

    final result = CouponRepository.instance.validateCoupon(code, subtotal);
    setState(() {
      if (result.isValid) {
        _appliedCoupon = result.coupon;
        _discountAmount = result.discountAmount;
        _couponMessage = result.message;
        _isCouponError = false;
      } else {
        _appliedCoupon = null;
        _discountAmount = 0.0;
        _couponMessage = result.message;
        _isCouponError = true;
      }
    });
  }

  void _removeCoupon() {
    setState(() {
      _couponController.clear();
      _appliedCoupon = null;
      _discountAmount = 0.0;
      _couponMessage = null;
      _isCouponError = false;
    });
  }

  Future<void> _handlePaymentAndBooking() async {
    setState(() {
      _isProcessing = true;
    });

    final basePrice = PricingEngine.parsePriceString(widget.service.price);
    final breakdown = PricingEngine.calculate(
      basePrice: basePrice,
      discountAmount: _discountAmount,
      couponCode: _appliedCoupon?.code,
    );

    // 1. Create booking in repository
    final booking = BookingRepository.instance.createBooking(
      service: widget.service,
      address: widget.address,
      date: widget.date,
      timeSlot: widget.timeSlot,
      paymentMethod: _selectedMethod.displayName,
      paymentStatus: _selectedMethod == PaymentMethodType.payOnCompletion
          ? 'Pending'
          : 'Paid Online',
      discountAmount: _discountAmount,
      couponCode: _appliedCoupon?.code,
    );

    // 2. Process via PaymentRepository
    final paymentResult = await PaymentRepository.instance.processPayment(
      bookingId: booking.id,
      method: _selectedMethod,
      amount: breakdown.totalAmount,
    );

    if (!mounted) return;

    setState(() {
      _isProcessing = false;
    });

    if (paymentResult.isSuccess) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => BookingConfirmationScreen(booking: booking),
        ),
        (route) => route.isFirst,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(paymentResult.message ?? 'Payment failed.'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final basePrice = PricingEngine.parsePriceString(widget.service.price);
    final breakdown = PricingEngine.calculate(
      basePrice: basePrice,
      discountAmount: _discountAmount,
      couponCode: _appliedCoupon?.code,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment & Checkout'),
      ),
      body: SafeArea(
        child: _isProcessing
            ? const FixKaroLoadingState(message: 'Securing your transaction...')
            : Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(
                        FixKaroDesignSystem.spacingMd,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 800),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Coupon Section Card
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Coupons & Offers',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _couponController,
                                            textCapitalization:
                                                TextCapitalization.characters,
                                            decoration: const InputDecoration(
                                              hintText:
                                                  'Enter coupon (e.g. FIXKARO50)',
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 10,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (_appliedCoupon != null)
                                          OutlinedButton(
                                            onPressed: _removeCoupon,
                                            child: const Text('Remove'),
                                          )
                                        else
                                          ElevatedButton(
                                            onPressed: _applyCoupon,
                                            child: const Text('Apply'),
                                          ),
                                      ],
                                    ),
                                    if (_couponMessage != null) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        _couponMessage!,
                                        style: TextStyle(
                                          color: _isCouponError
                                              ? FixKaroDesignSystem.errorRose
                                              : FixKaroDesignSystem.successGreen,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: FixKaroDesignSystem.spacingLg,
                              ),

                              // Payment Method Selection
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Select Payment Method',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    const SizedBox(height: 12),
                                    ...PaymentMethodType.values.map((method) {
                                      final isSelected = _selectedMethod == method;
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 8),
                                        child: InkWell(
                                          onTap: () {
                                            setState(() {
                                              _selectedMethod = method;
                                            });
                                          },
                                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                                          child: Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? FixKaroDesignSystem.heroSurface.withValues(alpha: 0.4)
                                                  : FixKaroDesignSystem.cardSurface,
                                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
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
                                                      ? Icons.radio_button_checked_rounded
                                                      : Icons.radio_button_off_rounded,
                                                  color: isSelected
                                                      ? FixKaroTheme.carbonBlack
                                                      : FixKaroTheme.mutedText,
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        method.displayName,
                                                        style: Theme.of(context).textTheme.labelLarge,
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        method == PaymentMethodType.payOnCompletion
                                                            ? 'Pay cash or UPI directly to technician after service'
                                                            : 'Instant 100% secure gateway checkout',
                                                        style: Theme.of(context).textTheme.bodySmall,
                                                      ),
                                                    ],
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
                              const SizedBox(
                                height: FixKaroDesignSystem.spacingLg,
                              ),

                              // Final Price Summary Card
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Payment Summary',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    const SizedBox(height: 12),
                                    _SummaryRow(
                                      label: 'Base Price',
                                      value:
                                          '₹${breakdown.basePrice.toStringAsFixed(0)}',
                                    ),
                                    const SizedBox(height: 6),
                                    _SummaryRow(
                                      label: 'Standard Inspection & Safety Fee',
                                      value:
                                          '₹${breakdown.serviceFee.toStringAsFixed(0)}',
                                    ),
                                    if (breakdown.discountAmount > 0) ...[
                                      const SizedBox(height: 6),
                                      _SummaryRow(
                                        label:
                                            'Coupon Discount (${breakdown.appliedCouponCode})',
                                        value:
                                            '-₹${breakdown.discountAmount.toStringAsFixed(0)}',
                                        valueColor:
                                            FixKaroDesignSystem.successGreen,
                                      ),
                                    ],
                                    const SizedBox(height: 6),
                                    _SummaryRow(
                                      label: 'Taxes & GST (5%)',
                                      value:
                                          '₹${breakdown.tax.toStringAsFixed(2)}',
                                    ),
                                    const Divider(height: 24),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Total Amount Payable',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                        Text(
                                          '₹${breakdown.totalAmount.toStringAsFixed(0)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineMedium
                                              ?.copyWith(
                                                color: FixKaroTheme.carbonBlack,
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: FixKaroDesignSystem.spacingXl,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Bottom Action Bar
                  Container(
                    padding: const EdgeInsets.all(
                      FixKaroDesignSystem.spacingMd,
                    ),
                    decoration: const BoxDecoration(
                      color: FixKaroDesignSystem.cardSurface,
                      border: Border(
                        top: BorderSide(
                          color: FixKaroDesignSystem.cardBorder,
                        ),
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 800),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _handlePaymentAndBooking,
                            icon: const Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _selectedMethod ==
                                      PaymentMethodType.payOnCompletion
                                  ? 'Confirm & Book Now'
                                  : 'Pay ₹${breakdown.totalAmount.toStringAsFixed(0)} & Book',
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

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: valueColor,
              ),
        ),
      ],
    );
  }
}
