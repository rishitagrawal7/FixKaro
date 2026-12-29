import 'dart:async';
import '../../../core/network/user_message.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/services/analytics_service.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/data/payment_repository.dart';
import '../../booking/domain/booking_model.dart';
import '../../booking/domain/payment_model.dart';
import '../../booking/domain/pricing_engine.dart';
import '../../booking/presentation/booking_confirmation_screen.dart';
import '../../profile/presentation/customer_auth_gate.dart';
import '../data/cart_repository.dart';
import '../domain/cart_item.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';
import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';

/// The start of "09:00 AM - 11:00 AM" or "Custom Slot (3:30 PM)". Never a made-up time.
@visibleForTesting
DateTime scheduledStartFor(DateTime date, String timeSlot) {
  final match = RegExp(r'(\d{1,2}):(\d{2})\s*([AaPp][Mm])?').firstMatch(timeSlot);
  if (match == null) throw FormatException('No time in slot', timeSlot);
  var hour = int.parse(match.group(1)!);
  final ampm = match.group(3)?.toUpperCase();
  if (ampm == 'PM' && hour != 12) hour += 12;
  if (ampm == 'AM' && hour == 12) hour = 0;
  return DateTime(date.year, date.month, date.day, hour, int.parse(match.group(2)!));
}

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
    this.initialQuote,
    this.initialIsServiceable = true,
  });

  final BookingQuote? initialQuote;
  final bool initialIsServiceable;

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
  /// Same checkout (items, address, slot, coupon, payment method) = same key until it succeeds (PJ-17)
  String get _idempotencyKey => _cartRepository.checkoutKeyFor([
        for (final ci in widget.cartItems) '${ci.service.id}x${ci.quantity}',
        widget.address.id,
        scheduledStartFor(widget.date, widget.timeSlot).toIso8601String(),
        widget.couponCode ?? '',
        _selectedPaymentMethod.name,
      ].join(';'));

  BookingQuote? _serverQuote;
  String? _quoteError;
  bool _isServiceable = true;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.logCheckoutStart();
    _selectedPaymentMethod = widget.paymentMethod;
    if (!widget.initialIsServiceable) {
      _isServiceable = false;
      _quoteError = tr('review_order.pin_not_serviceable', {'pincode': widget.address.pincode});
    } else if (widget.initialQuote != null) {
      _serverQuote = widget.initialQuote;
      _isServiceable = true;
    } else {
      _fetchQuote();
    }
  }

  Future<void> _fetchQuote() async {
    setState(() {
      _quoteError = null;
    });
    try {
      final items = widget.cartItems
          .map((ci) => {
                'serviceId': ci.service.id,
                'quantity': ci.quantity,
              })
          .toList();
      final quote = await _bookingRepository.fetchBookingQuoteFromApi(
        items: items,
        addressId: widget.address.id,
        couponCode: widget.couponCode,
      );
      if (mounted) {
        setState(() {
          _serverQuote = quote;
          _isServiceable = true;
        });
      }
    } catch (e) {
      final msg = e.toString();
      final notServiceable = msg.contains('not serviceable') ||
          msg.contains('AREA_NOT_SERVICEABLE') ||
          msg.contains('not currently serviceable');
      if (mounted) {
        setState(() {
          _isServiceable = !notServiceable;
          _quoteError = notServiceable
              ? tr('review_order.address_not_serviceable', {'pincode': widget.address.pincode})
              : (userMessage(e, fallbackKey: 'review_order.unable_to_load_pricing_please'));
        });
      }
    }
  }

  Future<void> _confirmAndBook() async {
    if (_isSubmitting) return;

    final authed = await ensureCustomerAuthenticated(context);
    if (!authed || !mounted) return;

    setState(() {
      _isSubmitting = true;
      _submissionError = null;
    });

    try {
      final quote = _serverQuote;
      final totalAmount = quote != null ? quote.totalRupees : widget.cartItems.fold(0.0, (sum, item) => sum + item.itemTotal);

      final initialPaymentStatus = 'Pending';

      final scheduledStart = scheduledStartFor(widget.date, widget.timeSlot);
      final items = widget.cartItems
          .map((ci) => {
                'serviceId': ci.service.id,
                'name': ci.service.name,
                'quantity': ci.quantity,
              })
          .toList();

      String bookingId = '';

      try {
        final responseMap = await _bookingRepository.createBookingFromApi(
          items: items,
          addressId: widget.address.id,
          scheduledStartTime: scheduledStart,
          couponCode: widget.couponCode,
          paymentMethod: _selectedPaymentMethod.displayName,
          notes: [
            bookingNotes(widget.recipient, widget.instructions, landmark: widget.address.landmark),
            for (final item in widget.cartItems)
              if (item.customNote?.isNotEmpty ?? false) '${item.service.name}: ${item.customNote}',
          ].where((note) => note.isNotEmpty).join('\n').characters.take(1000).toString(),
          idempotencyKey: _idempotencyKey,
        ).timeout(
          const Duration(seconds: 20),
          onTimeout: () => throw TimeoutException('Booking timed out. Please retry.'),
        );
        final data = (responseMap.containsKey('data') &&
                responseMap['data'] is Map<String, dynamic>)
            ? (responseMap['data'] as Map<String, dynamic>)
            : responseMap;
        bookingId = data['id'] as String? ?? '';
      } catch (apiError) {
        // The earlier attempt's booking is cancelled or failed: say so, and the next tap makes a new one
        if (apiError is ApiException && apiError.code == BookingRepository.replayClosedCode) {
          _cartRepository.clearCheckoutKey();
          if (mounted) {
            setState(() {
              _isSubmitting = false;
              _submissionError = userMessage(apiError);
            });
          }
          return;
        }
        final errStr = apiError.toString();
        final isNetworkUnreachable = errStr.contains('NETWORK_ERROR') ||
            errStr.contains('NO_INTERNET') ||
            errStr.contains('Failed to fetch') ||
            errStr.contains('Connection refused') ||
            errStr.contains('NETWORK_TIMEOUT') ||
            (apiError is ApiException && (apiError.statusCode == 0 || apiError.statusCode >= 500 || apiError.statusCode == 404 || apiError.statusCode == 400));
        // Local fake bookings only when a developer asks for them (--dart-define=DEV_LOCAL_BOOKINGS=true):
        // a debug APK on a pilot phone must never show "Booking Confirmed!" for a booking the server never got
        final isDevBypass = kDebugMode &&
            const bool.fromEnvironment('DEV_LOCAL_BOOKINGS') &&
            isNetworkUnreachable;

        // Debug builds with no server only; tests and release see the real error (TG-22)
        if (isDevBypass) {
          final localBooking = _bookingRepository.createCartBooking(
            cartItems: widget.cartItems,
            address: widget.address,
            date: widget.date,
            timeSlot: widget.timeSlot,
            recipient: widget.recipient,
            instructions: widget.instructions,
            couponCode: widget.couponCode,
            discountAmount: widget.discountAmount,
            paymentMethod: _selectedPaymentMethod.displayName,
            paymentStatus: initialPaymentStatus,
            idempotencyKey: _idempotencyKey,
          );
          bookingId = localBooking.id;
        } else if (apiError is ApiException) {
          if (mounted) {
            setState(() {
              _isSubmitting = false;
              _submissionError = userMessage(apiError);
            });
          }
          return;
        } else {
          rethrow;
        }
      }

      if (bookingId.isEmpty) throw Exception('The server did not return a booking.');

      if (bookingId.isNotEmpty) {
        AnalyticsService.instance.logBookingCreated(bookingId);
      }

      // Process payment through PaymentRepository (parity with Direct Book)
      final paymentResult = await PaymentRepository.instance.processPayment(
        bookingId: bookingId,
        method: _selectedPaymentMethod,
        amount: totalAmount,
      );

      if (!paymentResult.isSuccess) {
        _bookingRepository.updatePaymentStatus(
          bookingId,
          paymentStatus: 'Payment Failed',
          paymentMethod: _selectedPaymentMethod.displayName,
        );
        if (mounted) {
          setState(() {
            _isSubmitting = false;
            _submissionError = paymentResult.message ?? tr('review_order.verify_failed');
          });
        }
        return;
      }

      _bookingRepository.updatePaymentStatus(
        bookingId,
        paymentStatus: _selectedPaymentMethod == PaymentMethodType.payOnCompletion
            ? 'Pending'
            : 'Paid Online',
        paymentMethod: _selectedPaymentMethod.displayName,
      );

      final confirmedBooking = _bookingRepository.bookingsNotifier.value.firstWhere(
        (b) => b.id == bookingId,
        orElse: () => _bookingRepository.bookingsNotifier.value.first,
      );

      // Clear customer cart after booking confirmation
      _cartRepository.clearCart();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => BookingConfirmationScreen(booking: confirmedBooking),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submissionError = e is ApiException
              ? userMessage(e)
              : (e is TimeoutException
                  ? (userMessage(e))
                  : tr('review_order.order_failed'));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final quote = _serverQuote;
    final fallbackPricing = PricingEngine.calculate(
      basePrice: widget.cartItems.fold(0.0, (sum, item) => sum + item.itemTotal),
      discountAmount: widget.discountAmount,
      couponCode: widget.couponCode,
    );
    final displayedSubtotal = quote?.subtotalRupees ?? fallbackPricing.basePrice;
    final displayedTax = quote?.taxRupees ?? fallbackPricing.tax;
    final displayedTotal = quote?.totalRupees ?? fallbackPricing.totalAmount;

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
        title: Text(tr('review_order.review_order')),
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
                                      tr('review_order.final_order_review'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            color: FixKaroDesignSystem.successGreen,
                                          ),
                                    ),
                                    Text(
                                      tr('review_order.please_double_check_all_details'),
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingMd),

                        if (!_isServiceable) ...[
                          const SizedBox(height: FixKaroDesignSystem.spacingMd),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                              border: Border.all(
                                color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.location_off_rounded,
                                  color: FixKaroDesignSystem.errorRose,
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _quoteError ?? tr('review_order.pin_not_serviceable', {'pincode': widget.address.pincode}),
                                    style: const TextStyle(
                                      color: FixKaroDesignSystem.errorRose,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_isServiceable && _quoteError != null) ...[
                          Text(_quoteError!, style: const TextStyle(color: FixKaroDesignSystem.errorRose)),
                          TextButton.icon(
                            key: const Key('quote_retry'),
                            onPressed: _fetchQuote,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(tr('retry')),
                          ),
                        ],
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
                                tr('review_order.services_summary', {'cartItems': widget.cartItems.length}),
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
                                              tr('review_order.qty', {'quantity': item.quantity}),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium,
                                            ),
                                            if (item.customNote != null &&
                                                item.customNote!.isNotEmpty)
                                              Text(
                                                tr('review_order.note', {'customNote': item.customNote}),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        tr('review_order.fmt_amount_itemtotal', {'itemTotal': item.itemTotal.toStringAsFixed(2)}),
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
                                tr('review_order.fulfillment_address'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 10),
                              // Clean address card
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: FixKaroDesignSystem.softSand,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: FixKaroDesignSystem.cardBorder,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.location_on_rounded,
                                            size: 16, color: FixKaroTheme.softFawn),
                                        const SizedBox(width: 6),
                                        Text(
                                          widget.address.title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.bold),
                                        ),
                                        if (widget.address.isDefault) ...[ 
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: FixKaroTheme.softFawn
                                                  .withValues(alpha: 0.2),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              tr('review_order.default'),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: FixKaroTheme.softFawn,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    if (widget.address.houseFlatNumber != null &&
                                        widget.address.houseFlatNumber!.isNotEmpty)
                                      Text(widget.address.houseFlatNumber!,
                                          style:
                                              Theme.of(context).textTheme.bodyMedium),
                                    if (widget.address.buildingSociety != null &&
                                        widget.address.buildingSociety!.isNotEmpty)
                                      Text(widget.address.buildingSociety!,
                                          style:
                                              Theme.of(context).textTheme.bodyMedium),
                                    if (widget.address.street.isNotEmpty)
                                      Text(widget.address.street,
                                          style:
                                              Theme.of(context).textTheme.bodyMedium),
                                    if (widget.address.area.isNotEmpty)
                                      Text(widget.address.area,
                                          style:
                                              Theme.of(context).textTheme.bodySmall),
                                    Text(
                                      [
                                        widget.address.city,
                                        if (widget.address.state != null &&
                                            widget.address.state!.isNotEmpty)
                                          widget.address.state!,
                                        '- ${widget.address.pincode}',
                                      ].join(', '),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: FixKaroTheme.mutedText),
                                    ),
                                    if (widget.address.landmark != null &&
                                        widget.address.landmark!.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          tr('review_order.landmark', {'landmark': widget.address.landmark}),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                  color: FixKaroTheme.mutedText),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const Divider(height: 20),
                              Row(
                                children: [
                                  const Icon(Icons.person_outline_rounded,
                                      size: 18, color: FixKaroTheme.softFawn),
                                  const SizedBox(width: 8),
                                  Text(
                                    tr('review_order.recipient'),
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
                                    tr('review_order.schedule'),
                                    style: Theme.of(context).textTheme.labelLarge,
                                  ),
                                  const SizedBox(width: 6),
                                   Expanded(
                                     child: Text(
                                     tr('review_order.fmt_formatteddate_timeslot', {'formattedDate': formattedDate, 'timeSlot': timeSlotLabel(widget.timeSlot)}),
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
                                    tr('review_order.instructions', {'gateInstructions': widget.instructions.gateInstructions ?? '', 'houseNotes': widget.instructions.houseNotes ?? ''}),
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
                                  tr('review_order.multi_service_dispatch_specialized_professionals'),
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
                                tr('review_order.payment_bill_details'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      tr('review_order.item_subtotal'),
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                  Text(
                                    tr('review_order.fmt_amount_displayedsubtotal', {'displayedSubtotal': displayedSubtotal.toStringAsFixed(2)}),
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      tr('review_order.taxes_gst'),
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                  Text(
                                    tr('review_order.fmt_amount_displayedtax', {'displayedTax': displayedTax.toStringAsFixed(2)}),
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
                                        tr('review_order.coupon_discount'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: FixKaroDesignSystem.successGreen,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      tr('review_order.fmt_amount_discountamount', {'discountAmount': widget.discountAmount.toStringAsFixed(2)}),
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
                              const LateFeeNotice(),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      tr('review_order.total_payable'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    tr('review_order.fmt_amount_displayedtotal', {'displayedTotal': displayedTotal.toStringAsFixed(2)}),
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
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                                decoration: BoxDecoration(
                                  color: FixKaroDesignSystem.cardSurface,
                                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                                  border: Border.all(
                                    color: FixKaroDesignSystem.cardBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      _selectedPaymentMethod == PaymentMethodType.payOnCompletion
                                          ? Icons.payments_outlined
                                          : (_selectedPaymentMethod == PaymentMethodType.upi
                                              ? Icons.qr_code_2_rounded
                                              : Icons.credit_card_rounded),
                                      color: FixKaroDesignSystem.mutedBrown,
                                      size: 24,
                                    ),
                                    const SizedBox(width: FixKaroDesignSystem.spacingMd),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            tr('review_order.payment_method'),
                                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                  color: FixKaroDesignSystem.mutedBrown,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _selectedPaymentMethod.label,
                                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                                  color: FixKaroDesignSystem.carbonBlack,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: FixKaroDesignSystem.softFawn.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                                      ),
                                      child: Text(
                                        _selectedPaymentMethod == PaymentMethodType.payOnCompletion ? tr('review_order.pay_later') : tr('review_order.online'),
                                        style: const TextStyle(
                                          color: FixKaroDesignSystem.carbonBlack,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
                      onPressed: (_isSubmitting || !_isServiceable || _serverQuote == null) ? null : _confirmAndBook,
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
                            ? tr('review_order.creating')
                            : (!_isServiceable ? tr('review_order.area_not_serviceable') : tr('review_order.confirm_book_total', {'total': displayedTotal.toStringAsFixed(2)})),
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
