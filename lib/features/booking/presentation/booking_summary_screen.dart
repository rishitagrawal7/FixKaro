import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../home/data/home_repository.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import '../domain/pricing_engine.dart';
import 'booking_confirmation_screen.dart';
import 'select_payment_screen.dart';

import '../../profile/data/notification_repository.dart';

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
  bool _isSubmitting = false;
  late final String _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _idempotencyKey =
        'idemp-${widget.service.id}-${widget.address.id}-${widget.date.millisecondsSinceEpoch}-${widget.timeSlot.replaceAll(' ', '')}';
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

    setState(() {
      _isSubmitting = true;
    });

    try {
      await Future.delayed(const Duration(milliseconds: 600));

      final newBooking = _repository.createBooking(
        service: widget.service,
        address: widget.address,
        date: widget.date,
        timeSlot: widget.timeSlot,
        recipient: widget.recipient,
        instructions: widget.instructions,
        idempotencyKey: _idempotencyKey,
      );

      // Event-driven notification
      NotificationRepository.instance.emitEvent(
        BookingCreatedEvent(newBooking.id, widget.service.name),
      );

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => BookingConfirmationScreen(booking: newBooking),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to confirm booking. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final basePrice = PricingEngine.parsePriceString(widget.service.price);
    final breakdown = PricingEngine.calculate(basePrice: basePrice);

    return Scaffold(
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

                              // Coupons & Payment Method Option Card
                              FixKaroSectionCard(
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.local_offer_rounded,
                                      color: FixKaroTheme.softFawn,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Payment Method & Coupons',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelLarge,
                                          ),
                                          Text(
                                            'Pay on Completion (Default) • Apply promo codes',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium,
                                          ),
                                        ],
                                      ),
                                    ),
                                    OutlinedButton(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => SelectPaymentScreen(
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
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.amount,
  });

  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        const SizedBox(width: 8),
        Text(amount, style: Theme.of(context).textTheme.labelLarge),
      ],
    );
  }
}

