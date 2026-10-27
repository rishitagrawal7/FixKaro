import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../home/data/home_repository.dart';
import '../../profile/data/notification_repository.dart';
import '../data/booking_repository.dart';
import '../data/coupon_repository.dart';
import '../data/payment_repository.dart';
import '../domain/booking_model.dart';
import '../domain/coupon_model.dart';
import '../domain/payment_model.dart';
import '../domain/pricing_engine.dart';
import '../../profile/presentation/customer_auth_gate.dart';
import 'booking_confirmation_screen.dart';
import 'payment_method_selector_card.dart';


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

  bool _isValidatingCoupon = false;

  Future<void> _applyCoupon() async {
    final code = _couponController.text.trim();
    if (code.isEmpty) {
      setState(() {
        _couponMessage = 'Please enter a coupon code.';
        _isCouponError = true;
      });
      return;
    }

    setState(() {
      _isValidatingCoupon = true;
      _couponMessage = null;
    });

    final basePrice = PricingEngine.parsePriceString(widget.service.price);
    final subtotal = basePrice + PricingEngine.defaultServiceFee;

    final result = await CouponRepository.instance.validateCoupon(code, subtotal);
    if (!mounted) return;

    setState(() {
      _isValidatingCoupon = false;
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

  @override
  void initState() {
    super.initState();
    CouponRepository.instance.fetchCoupons();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final authed = await ensureCustomerAuthenticated(context);
      if (!authed && mounted) {
        Navigator.of(context).pop();
      }
    });
  }

  DateTime _buildScheduledStart(DateTime date, String timeSlot) {
    int startHour = 9;
    final lower = timeSlot.toLowerCase();
    if (lower.contains('12:00') || lower.contains('12 pm')) {
      startHour = 12;
    } else if (lower.contains('03:00') || lower.contains('3 pm')) {
      startHour = 15;
    } else if (lower.contains('06:00') || lower.contains('6 pm')) {
      startHour = 18;
    }
    return DateTime(date.year, date.month, date.day, startHour, 0);
  }

  Future<void> _handlePaymentAndBooking() async {
    if (_isProcessing) return;

    final authed = await ensureCustomerAuthenticated(context);
    if (!authed || !mounted) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      final basePrice = PricingEngine.parsePriceString(widget.service.price);
      final breakdown = PricingEngine.calculate(
        basePrice: basePrice,
        discountAmount: _discountAmount,
        couponCode: _appliedCoupon?.code,
      );

      final items = [
        {
          'serviceId': widget.service.id,
          'name': widget.service.name,
          'quantity': 1,
          'unitPricePaise': PricingEngine.toPaise(basePrice),
        }
      ];

      final scheduledStart = _buildScheduledStart(widget.date, widget.timeSlot);
      final idempotencyKey = 'bk-pay-${DateTime.now().millisecondsSinceEpoch}-${widget.service.id.hashCode}';

      // 1. Create booking in real backend via API
      final responseMap = await BookingRepository.instance.createBookingFromApi(
        items: items,
        addressId: widget.address.id,
        scheduledStartTime: scheduledStart,
        couponCode: _appliedCoupon?.code,
        paymentMethod: _selectedMethod.displayName,
        idempotencyKey: idempotencyKey,
      ).timeout(const Duration(seconds: 25));

      final data = (responseMap.containsKey('data') && responseMap['data'] is Map<String, dynamic>)
          ? (responseMap['data'] as Map<String, dynamic>)
          : responseMap;

      final backendBookingId = data['id'] as String? ?? '';
      if (backendBookingId.isEmpty) {
        throw Exception('Server failed to return booking identifier.');
      }

      // 2. Process via PaymentRepository (Official Razorpay checkout or Pay on Completion)
      final paymentResult = await PaymentRepository.instance.processPayment(
        bookingId: backendBookingId,
        method: _selectedMethod,
        amount: breakdown.totalAmount,
      );

      if (!mounted) return;

      setState(() {
        _isProcessing = false;
      });

      if (paymentResult.isSuccess) {
        final confirmedBooking = BookingModel.fromJson({
          ...data,
          'service': widget.service.toJson(),
          'address': widget.address.toJson(),
          'date': widget.date.toIso8601String(),
          'timeSlot': widget.timeSlot,
          'paymentMethod': _selectedMethod.displayName,
          'paymentStatus': _selectedMethod == PaymentMethodType.payOnCompletion
              ? 'Pending'
              : 'Paid Online',
          'discountAmount': _discountAmount,
          'couponCode': _appliedCoupon?.code,
          'totalPrice': breakdown.totalAmount,
        });

        // Update local notifier so it is immediately visible in My Bookings
        final currentBookings = List<BookingModel>.from(BookingRepository.instance.bookingsNotifier.value);
        currentBookings.removeWhere((b) => b.id == confirmedBooking.id);
        currentBookings.insert(0, confirmedBooking);
        BookingRepository.instance.bookingsNotifier.value = currentBookings;

        // Emit in-app notification events
        NotificationRepository.instance.emitEvent(
          BookingCreatedEvent(backendBookingId, widget.service.name),
        );
        if (_selectedMethod != PaymentMethodType.payOnCompletion) {
          NotificationRepository.instance.emitEvent(
            PaymentSuccessEvent(
              backendBookingId,
              breakdown.totalAmount.toStringAsFixed(0),
              _selectedMethod.displayName,
            ),
          );
        }

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => BookingConfirmationScreen(booking: confirmedBooking),
          ),
          (route) => route.isFirst,
        );
      } else {
        // Emit payment failed notification
        NotificationRepository.instance.emitEvent(
          PaymentFailedEvent(
            backendBookingId,
            reason: paymentResult.message,
          ),
        );
        if (mounted) {
          setState(() {
            _isProcessing = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(paymentResult.message ?? 'Payment failed.'),
              backgroundColor: FixKaroDesignSystem.errorRose,
            ),
          );
        }
      }

    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
      });
      final msg = e is ApiException ? e.message : 'Failed to confirm booking. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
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
                                            onPressed: _isValidatingCoupon ? null : _applyCoupon,
                                            child: _isValidatingCoupon
                                                ? const SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child: CircularProgressIndicator(strokeWidth: 2),
                                                  )
                                                : const Text('Apply'),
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

                              // Payment Method Selection (Authoritative Shared Component)
                              PaymentMethodSelectorCard(
                                selectedMethod: _selectedMethod,
                                onChanged: (method) {
                                  setState(() {
                                    _selectedMethod = method;
                                  });
                                },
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
                            onPressed: _isProcessing ? null : _handlePaymentAndBooking,
                            icon: _isProcessing
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.lock_outline_rounded,
                                    size: 18,
                                  ),
                            label: Text(
                              _isProcessing
                                  ? 'Processing Booking...'
                                  : (_selectedMethod ==
                                          PaymentMethodType.payOnCompletion
                                      ? 'Confirm & Book Now'
                                      : 'Pay ₹${breakdown.totalAmount.toStringAsFixed(0)} & Book'),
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
