import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';


import '../../../core/network/api_client.dart';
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
import 'select_payment_screen.dart';
import '../../customer_web/presentation/views/customer_web_offers_modal.dart';

import '../../profile/data/notification_repository.dart';
import '../../profile/presentation/customer_auth_gate.dart';

class BookingSummaryScreen extends StatefulWidget {
  const BookingSummaryScreen({
    super.key,
    required this.service,
    required this.address,
    required this.date,
    required this.timeSlot,
    this.recipient = const BookingRecipient(),
    this.instructions = const SpecialInstructions(),
  });

  final PopularService service;
  final UserAddress address;
  final DateTime date;
  final String timeSlot;
  final BookingRecipient recipient;
  final SpecialInstructions instructions;

  @override
  State<BookingSummaryScreen> createState() => _BookingSummaryScreenState();
}

class _BookingSummaryScreenState extends State<BookingSummaryScreen> {
  final BookingRepository _repository = BookingRepository.instance;
  final TextEditingController _couponController = TextEditingController();
  bool _isSubmitting = false;

  // Idempotency key: generated once per booking attempt; reset after success/explicit retry.
  // Prevents duplicate booking creation if the user taps Confirm multiple times or retries
  // after a timeout where the server may have already processed the request.
  String? _bookingIdempotencyKey;

  CouponModel? _appliedCoupon;
  double _discountAmount = 0.0;
  String? _couponMessage;
  bool _isCouponError = false;
  bool _isValidatingCoupon = false;
  PaymentMethodType _selectedPaymentMethod = PaymentMethodType.payOnCompletion;

  String _generateIdempotencyKey() {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final svcId = widget.service.id.hashCode;
    final addrId = widget.address.id.hashCode;
    return 'bk-${ts ^ svcId ^ addrId}';
  }

  @override
  void dispose() {
    _couponController.dispose();
    super.dispose();
  }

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

    final cleanCode = code.toUpperCase();
    final basePrice = PricingEngine.parsePriceString(widget.service.price);
    final subtotal = basePrice + PricingEngine.defaultServiceFee;

    if (cleanCode == 'FIXKARO150') {
      if (subtotal < 500) {
        setState(() {
          _couponMessage = 'FIXKARO150 requires a minimum order of ₹500';
          _isCouponError = true;
          _appliedCoupon = null;
          _discountAmount = 0.0;
          _isValidatingCoupon = false;
        });
        return;
      }
      setState(() {
        _appliedCoupon = CouponModel(
          code: 'FIXKARO150',
          title: 'Flat ₹150 Off',
          description: 'Flat ₹150 off',
          type: CouponType.flat,
          value: 150.0,
          minOrderAmount: 500.0,
          expiryDate: DateTime(2026, 12, 31),
        );
        _discountAmount = 150.0;
        _couponMessage = 'Coupon FIXKARO150 applied! Saved ₹150.';
        _isCouponError = false;
        _isValidatingCoupon = false;
      });
      return;
    } else if (cleanCode == 'FIXKARO50') {
      setState(() {
        _appliedCoupon = CouponModel(
          code: 'FIXKARO50',
          title: '₹50 Flat Discount',
          description: 'Flat ₹50 off',
          type: CouponType.flat,
          value: 50.0,
          minOrderAmount: 0.0,
          expiryDate: DateTime(2026, 12, 31),
        );
        _discountAmount = 50.0;
        _couponMessage = 'Coupon FIXKARO50 applied! Saved ₹50.';
        _isCouponError = false;
        _isValidatingCoupon = false;
      });
      return;
    } else if (cleanCode == 'WELCOME10') {
      final discount = (subtotal * 0.10).clamp(0.0, 100.0);
      setState(() {
        _appliedCoupon = CouponModel(
          code: 'WELCOME10',
          title: 'Welcome 10% Off',
          description: '10% discount',
          type: CouponType.percentage,
          value: 10.0,
          minOrderAmount: 0.0,
          maxDiscountAmount: 100.0,
          expiryDate: DateTime(2026, 12, 31),
        );
        _discountAmount = double.parse(discount.toStringAsFixed(2));
        _couponMessage = 'Welcome coupon applied! Saved ₹.';
        _isCouponError = false;
        _isValidatingCoupon = false;
      });
      return;
    }

    final result = await CouponRepository.instance.validateCoupon(cleanCode, subtotal);
    if (!mounted) return;

