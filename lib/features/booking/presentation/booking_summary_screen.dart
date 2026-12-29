import 'package:fixkaro_app/features/booking/presentation/help_cards.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'dart:async';
import '../../../core/network/user_message.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';


import '../../../core/network/api_client.dart';
import '../../../core/design_system/fixkaro_design_system.dart';

import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../home/data/home_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../data/booking_repository.dart';
import '../data/coupon_repository.dart';
import '../data/payment_repository.dart';
import '../domain/booking_model.dart';
import '../domain/coupon_model.dart';
import '../domain/payment_model.dart';
import '../domain/pricing_engine.dart';
import 'booking_confirmation_screen.dart';
import '../../customer_web/presentation/views/customer_web_offers_modal.dart';

import '../../profile/data/notification_repository.dart';
import '../../profile/presentation/customer_auth_gate.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';
import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';

/// What the customer is told when a booking request fails.
String bookingFailureMessage(ApiException e) {
  // Before "try again": the booking may already be made
  if (e.outcomeUnknown) return userMessage(e);
  if (e.statusCode == 401) return tr('booking_summary.session_expired');
  if (e.statusCode == 0) return tr('booking_summary.no_connection');
  if (e.statusCode == 400 || e.statusCode == 409) return userMessage(e);
  // 403 is a blocked account and 503 a paused feature: the code says which
  return userMessage(e, fallbackKey: 'booking_summary.create_failed');
}

class BookingSummaryScreen extends StatefulWidget {
  const BookingSummaryScreen({
    super.key,
    required this.service,
    this.quantity = 1,
    required this.address,
    required this.date,
    required this.timeSlot,
    this.recipient = const BookingRecipient(),
    this.instructions = const SpecialInstructions(),
  });

  final PopularService service;
  final int quantity;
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
        _couponMessage = tr('booking_summary.coupon_code_needed');
        _isCouponError = true;
      });
      return;
    }

    setState(() {
      _isValidatingCoupon = true;
      _couponMessage = null;
    });

    final cleanCode = code.toUpperCase();
    final subtotal = PricingEngine.parsePriceString(widget.service.price) * widget.quantity;
    final result = await CouponRepository.instance.validateCoupon(cleanCode, subtotal);
    if (!mounted) return;

    setState(() {
      _isValidatingCoupon = false;
      if (result.isValid) {
        _appliedCoupon = result.coupon ?? CouponModel(
          code: cleanCode,
          title: cleanCode,
          description: tr('booking_summary.discount_applied'),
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
    await _loadQuote();
  }

  void _removeCoupon() {
    setState(() {
      _couponController.clear();
      _appliedCoupon = null;
      _discountAmount = 0.0;
      _couponMessage = null;
      _isCouponError = false;
    });
    _loadQuote();
  }

  @override
  void initState() {
    super.initState();
    // Auth is enforced in _handleConfirmBooking when the user taps Confirm.
    _loadQuote();
  }

  /// The server's price for this booking; null until it has answered.
  BookingQuote? _quote;
  String? _quoteError;
  bool _isExpress = false;

  /// Created but not yet paid for: a retry must pay for this one, not book again.
  Map<String, dynamic>? _unpaidBooking;

  /// The choices [_unpaidBooking] was made with. Changing any of them needs a new booking.
  String? _unpaidChoices;
  String get _choices =>
      '${_appliedCoupon?.code}|$_isExpress|${_selectedPaymentMethod == PaymentMethodType.payOnCompletion}';

  /// Counts quote requests, so a late answer to an old one is ignored.
  int _quoteRequests = 0;
  bool _isQuoteStale = true;

  Future<bool> _loadQuote() async {
    if (widget.address.id.isEmpty || !ProfileRepository.instance.isLoggedInNotifier.value) return false;
    final request = ++_quoteRequests;
    _isQuoteStale = true;
    try {
      final quote = await _repository.fetchBookingQuoteFromApi(
        items: [
          {'serviceId': widget.service.id, 'quantity': widget.quantity},
        ],
        addressId: widget.address.id,
        couponCode: _appliedCoupon?.code,
        isExpress: _isExpress,
      );
      if (request != _quoteRequests) return false;
      if (mounted) {
        setState(() {
          _isQuoteStale = false;
          _quote = quote;
          _quoteError = null;
        });
      }
      return true;
    } catch (e) {
      debugPrint('BookingSummaryScreen: quote failed: $e');
      if (request != _quoteRequests) return false;
      if (mounted) {
        setState(() => _quote = null);
        _quoteError = userMessage(e, fallbackKey: 'booking_summary.could_not_get_the_price');
      }
      return false;
    }
  }

  /// The server's price, or an estimate by the same formula until it is known.
  PriceBreakdown get _breakdown =>
      _quote?.toBreakdown(couponCode: _appliedCoupon?.code) ??
      PricingEngine.calculate(
        basePrice: PricingEngine.parsePriceString(widget.service.price) * widget.quantity,
        discountAmount: _discountAmount,
        couponCode: _appliedCoupon?.code,
      );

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
    var idempotencyKey = _bookingIdempotencyKey!;

    setState(() => _isSubmitting = true);

    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      final shown = _breakdown.totalAmount;
      // (an address with no server ID gets its own message below)
      if (widget.address.id.isNotEmpty && (_quote == null || _isQuoteStale)) {
        final answered = await _loadQuote();
        if (!mounted) return;
        if (!answered || (_breakdown.totalAmount - shown).abs() >= 0.5) {
          setState(() => _isSubmitting = false);
          if (answered) {
            scaffoldMessenger.showSnackBar(
              SnackBar(content: Text(tr('booking_summary.the_final_price_is_please', {'totalAmount': _breakdown.totalAmount.toStringAsFixed(2)}))),
            );
          }
          return;
        }
      }
      final breakdown = _breakdown;
      final items = [
        {'serviceId': widget.service.id, 'quantity': widget.quantity},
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
            SnackBar(
              content: Text(
                tr('booking_summary.your_address_could_not_be'),
              ),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 5),
            ),
          );
        }
        return;
      }

      final scheduledStart = _buildScheduledStart(widget.date, widget.timeSlot);

      if (_unpaidBooking != null && _unpaidChoices != _choices) {
        final old = _unpaidBooking!['data'] as Map<String, dynamic>? ?? _unpaidBooking!;
        await _repository.cancelBookingOnBackend('${old['id']}', reason: 'Customer changed the booking before paying');
        _unpaidBooking = null;
        _bookingIdempotencyKey = idempotencyKey = _generateIdempotencyKey();
      }

      // A booking kept from a failed payment may have been cancelled since: never pay for it again
      final kept = _unpaidBooking;
      if (kept != null) {
        final keptData = kept['data'] as Map<String, dynamic>? ?? kept;
        await _repository.ensureNotCancelled('${keptData['id']}');
      }
      final responseMap = _unpaidBooking ?? await _repository.createBookingFromApi(
        items: items,
        addressId: addressId,
        scheduledStartTime: scheduledStart,
        couponCode: _appliedCoupon?.code,
        paymentMethod: _selectedPaymentMethod.displayName,
        isExpress: _isExpress,
        notes: bookingNotes(widget.recipient, widget.instructions, landmark: widget.address.landmark),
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
          _unpaidBooking = responseMap;
          _unpaidChoices = _choices;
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
                content: Text(paymentResult.message ?? tr('booking_summary.payment_failed_retry')),
                duration: const Duration(seconds: 10),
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
            content: Text(userMessage(e)),
          ),
        );
      }
    } catch (e) {
      // The earlier attempt's booking is cancelled or failed: say so; the next tap makes a new one
      if (e is ApiException && e.code == BookingRepository.replayClosedCode) {
        _bookingIdempotencyKey = null;
        _unpaidBooking = null;
        if (mounted) {
          setState(() => _isSubmitting = false);
          scaffoldMessenger.showSnackBar(SnackBar(
            key: const Key('booking_replay_closed'),
            content: Text(userMessage(e)),
          ));
        }
        return;
      }
      // In dev bypass mode, also fall back locally when the backend is unreachable,
      // so the full booking flow can be exercised without a running server.
      final errStr = e.toString();
      final isNetworkUnreachable = errStr.contains('NETWORK_ERROR') ||
          errStr.contains('NO_INTERNET') ||
          errStr.contains('Failed to fetch') ||
          errStr.contains('Connection refused') ||
          errStr.contains('NETWORK_TIMEOUT');
      // Local fake bookings only when a developer asks for them (--dart-define=DEV_LOCAL_BOOKINGS=true):
      // a debug APK on a pilot phone must never show "Booking Confirmed!" for a booking the server never got
      final isDevBypass = kDebugMode &&
          const bool.fromEnvironment('DEV_LOCAL_BOOKINGS') &&
          isNetworkUnreachable;

      // Debug builds with no server only; tests and release see the real error (TG-22)
      if (!kReleaseMode && isDevBypass) {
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
            SnackBar(
              content: Text(
                  tr('booking_summary.dev_mode_booking_saved_locally')),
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
          // A key is dropped only on a definite refusal (400 bad request, 401 signed out, 403 blocked,
          // 409 already handled); with no clear answer it is kept, so a retry cannot book twice
          if (!e.outcomeUnknown && const [400, 401, 403, 409].contains(e.statusCode)) _bookingIdempotencyKey = null;
          errorMessage = bookingFailureMessage(e);
        } else {
          errorMessage = tr('booking_summary.booking_failed');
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
      final match = RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)?', caseSensitive: false).firstMatch(timeSlot);
      if (match != null) {
        var hour = int.parse(match.group(1)!);
        final minute = int.parse(match.group(2)!);
        final ampm = match.group(3)?.toUpperCase();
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
    final breakdown = _breakdown;

    return PopScope(
      canPop: !_isSubmitting,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('booking_summary.booking_summary')),
          actions: const [HelpAction()],
        ),
      body: SafeArea(
        child: _isSubmitting
            ? FixKaroLoadingState(message: tr('booking_summary.securing_your_booking'))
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
                                      tr('booking_summary.selected_service'),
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
                                    // Only what the catalog lists for this service
                                    if (widget.service.inclusions.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(tr('booking_summary.whats_included'), key: const Key('summary_included'), style: Theme.of(context).textTheme.labelLarge),
                                      for (final item in widget.service.inclusions) Text('• $item'),
                                    ],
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
                                        tr('booking_summary.booking_recipient'),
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
                                            tr('booking_summary.service_address'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(context).pop(),
                                          child: Text(tr('booking_summary.change')),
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
                                            tr('booking_summary.scheduled_date_time'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(context).pop(),
                                          child: Text(tr('booking_summary.change')),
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
                                            tr('booking_summary.fmt_date_timeslot', {'date': _formatDate(widget.date), 'timeSlot': timeSlotLabel(widget.timeSlot)}),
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
                                        tr('booking_summary.access_instructions'),
                                        style: Theme.of(context).textTheme.labelMedium,
                                      ),
                                      if (widget.instructions.callBeforeArriving)
                                        Text(tr('booking_summary.message_before_arriving')),
                                      if (widget.instructions.gateInstructions != null)
                                        Text(tr('booking_summary.gate', {'gateInstructions': widget.instructions.gateInstructions})),
                                      if (widget.instructions.houseNotes != null)
                                        Text(tr('booking_summary.notes', {'houseNotes': widget.instructions.houseNotes})),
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
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.local_offer_rounded,
                                              color: FixKaroTheme.softFawn,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              tr('booking_summary.apply_coupon'),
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
                                          label: Text(tr('booking_summary.view_offers')),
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
                                                tr('booking_summary.applied', {'code': _appliedCoupon!.code, '_discountAmount': _discountAmount.toStringAsFixed(0)}),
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
                                              tooltip: tr('booking_summary.remove_coupon'),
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
                                                hintText: tr('booking_summary.enter_promo_code'),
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
                                                : Text(tr('booking_summary.apply')),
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
                                        Expanded(child: Row(
                                          children: [
                                            const Icon(
                                              Icons.payment_rounded,
                                              color: FixKaroTheme.softFawn,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(child: Text(
                                              tr('booking_summary.payment_method'),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            )),
                                          ],
                                        )),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    ...<PaymentMethodType>[
                                      PaymentMethodType.payOnCompletion,
                                      if (FeatureFlagService.instance.offerOnlinePayment) ...[
                                        PaymentMethodType.upi,
                                        PaymentMethodType.creditDebitCard,
                                        PaymentMethodType.netBanking,
                                      ],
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
                                          method.label,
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
                                              ? tr(FeatureFlagService.instance.offerOnlinePayment
                                                  ? 'booking_summary.pay_after_desc'
                                                  : 'booking_summary.pay_cash_after')
                                              : tr('booking_summary.pay_online_desc'),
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
                                      tr('booking_summary.price_breakdown'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    if (_quoteError != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Text(
                                          _quoteError!,
                                          style: const TextStyle(color: FixKaroDesignSystem.errorRose),
                                        ),
                                      ),
                                    if (_quote?.isExpressSupported ?? false)
                                      SwitchListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(tr('booking_summary.express_priority')),
                                        subtitle: Text(tr('booking_summary.faster_dispatch_for_an_extra')),
                                        value: _isExpress,
                                        onChanged: (on) {
                                          setState(() => _isExpress = on);
                                          _loadQuote();
                                        },
                                      ),
                                    const SizedBox(height: 12),
                                    if (breakdown.expressFee > 0) ...[
                                      _PriceRow(
                                        label: tr('booking_summary.express_fee'),
                                        amount: '₹${breakdown.expressFee.toStringAsFixed(2)}',
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    _PriceRow(
                                      label: tr('booking_summary.base_service_rate'),
                                      amount:
                                          '₹${breakdown.basePrice.toStringAsFixed(0)}',
                                    ),
                                    const SizedBox(height: 8),
                                    _PriceRow(
                                      label: tr('booking_summary.taxes_gst'),
                                      amount:
                                          '₹${breakdown.tax.toStringAsFixed(2)}',
                                    ),
                                    if (breakdown.discountAmount > 0) ...[
                                      const SizedBox(height: 8),
                                      _PriceRow(
                                        label:
                                            tr('booking_summary.promotional_discount', {'code': _appliedCoupon?.code ?? tr('booking_summary.coupon_fallback')}),
                                        amount:
                                            '-₹${breakdown.discountAmount.toStringAsFixed(0)}',
                                        color: FixKaroDesignSystem.successGreen,
                                      ),
                                    ],
                                    const Divider(height: 24),
                                    const LateFeeNotice(),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            tr('booking_summary.total_amount_payable'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          tr('booking_summary.fmt_amount_totalamount', {'totalAmount': breakdown.totalAmount.toStringAsFixed(2)}),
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
                            label: Text(tr('booking_summary.confirm_booking')),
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