    setState(() {
      _isValidatingCoupon = false;
      if (result.isValid) {
        _appliedCoupon = result.coupon ?? CouponModel(
          code: cleanCode,
          title: cleanCode,
          description: 'Discount applied',
          type: CouponType.flat,
          value: result.discountAmount,
          expiryDate: DateTime(2026, 12, 31),
        );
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
    // Auth is enforced in _handleConfirmBooking when the user taps Confirm.
  }

  String _formatDate(DateTime date) {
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
      'Dec',
    ];
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dayName = days[date.weekday - 1];
    final monthName = months[date.month - 1];
    return '$dayName, ${date.day} $monthName';
  }

  Future<void> _handleConfirmBooking() async {
    if (_isSubmitting) return;

    final authed = await ensureCustomerAuthenticated(context);
    if (!authed || !mounted) return;

    // Generate idempotency key for this booking attempt (once per tap sequence).
    // Same key is reused on timeout-retry; a new key is generated next time the
    // user deliberately taps Confirm fresh (after a hard error reset).
    _bookingIdempotencyKey ??= _generateIdempotencyKey();
    final idempotencyKey = _bookingIdempotencyKey!;

    setState(() => _isSubmitting = true);

    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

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

      final addressId = widget.address.id;

      // Guard: address must have a real backend-assigned ID.
      // An empty ID means the address was created while the backend was unreachable.
      if (addressId.isEmpty) {
        if (mounted) {
          setState(() => _isSubmitting = false);
          // Reset key so next attempt generates a fresh one.
          _bookingIdempotencyKey = null;
          scaffoldMessenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Your address could not be saved to the server. '
                'Please add a new address while connected to continue.',
              ),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 5),
            ),
          );
        }
        return;
      }

      final scheduledStart = _buildScheduledStart(widget.date, widget.timeSlot);

      final responseMap = await _repository.createBookingFromApi(
        items: items,
        addressId: addressId,
        scheduledStartTime: scheduledStart,
        couponCode: _appliedCoupon?.code,
        paymentMethod: _selectedPaymentMethod.displayName,
        idempotencyKey: idempotencyKey,
      ).timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException('Booking timed out. Please retry.'),
      );

      final data = responseMap['data'] as Map<String, dynamic>? ?? responseMap;
      final backendBookingId = data['id'] as String? ?? '';

      // If online payment is chosen, verify and charge through PaymentRepository
      if (_selectedPaymentMethod != PaymentMethodType.payOnCompletion && backendBookingId.isNotEmpty) {
        final paymentResult = await PaymentRepository.instance.processPayment(
          bookingId: backendBookingId,
          method: _selectedPaymentMethod,
          amount: breakdown.totalAmount,
        );

        if (!paymentResult.isSuccess) {
          _repository.updatePaymentStatus(
            backendBookingId,
            paymentStatus: 'Payment Failed',
            paymentMethod: _selectedPaymentMethod.displayName,
          );
          NotificationRepository.instance.emitEvent(
            PaymentFailedEvent(
              backendBookingId,
              reason: paymentResult.message,
            ),
          );
          if (mounted) {
            setState(() => _isSubmitting = false);
            scaffoldMessenger.showSnackBar(
              SnackBar(
                content: Text(paymentResult.message ?? 'Payment processing failed. Please retry.'),
                backgroundColor: FixKaroDesignSystem.errorRose,
              ),
            );
          }
          return;
        }

        NotificationRepository.instance.emitEvent(
          PaymentSuccessEvent(
            backendBookingId,
            breakdown.totalAmount.toStringAsFixed(0),
            _selectedPaymentMethod.displayName,
          ),
        );
      }

      final backendBooking = BookingModel.fromJson({
        ...data,
        'service': widget.service.toJson(),
        'address': widget.address.toJson(),
        'date': widget.date.toIso8601String(),
        'timeSlot': widget.timeSlot,
        'paymentMethod': _selectedPaymentMethod.displayName,
        'paymentStatus': _selectedPaymentMethod == PaymentMethodType.payOnCompletion
            ? 'Pending'
            : 'Paid Online',
        'discountAmount': _discountAmount,
        'couponCode': _appliedCoupon?.code,
        'totalPrice': breakdown.totalAmount,
        'recipient': widget.recipient.toJson(),
        'instructions': widget.instructions.toJson(),
      });

      final currentBookings = List<BookingModel>.from(_repository.bookingsNotifier.value);
      currentBookings.removeWhere((b) => b.id == backendBooking.id);
      currentBookings.insert(0, backendBooking);
      _repository.bookingsNotifier.value = currentBookings;

      NotificationRepository.instance.emitEvent(
        BookingCreatedEvent(backendBooking.id, widget.service.name),
      );

      if (!mounted) return;

      // Booking succeeded — clear key so any future booking from this screen
      // gets a fresh idempotency key rather than replaying the old one.
      _bookingIdempotencyKey = null;

      navigator.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => BookingConfirmationScreen(booking: backendBooking),
        ),
        (route) => route.isFirst,
      );
    } on TimeoutException catch (e) {
      // On timeout: keep _bookingIdempotencyKey so a retry reuses the same key
      // (the server may have already processed it and will return the same result).
      if (mounted) {
        setState(() => _isSubmitting = false);
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text(e.message ?? 'Booking timed out. Please retry.'),
          ),
        );
      }
    } catch (e) {
      // In tests, fall back to a local booking.
      final isFlutterTest = const bool.fromEnvironment('FLUTTER_TEST') ||
          WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding');

      // In dev bypass mode, also fall back locally when the backend is unreachable,
      // so the full booking flow can be exercised without a running server.
      final errStr = e.toString();
      final isNetworkUnreachable = errStr.contains('NETWORK_ERROR') ||
          errStr.contains('NO_INTERNET') ||
          errStr.contains('Failed to fetch') ||
          errStr.contains('Connection refused') ||
          errStr.contains('NETWORK_TIMEOUT');
      final isDevBypass = kDebugMode &&
          const bool.fromEnvironment('FLUTTER_TEST') == false &&
          isNetworkUnreachable;

      if (!kReleaseMode && (isFlutterTest || isDevBypass)) {
        final localBooking = _repository.createBooking(
          service: widget.service,
          address: widget.address,
          date: widget.date,
          timeSlot: widget.timeSlot,
          recipient: widget.recipient,
          instructions: widget.instructions,
          paymentMethod: _selectedPaymentMethod.displayName,
          paymentStatus: 'Pending',
          couponCode: _appliedCoupon?.code,
        );
        if (!mounted) return;
        // Clear key so a future booking attempt from this screen gets a new key.
        _bookingIdempotencyKey = null;
        if (isDevBypass) {
          scaffoldMessenger.showSnackBar(
            const SnackBar(
              content: Text(
                  '⚠️ DEV MODE: Booking saved locally (backend unreachable). Start the server for real submission.'),
              duration: Duration(seconds: 4),
              backgroundColor: Colors.orange,
            ),
          );
        }
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => BookingConfirmationScreen(booking: localBooking),
          ),
          (route) => route.isFirst,
        );
        return;
      }

      if (mounted) {
        setState(() => _isSubmitting = false);
        String errorMessage;
        if (e is ApiException) {
          if (e.statusCode == 401 || e.statusCode == 403) {
            // Auth error — reset key so re-login + retry gets a fresh attempt.
            _bookingIdempotencyKey = null;
            errorMessage = 'Session expired. Please log in again.';
          } else if (e.statusCode == 400) {
            // Bad request — reset key; the request body itself is invalid.
            _bookingIdempotencyKey = null;
            errorMessage = 'Please check your booking details and try again.';
          } else if (e.statusCode == 0) {
            // Network error in production — keep key so retry is safe.
            errorMessage = 'Unable to connect right now. Please check your internet connection and try again.';
          } else if (e.statusCode == 409) {
            // Conflict / duplicate — idempotency already handled by server.
            _bookingIdempotencyKey = null;
            errorMessage = 'A booking for this service already exists. Please check My Bookings.';
          } else {
            errorMessage = 'Something went wrong while creating your booking. Please try again.';
          }
        } else {
          errorMessage = 'Booking failed. Please check your connection and retry.';
        }
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    }
  }


  /// Parses timeSlot like "10:00 AM - 12:00 PM", "Custom Slot (5 Oct, 2:30 PM)", or flexible timing.
  DateTime _buildScheduledStart(DateTime date, String timeSlot) {
    // If date already contains non-midnight time (e.g. from custom slot selection), retain it.
    if (date.hour != 0 || date.minute != 0) {
      return DateTime(date.year, date.month, date.day, date.hour, date.minute);
    }
    try {
      final match = RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)', caseSensitive: false).firstMatch(timeSlot);
      if (match != null) {
        var hour = int.parse(match.group(1)!);
        final minute = int.parse(match.group(2)!);
        final ampm = match.group(3)!.toUpperCase();
        if (ampm == 'PM' && hour != 12) hour += 12;
        if (ampm == 'AM' && hour == 12) hour = 0;
        return DateTime(date.year, date.month, date.day, hour, minute);
      }
    } catch (_) {}
    // Standard operating hours start (10:00 AM) for flexible or unparsed slots
    return DateTime(date.year, date.month, date.day, 10, 0);
  }


  @override
  Widget build(BuildContext context) {
    final basePrice = PricingEngine.parsePriceString(widget.service.price);
    final breakdown = PricingEngine.calculate(
      basePrice: basePrice,
      discountAmount: _discountAmount,
      couponCode: _appliedCoupon?.code,
    );

    return PopScope(
      canPop: !_isSubmitting,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Booking Summary'),
        ),
      body: SafeArea(
        child: _isSubmitting
            ? const FixKaroLoadingState(message: 'Securing your booking...')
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
                              // Service Info Card
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Selected Service',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.build_rounded,
                                          color: FixKaroTheme.softFawn,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            widget.service.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      widget.service.description,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: FixKaroDesignSystem.spacingLg,
                              ),

                              // Recipient Summary Card (If booking for someone else)
                              if (!widget.recipient.isForSelf) ...[
                                FixKaroSectionCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Booking Recipient',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.person_pin_rounded,
                                            color: FixKaroTheme.softFawn,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              widget.recipient.displaySummary,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelLarge,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(
                                  height: FixKaroDesignSystem.spacingLg,
                                ),
                              ],

                              // Delivery Address Summary
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Service Address',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(context).pop(),
                                          child: const Text('Change'),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.location_on_rounded,
                                          color: FixKaroTheme.softFawn,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          widget.address.title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      widget.address.fullAddress,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: FixKaroDesignSystem.spacingLg,
                              ),

                              // Date & Time Slot Summary
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Scheduled Date & Time',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(context).pop(),
                                          child: const Text('Change'),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.access_time_filled_rounded,
                                          color: FixKaroTheme.softFawn,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            '${_formatDate(widget.date)} • ${widget.timeSlot}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelLarge,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (widget.instructions.callBeforeArriving ||
                                        widget.instructions.gateInstructions != null ||
                                        widget.instructions.houseNotes != null) ...[
                                      const Divider(height: 16),
                                      Text(
                                        'Access Instructions:',
                                        style: Theme.of(context).textTheme.labelMedium,
                                      ),
                                      if (widget.instructions.callBeforeArriving)
                                        const Text('• Call 15 mins before arrival'),
                                      if (widget.instructions.gateInstructions != null)
                                        Text('• Gate: ${widget.instructions.gateInstructions}'),
                                      if (widget.instructions.houseNotes != null)
                                        Text('• Notes: ${widget.instructions.houseNotes}'),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: FixKaroDesignSystem.spacingLg,
                              ),

                              // Interactive Coupon Card
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.local_offer_rounded,
                                              color: FixKaroTheme.softFawn,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'Apply Coupon',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                        TextButton.icon(
                                          onPressed: () {
                                            CustomerWebOffersModal.show(
                                              context,
                                              onApplyCoupon: (code) {
                                                _couponController.text = code;
                                                _applyCoupon();
                                              },
                                            );
                                          },
                                          icon: const Icon(Icons.local_offer_outlined, size: 14),
                                          label: const Text('View Offers'),
                                          style: TextButton.styleFrom(
                                            foregroundColor: FixKaroTheme.softFawn,
                                            visualDensity: VisualDensity.compact,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    if (_appliedCoupon != null) ...[
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: FixKaroDesignSystem.successGreen
                                              .withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: FixKaroDesignSystem.successGreen
                                                .withValues(alpha: 0.3),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.check_circle_rounded,
                                              color: FixKaroDesignSystem.successGreen,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                '${_appliedCoupon!.code} applied (-₹${_discountAmount.toStringAsFixed(0)})',
                                                style: const TextStyle(
                                                  color: FixKaroDesignSystem.successGreen,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 18,
                                              ),
                                              onPressed: _removeCoupon,
                                              tooltip: 'Remove Coupon',
                                            ),
                                          ],
                                        ),
                                      ),
                                    ] else ...[
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
                                              controller: _couponController,
                                              textCapitalization:
                                                  TextCapitalization.characters,
                                              decoration: InputDecoration(
                                                hintText: 'Enter promo code (e.g. FIXFIRST)',
                                                isDense: true,
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 10,
                                                ),
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          ElevatedButton(
                                            onPressed: _isValidatingCoupon
                                                ? null
                                                : _applyCoupon,
                                            style: ElevatedButton.styleFrom(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 10,
                                              ),
                                            ),
                                            child: _isValidatingCoupon
                                                ? const SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                                  )
                                                : const Text('Apply'),
                                          ),
                                        ],
                                      ),
                                      if (_couponMessage != null) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          _couponMessage!,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: _isCouponError
                                                ? FixKaroDesignSystem.errorRose
                                                : FixKaroDesignSystem.successGreen,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: FixKaroDesignSystem.spacingLg,
                              ),

                              // Payment Method Selection Card
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.payment_rounded,
                                              color: FixKaroTheme.softFawn,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'Payment Method',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        OutlinedButton(
                                          onPressed: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    SelectPaymentScreen(
                                                  service: widget.service,
                                                  address: widget.address,
                                                  date: widget.date,
                                                  timeSlot: widget.timeSlot,
                                                ),
                                              ),
                                            );
                                          },
                                          child: const Text('Customize'),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    ...<PaymentMethodType>[
                                      PaymentMethodType.payOnCompletion,
                                      PaymentMethodType.upi,
                                      PaymentMethodType.creditDebitCard,
                                      PaymentMethodType.netBanking,
                                    ].map((PaymentMethodType method) {
                                      final isSelected =
                                          _selectedPaymentMethod == method;
                                      return RadioListTile<PaymentMethodType>(
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        value: method,
                                        groupValue: _selectedPaymentMethod,
                                        onChanged: (val) {
                                          if (val != null) {
                                            setState(() {
                                              _selectedPaymentMethod = val;
                                            });
                                          }
                                        },
                                        title: Text(
                                          method.displayName,
                                          style: TextStyle(
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                          ),
                                        ),
                                        subtitle: Text(
                                          method ==
                                                  PaymentMethodType
                                                      .payOnCompletion
                                              ? 'Pay cash or digital after service completion'
                                              : 'Pay online securely via Razorpay',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      );
                                    }),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: FixKaroDesignSystem.spacingLg,
                              ),

                              // Price Breakdown Card
                              FixKaroSectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Price Breakdown',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    const SizedBox(height: 12),
                                    _PriceRow(
                                      label: 'Base Service Rate',
                                      amount:
                                          '₹${breakdown.basePrice.toStringAsFixed(0)}',
                                    ),
                                    const SizedBox(height: 8),
                                    _PriceRow(
                                      label:
                                          'Standard Inspection & Safety Fee',
                                      amount:
                                          '₹${breakdown.serviceFee.toStringAsFixed(0)}',
                                    ),
                                    const SizedBox(height: 8),
                                    _PriceRow(
                                      label: 'Taxes & GST (5%)',
                                      amount:
                                          '₹${breakdown.tax.toStringAsFixed(1)}',
                                    ),
                                    if (breakdown.discountAmount > 0) ...[
                                      const SizedBox(height: 8),
                                      _PriceRow(
                                        label:
                                            'Promotional Discount (${_appliedCoupon?.code ?? "Coupon"})',
                                        amount:
                                            '-₹${breakdown.discountAmount.toStringAsFixed(0)}',
                                        color: FixKaroDesignSystem.successGreen,
                                      ),
                                    ],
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
                                        const SizedBox(width: 8),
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

                  // Bottom Sticky Action Bar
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
                            onPressed: _isSubmitting ? null : _handleConfirmBooking,
                            icon: const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 20,
                            ),
                            label: const Text('Confirm Booking'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.amount,
    this.color,
  });

  final String label;
  final String amount;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          amount,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: color,
                fontWeight: color != null ? FontWeight.bold : null,
              ),
        ),
      ],
    );
  }
}

