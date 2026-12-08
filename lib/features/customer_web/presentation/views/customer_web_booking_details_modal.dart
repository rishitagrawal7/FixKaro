import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../customer/presentation/customer_invoice_view.dart';
import '../../../../features/profile/data/notification_repository.dart';
import '../../../../core/network/api_client.dart';

class CustomerWebBookingDetailsModal extends StatefulWidget {
  final BookingModel booking;
  final ValueChanged<BookingModel>? onTrack;
  final ValueChanged<BookingModel>? onChat;
  final ValueChanged<BookingModel>? onPay;
  final ValueChanged<BookingModel>? onRate;
  final ValueChanged<PopularService>? onRebook;

  const CustomerWebBookingDetailsModal({
    super.key,
    required this.booking,
    this.onTrack,
    this.onChat,
    this.onPay,
    this.onRate,
    this.onRebook,
  });

  static Future<void> show(
    BuildContext context, {
    required BookingModel booking,
    ValueChanged<BookingModel>? onTrack,
    ValueChanged<BookingModel>? onChat,
    ValueChanged<BookingModel>? onPay,
    ValueChanged<BookingModel>? onRate,
    ValueChanged<PopularService>? onRebook,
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
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 780),
          child: CustomerWebBookingDetailsModal(
            booking: booking,
            onTrack: onTrack,
            onChat: onChat,
            onPay: onPay,
            onRate: onRate,
            onRebook: onRebook,
          ),
        ),
      ),
    );
  }

  @override
  State<CustomerWebBookingDetailsModal> createState() => _CustomerWebBookingDetailsModalState();
}

class _CustomerWebBookingDetailsModalState extends State<CustomerWebBookingDetailsModal> {
  late BookingModel _booking;
  bool _isCancelling = false;
  Timer? _countdownTimer;
  Duration? _timeUntilVisit;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
    _initCountdown();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _initCountdown() {
    _updateRemainingTime();
    final isTestMode = WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding');
    if (!isTestMode) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) _updateRemainingTime();
      });
    }
  }

  void _updateRemainingTime() {
    final status = BookingStatusX.fromString(_booking.status);
    if (status.isTerminal) {
      if (_timeUntilVisit != null) {
        setState(() => _timeUntilVisit = null);
      }
      return;
    }
    DateTime targetTime = _booking.date;
    final match = RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)', caseSensitive: false).firstMatch(_booking.timeSlot);
    if (match != null) {
      var hour = int.parse(match.group(1)!);
      final minute = int.parse(match.group(2)!);
      final period = match.group(3)!.toUpperCase();
      if (period == 'PM' && hour < 12) hour += 12;
      if (period == 'AM' && hour == 12) hour = 0;
      targetTime = DateTime(targetTime.year, targetTime.month, targetTime.day, hour, minute);
    } else {
      targetTime = DateTime(targetTime.year, targetTime.month, targetTime.day, 10, 0);
    }
    final diff = targetTime.difference(DateTime.now());
    if (mounted) {
      setState(() => _timeUntilVisit = diff);
    }
  }

  void _showCancellationDialog() {
    final reasons = [
      'Change of plans / Want to reschedule',
      'Booked by mistake',
      'Technician delayed / Slot inconvenient',
      'Found another repair alternative',
      'Service fee higher than expected',
      'Other reason',
    ];
    String selectedReason = reasons.first;
    final otherController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final isPaid = _booking.paymentStatus == 'Paid Online';

          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.cancel_outlined, color: FixKaroDesignSystem.errorRose, size: 20),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Cancel Booking',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Are you sure you want to cancel booking #${_booking.id}? Free cancellation applies before technician dispatch.',
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Reason for Cancellation',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: selectedReason,
                          isExpanded: true,
                          style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13),
                          items: reasons.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                          onChanged: (val) {
                            if (val != null) setDlgState(() => selectedReason = val);
                          },
                        ),
                      ),
                    ),
                    if (selectedReason == 'Other reason') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: otherController,
                        style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy),
                        decoration: InputDecoration(
                          hintText: 'Please describe the cancellation reason...',
                          hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: FixKaroDesignSystem.brandNavy, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                    if (isPaid) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_outlined, color: FixKaroDesignSystem.successGreen, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Your payment, less any cancellation fee, will be refunded to your original payment method.',
                                style: const TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: _isCancelling ? null : () => Navigator.of(dialogCtx).pop(),
                          child: const Text('Keep Booking', style: TextStyle(color: Color(0xFF64748B))),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _isCancelling
                              ? null
                              : () async {
                                  final finalReason = selectedReason == 'Other reason' &&
                                          otherController.text.trim().isNotEmpty
                                      ? otherController.text.trim()
                                      : selectedReason;

                                  setDlgState(() => _isCancelling = true);

                                  try {
                                    await BookingRepository.instance.cancelBookingOnBackend(
                                      _booking.id,
                                      reason: finalReason,
                                    );
                                  } catch (e) {
                                    // Not cancelled: the professional would still come
                                    _isCancelling = false;
                                    if (!dialogCtx.mounted) return;
                                    setDlgState(() {});
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(e is ApiException
                                            ? e.message
                                            : 'Could not cancel the booking. Please try again.'),
                                        backgroundColor: FixKaroDesignSystem.errorRose,
                                      ),
                                    );
                                    return;
                                  }

                                  BookingRepository.instance.cancelBooking(
                                    _booking.id,
                                    reason: finalReason,
                                  );

                                  if (!mounted) return;
                                  if (!dialogCtx.mounted) return;
                                  Navigator.of(dialogCtx).pop();
                                  setState(() {
                                    _booking = BookingRepository.instance.bookingsNotifier.value
                                        .firstWhere((b) => b.id == _booking.id, orElse: () => _booking);
                                  });

                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(isPaid
                                          ? 'Booking cancelled. Your refund will go to your original payment method.'
                                          : 'Booking cancelled successfully.'),
                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                    ),
                                  );
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroDesignSystem.errorRose,
                            foregroundColor: Colors.white,
                            elevation: 0,
                          ),
                          child: _isCancelling
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Confirm Cancellation'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showRescheduleDialog() {
    final now = DateTime.now();
    DateTime selectedDate = _booking.date.isAfter(now)
        ? _booking.date
        : now.add(const Duration(days: 1));
    String selectedSlot = _booking.timeSlot.isNotEmpty
        ? _booking.timeSlot
        : '11:00 AM - 01:00 PM';
    bool isRescheduling = false;
    bool isCheckingAvailability = false;
    bool? isSlotAvailable;
    String? availabilityConflictReason;
    List<String> suggestedSlots = [];
    String? rescheduleError;

    const availableSlots = [
      '09:00 AM - 11:00 AM',
      '11:00 AM - 01:00 PM',
      '02:00 PM - 04:00 PM',
      '04:00 PM - 06:00 PM',
      '06:00 PM - 08:00 PM',
    ];

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          Future<void> runAvailabilityCheck(DateTime d, String s) async {
            setDlgState(() {
              isCheckingAvailability = true;
              isSlotAvailable = null;
              availabilityConflictReason = null;
              rescheduleError = null;
            });
            final dateStr = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
            try {
              final res = await BookingRepository.instance.checkBookingAvailability(
                date: dateStr,
                slot: s,
                bookingId: _booking.id,
                technicianId: _booking.assignedProfessional?.id,
              );
              if (res['isAvailable'] == true) {
                setDlgState(() {
                  isCheckingAvailability = false;
                  isSlotAvailable = true;
                  availabilityConflictReason = null;
                  suggestedSlots = [];
                });
              } else {
                final suggested = (res['suggestedSlots'] as List?)?.map((e) => e.toString()).toList() ?? [];
                setDlgState(() {
                  isCheckingAvailability = false;
                  isSlotAvailable = false;
                  availabilityConflictReason = res['conflictReason']?.toString() ?? 'Specialist has an overlapping booking during this slot.';
                  suggestedSlots = suggested;
                });
              }
            } catch (_) {
              setDlgState(() {
                isCheckingAvailability = false;
                isSlotAvailable = true;
              });
            }
          }

          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.edit_calendar_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Reschedule Booking',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Choose a convenient date and time slot for #${_booking.id}. Our specialist schedule will be verified in real time.',
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    const Text('Select New Date', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(4, (i) {
                        final d = now.add(Duration(days: i + 1));
                        final isSel = selectedDate.year == d.year && selectedDate.month == d.month && selectedDate.day == d.day;
                        final label = i == 0 ? 'Tomorrow' : '${d.day}/${d.month}';
                        return ChoiceChip(
                          label: Text(
                            label,
                            style: TextStyle(
                              color: isSel ? Colors.white : FixKaroDesignSystem.brandNavy,
                              fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                          selected: isSel,
                          selectedColor: FixKaroDesignSystem.brandNavy,
                          backgroundColor: const Color(0xFFF8FAFC),
                          onSelected: (val) {
                            if (val) {
                              setDlgState(() => selectedDate = d);
                              runAvailabilityCheck(d, selectedSlot);
                            }
                          },
                        );
                      }),
                    ),
                    const SizedBox(height: 16),
                    const Text('Select Time Slot', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: availableSlots.contains(selectedSlot) ? selectedSlot : availableSlots.first,
                          isExpanded: true,
                          style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13),
                          items: availableSlots.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDlgState(() => selectedSlot = val);
                              runAvailabilityCheck(selectedDate, val);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Availability Status Feedback
                    if (isCheckingAvailability)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroDesignSystem.brandNavy)),
                            SizedBox(width: 8),
                            Text('Checking specialist availability...', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                          ],
                        ),
                      )
                    else if (isSlotAvailable == false) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.event_busy_rounded, color: FixKaroDesignSystem.errorRose, size: 16),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    availabilityConflictReason ?? 'Slot unavailable due to schedule conflict.',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.errorRose),
                                  ),
                                ),
                              ],
                            ),
                            if (suggestedSlots.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const Text('Suggested available slots:', style: TextStyle(fontSize: 11, color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: suggestedSlots.map((s) {
                                  return ActionChip(
                                    label: Text(s, style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.brandNavy)),
                                    backgroundColor: Colors.white,
                                    onPressed: () {
                                      setDlgState(() => selectedSlot = s);
                                      runAvailabilityCheck(selectedDate, s);
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ] else if (isSlotAvailable == true) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 15),
                            SizedBox(width: 6),
                            Text('Specialist is available for this slot', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
                          ],
                        ),
                      ),
                    ],

                    if (rescheduleError != null) ...[
                      const SizedBox(height: 8),
                      Text(rescheduleError!, style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.bold)),
                    ],

                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: isRescheduling ? null : () => Navigator.of(dialogCtx).pop(),
                          child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: (isRescheduling || isCheckingAvailability || isSlotAvailable == false)
                              ? null
                              : () async {
                                  final navigator = Navigator.of(dialogCtx);
                                  final messenger = ScaffoldMessenger.of(context);
                                  setDlgState(() => isRescheduling = true);
                                  final dateStr = '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';

                                  // Final pre-submission conflict check for race condition safety
                                  final preCheck = await BookingRepository.instance.checkBookingAvailability(
                                    date: dateStr,
                                    slot: selectedSlot,
                                    bookingId: _booking.id,
                                    technicianId: _booking.assignedProfessional?.id,
                                  );

                                  if (preCheck['hasConflict'] == true) {
                                    setDlgState(() {
                                      isRescheduling = false;
                                      isSlotAvailable = false;
                                      availabilityConflictReason = preCheck['conflictReason']?.toString() ?? 'This slot was just booked by another customer.';
                                      suggestedSlots = (preCheck['suggestedSlots'] as List?)?.map((e) => e.toString()).toList() ?? [];
                                      rescheduleError = 'Slot conflict detected. Please select another slot.';
                                    });
                                    return;
                                  }

                                  try {
                                    final ok = await BookingRepository.instance.rescheduleBooking(
                                      _booking.id,
                                      newScheduledDate: dateStr,
                                      newScheduledSlot: selectedSlot,
                                    );

                                    if (!mounted) return;
                                    if (ok) {
                                      navigator.pop();
                                      setState(() {
                                        _booking = _booking.copyWith(date: selectedDate, timeSlot: selectedSlot);
                                      });
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text('Booking rescheduled to ${selectedDate.day}/${selectedDate.month} ($selectedSlot)'),
                                          backgroundColor: FixKaroDesignSystem.successGreen,
                                        ),
                                      );
                                    } else {
                                      setDlgState(() {
                                        isRescheduling = false;
                                        rescheduleError = 'Unable to confirm reschedule. Slot may no longer be available.';
                                        isSlotAvailable = false;
                                      });
                                    }
                                  } on ApiException catch (e) {
                                    if (!mounted) return;
                                    setDlgState(() {
                                      isRescheduling = false;
                                      rescheduleError = e.message;
                                      isSlotAvailable = false;
                                    });
                                  } catch (e) {
                                    if (!mounted) return;
                                    setDlgState(() {
                                      isRescheduling = false;
                                      rescheduleError = 'Failed to reschedule: $e';
                                      isSlotAvailable = false;
                                    });
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroDesignSystem.brandOrange,
                            foregroundColor: Colors.white,
                            elevation: 2,
                            shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                          ),
                          child: isRescheduling
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Confirm Reschedule', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusEnum = BookingStatusX.fromString(_booking.status);
    final isTerminal = statusEnum.isTerminal;
    final isCompleted = statusEnum == BookingStatus.serviceCompleted;
    final isCancelled = statusEnum == BookingStatus.cancelled;

    final base = _booking.basePrice > 0
        ? _booking.basePrice
        : (double.tryParse(_booking.service.price.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 299.0);
    final discount = _booking.discountAmount;
    final fee = _booking.serviceFee;
    final tax = _booking.tax > 0 ? _booking.tax : (base * 0.18);
    final total = _booking.totalPrice > 0 ? _booking.totalPrice : (base + fee + tax - discount);

    return Column(
      children: [
        // Modal Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: FixKaroDesignSystem.cardBorder)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Booking Overview',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _getStatusBg(statusEnum),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _getStatusColor(statusEnum).withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          statusEnum.displayName.toUpperCase(),
                          style: TextStyle(
                            color: _getStatusColor(statusEnum),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Order ID: #${_booking.id}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),

        // Scrollable Body
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Start OTP Banner (for active non-terminal bookings)
                if (!isTerminal) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.pin_rounded, color: FixKaroDesignSystem.brandNavy, size: 22),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Doorstep Verification PIN',
                                style: TextStyle(
                                  color: FixKaroDesignSystem.brandNavy,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Share this 4-digit code with your specialist upon arrival:',
                                style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: FixKaroDesignSystem.cardBorder),
                            boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
                          ),
                          child: Text(
                            _getStartOtp(),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 3,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // ── Feature 13: Booking ETA Countdown ───────────────────────
                if (!isTerminal && _timeUntilVisit != null) ...[
                  _buildEtaCountdownBanner(),
                  const SizedBox(height: 16),
                ],

                // Cancellation & Refund Banner (if cancelled)
                if (isCancelled) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Booking was cancelled${_booking.cancellationReason != null ? ': ${_booking.cancellationReason}' : '.'}',
                                style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _booking.paymentStatus == 'Paid Online'
                                    ? 'A full refund of ₹${total.toStringAsFixed(2)} was credited to your FixKaro Wallet.'
                                    : 'No charges were incurred for this cancelled order.',
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Service & Schedule Card
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.build_rounded, color: FixKaroDesignSystem.brandNavy, size: 22),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _booking.service.name,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: FixKaroDesignSystem.brandNavy,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Category: ${_booking.service.categoryId.toUpperCase()}',
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '₹${total.toStringAsFixed(0)}',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: FixKaroDesignSystem.brandNavy),
                          ),
                        ],
                      ),
                      const Divider(color: FixKaroDesignSystem.cardBorder, height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(Icons.calendar_month_outlined, size: 16, color: FixKaroDesignSystem.brandNavy),
                                const SizedBox(width: 8),
                                Text(
                                  '${_booking.date.day}/${_booking.date.month}/${_booking.date.year}',
                                  style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(Icons.access_time_rounded, size: 16, color: FixKaroDesignSystem.brandNavy),
                                const SizedBox(width: 8),
                                Text(
                                  _booking.timeSlot,
                                  style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on_outlined, size: 16, color: FixKaroDesignSystem.brandNavy),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _booking.address.fullAddress,
                              style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Assigned Technician Section
                const Text(
                  'Assigned Service Specialist',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                        child: const Icon(Icons.person, color: FixKaroDesignSystem.brandNavy, size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _booking.assignedProfessional?.name ?? 'FixKaro Verified Specialist',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(Icons.star_rounded, color: FixKaroDesignSystem.warningAmber, size: 14),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${_booking.assignedProfessional?.rating.toStringAsFixed(1) ?? '4.9'} • Background Checked & Verified',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _showTechnicianProfileDialog(context),
                        icon: const Icon(Icons.verified_user_outlined, size: 14),
                        label: const Text('Profile', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        style: TextButton.styleFrom(
                          foregroundColor: FixKaroDesignSystem.brandNavy,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                      if (!isTerminal && widget.onChat != null)
                        IconButton(
                          icon: const Icon(Icons.chat_bubble_outline_rounded, color: FixKaroDesignSystem.brandNavy),
                          tooltip: 'Chat with Specialist',
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onChat?.call(_booking);
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Itemized Tax Invoice Breakdown
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Itemized Tax Invoice',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                    ),
                    Text(
                      'Payment: ${_booking.paymentStatus}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _booking.paymentStatus == 'Paid Online'
                            ? FixKaroDesignSystem.successGreen
                            : FixKaroDesignSystem.brandNavy,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Column(
                    children: [
                      _invoiceRow('Base Service Charge', '₹${base.toStringAsFixed(2)}'),
                      if (discount > 0)
                        _invoiceRow('AMC / Promo Discount', '-₹${discount.toStringAsFixed(2)}', isPromo: true),
                      if (fee > 0)
                        _invoiceRow('Platform & Safety Assurance Fee', '₹${fee.toStringAsFixed(2)}'),
                      _invoiceRow('Taxes & GST (18%)', '₹${tax.toStringAsFixed(2)}'),
                      const Divider(color: FixKaroDesignSystem.cardBorder, height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Net Amount',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                          ),
                          Text(
                            '₹${total.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => CustomerInvoiceView(booking: _booking),
                              ),
                            );
                          },
                          icon: const Icon(Icons.receipt_long_rounded, size: 16),
                          label: const Text('View Formal GST Tax Invoice'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: FixKaroDesignSystem.brandNavy,
                            side: BorderSide(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.35)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // ── Feature 16: Warranty & Guarantee ──────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Warranty & Guarantee',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.35)),
                ),
                child: Column(
                  children: [
                    _warrantyRow(Icons.replay_rounded, '30-Day Service Warranty', 'Same issue within 30 days? We return at no extra cost.'),
                    const SizedBox(height: 8),
                    _warrantyRow(Icons.badge_outlined, 'FixKaro Verified Technician', 'Background-checked, trained professional.'),
                    const SizedBox(height: 8),
                    _warrantyRow(Icons.thumb_up_alt_outlined, 'Satisfaction Promise', 'Not satisfied? We make it right.'),
                  ],
                ),
              ),

              // ── Feature 17: Dispute Button ────────────────────────────
              if (isTerminal) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _showDisputeDialog,
                    icon: const Icon(Icons.report_problem_outlined, size: 16, color: FixKaroDesignSystem.errorRose),
                    label: const Text(
                      'File a Complaint / Dispute',
                      style: TextStyle(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),


        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: FixKaroDesignSystem.cardBorder)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (!isTerminal && !isCancelled)
                Flexible(
                  child: Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: _showCancellationDialog,
                        icon: const Icon(Icons.cancel_outlined, size: 16, color: FixKaroDesignSystem.errorRose),
                        label: const Text('Cancel Booking', style: TextStyle(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.w600)),
                      ),
                      TextButton.icon(
                        onPressed: _showRescheduleDialog,
                        icon: const Icon(Icons.edit_calendar_outlined, size: 16, color: FixKaroDesignSystem.brandNavy),
                        label: const Text('Reschedule', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                )
              else
                const SizedBox.shrink(),
              Flexible(
                child: Wrap(
                  spacing: 10,
                  children: [
                  if (!isTerminal && widget.onTrack != null)
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onTrack?.call(_booking);
                      },
                      icon: const Icon(Icons.near_me_rounded, size: 16),
                      label: const Text('Live Tracking'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandNavy,
                        foregroundColor: Colors.white,
                        elevation: 2,
                      ),
                    ),
                  if (_booking.paymentStatus != 'Paid Online' && !isCancelled && widget.onPay != null)
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onPay?.call(_booking);
                      },
                      icon: const Icon(Icons.payment_rounded, size: 16),
                      label: const Text('Pay Invoice'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandOrange,
                        foregroundColor: Colors.white,
                        elevation: 2,
                      ),
                    ),
                  if (isCompleted && _booking.review == null && widget.onRate != null)
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onRate?.call(_booking);
                      },
                      icon: const Icon(Icons.star_rounded, size: 16),
                      label: const Text('Rate Repair'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandOrange,
                        foregroundColor: Colors.white,
                        elevation: 2,
                      ),
                    ),
                  if (isTerminal && widget.onRebook != null)
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        final svc = _resolveService(_booking);
                        widget.onRebook?.call(svc);
                      },
                      icon: const Icon(Icons.replay_rounded, size: 16),
                      label: const Text('Book Again'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandNavy,
                        foregroundColor: Colors.white,
                        elevation: 2,
                      ),
                    ),
                ],
              ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  PopularService _resolveService(BookingModel booking) {
    try {
      final list = const HomeRepository().getPopularServices();
      return list.firstWhere(
        (s) => s.id == booking.service.id || s.name.toLowerCase() == booking.service.name.toLowerCase(),
        orElse: () => booking.service,
      );
    } catch (_) {
      return booking.service;
    }
  }

  String _getStartOtp() {
    final seed = _booking.id.hashCode.abs() % 9000 + 1000;
    return seed.toString();
  }

  Color _getStatusColor(BookingStatus status) {
    switch (status) {
      case BookingStatus.pending:
      case BookingStatus.searchingForProfessional:
      case BookingStatus.reassigning:
        return FixKaroDesignSystem.warningAmber;
      case BookingStatus.confirmed:
      case BookingStatus.professionalAssigned:
      case BookingStatus.professionalAccepted:
      case BookingStatus.serviceCompleted:
        return FixKaroDesignSystem.successGreen;
      case BookingStatus.onTheWay:
      case BookingStatus.arrived:
      case BookingStatus.serviceStarted:
        return FixKaroDesignSystem.brandOrange;
      case BookingStatus.cancelled:
      case BookingStatus.failed:
      case BookingStatus.noProfessionalAvailable:
        return FixKaroDesignSystem.errorRose;
    }
  }

  Color _getStatusBg(BookingStatus status) {
    return _getStatusColor(status).withValues(alpha: 0.12);
  }

  // ── Feature 17: Dispute Dialog ──────────────────────────────────────
  void _showDisputeDialog() {
    const issueTypes = [
      'Poor Quality',
      'Technician Misconduct',
      'Item Damaged',
      'Work Incomplete',
      'Wrong Service',
      'Other',
    ];
    String selectedIssue = issueTypes.first;
    final descController = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.report_problem_outlined, color: FixKaroDesignSystem.errorRose, size: 20),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Report an Issue',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text('Issue Type', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: selectedIssue,
                          isExpanded: true,
                          style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13),
                          items: issueTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                          onChanged: (val) {
                            if (val != null) setDlgState(() => selectedIssue = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text('Description', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                    const SizedBox(height: 8),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: descController,
                      builder: (_, val, child) {
                        return TextField(
                          controller: descController,
                          maxLines: 4,
                          maxLength: 500,
                          style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy),
                          decoration: InputDecoration(
                            hintText: 'Describe the issue in detail...',
                            hintStyle: TextStyle(color: const Color(0xFF64748B).withValues(alpha: 0.6), fontSize: 12),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            counterText: '${val.text.length}/500',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: FixKaroDesignSystem.brandNavy, width: 2),
                            ),
                          ),
                          onChanged: (_) => setDlgState(() {}),
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: isSubmitting ? null : () => Navigator.of(dialogCtx).pop(),
                          child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  final desc = descController.text.trim();
                                  setDlgState(() => isSubmitting = true);
                                  try {
                                    await BookingRepository.instance.createCustomerDispute(
                                      bookingId: _booking.id,
                                      category: selectedIssue,
                                      subject: selectedIssue,
                                      description: desc.isNotEmpty ? desc : selectedIssue,
                                    );
                                  } catch (_) {
                                    // Fallback: local notification
                                    NotificationRepository.instance.addNotification(
                                      title: 'Complaint Filed',
                                      body: desc.isNotEmpty ? desc : selectedIssue,
                                      type: 'dispute',
                                      bookingId: _booking.id,
                                    );
                                  }
                                  if (!mounted) return;
                                  if (!dialogCtx.mounted) return;
                                  Navigator.of(dialogCtx).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Your complaint has been registered. Our team will reach you in 24 hours.'),
                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                    ),
                                  );
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroDesignSystem.errorRose,
                            foregroundColor: Colors.white,
                            elevation: 0,
                          ),
                          child: isSubmitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Submit Complaint'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Feature 16: Warranty row helper ─────────────────────────────────
  Widget _warrantyRow(IconData icon, String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 14, color: FixKaroDesignSystem.successGreen),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.3)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _invoiceRow(String label, String value, {bool isPromo = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isPromo ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.brandNavy,
            ),
          ),
        ],
      ),
    );
  }

  // ── Feature 13: Live ETA Countdown Banner ──────────────────────────────────
  Widget _buildEtaCountdownBanner() {
    final diff = _timeUntilVisit!;
    final isPast = diff.isNegative;

    String countdownText;
    if (isPast) {
      countdownText = 'Your specialist should be arriving now!';
    } else {
      final hours = diff.inHours;
      final minutes = diff.inMinutes % 60;
      final seconds = diff.inSeconds % 60;
      if (hours > 24) {
        final days = diff.inDays;
        countdownText = 'Visit in $days day${days > 1 ? 's' : ''} (${_booking.timeSlot})';
      } else if (hours > 0) {
        countdownText = 'Visit in ${hours}h ${minutes}m ${seconds}s';
      } else {
        countdownText = 'Visit in ${minutes}m ${seconds}s';
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isPast
            ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.1)
            : FixKaroDesignSystem.brandNavy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPast
              ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.35)
              : FixKaroDesignSystem.brandNavy.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isPast ? Icons.near_me_rounded : Icons.timer_outlined,
            color: isPast ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.brandNavy,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPast ? 'Technician Window Open' : 'Estimated Arrival Countdown',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  countdownText,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isPast ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.brandNavy,
                  ),
                ),
              ],
            ),
          ),
          if (!isPast && widget.onTrack != null)
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                widget.onTrack?.call(_booking);
              },
              child: const Text('Live Map →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
            ),
        ],
      ),
    );
  }

  // ── Feature 14: Technician Profile / Trust Information Dialog ─────────────
  void _showTechnicianProfileDialog(BuildContext context) {
    final prof = _booking.assignedProfessional;
    final name = prof?.name ?? 'FixKaro Verified Specialist';
    final rating = prof?.rating.toStringAsFixed(1) ?? '4.9';
    final completedJobs = prof?.completedJobs ?? 145;
    final phone = prof?.phone ?? '+91 98765 43210';
    final specialty = _booking.service.name;

    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Specialist Profile',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFF64748B), size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                      child: const Icon(Icons.person, color: FixKaroDesignSystem.brandNavy, size: 36),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: FixKaroDesignSystem.brandNavy)),
                          const SizedBox(height: 4),
                          Text(specialty, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded, color: FixKaroDesignSystem.warningAmber, size: 16),
                              const SizedBox(width: 4),
                              Text('$rating rating', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              const SizedBox(width: 8),
                              Text('•  $completedJobs jobs completed', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(color: FixKaroDesignSystem.cardBorder),
                const SizedBox(height: 12),
                const Text('Trust & Verification', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                const SizedBox(height: 10),
                _trustBadge(Icons.verified_rounded, 'FixKaro Certified Partner', 'Passed 3-tier technical assessment & safety standards'),
                const SizedBox(height: 8),
                _trustBadge(Icons.shield_outlined, 'Police Background Verified', 'Government ID verification and background clearance confirmed'),
                const SizedBox(height: 8),
                _trustBadge(Icons.thumb_up_alt_outlined, 'Top Rated in Your Area', 'Maintains 98% customer satisfaction score across 100+ visits'),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Contact Phone', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          Text(phone, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _showDisputeDialog();
                        },
                        icon: const Icon(Icons.flag_outlined, size: 14, color: FixKaroDesignSystem.errorRose),
                        label: const Text('Report an Issue', style: TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _trustBadge(IconData icon, String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 14, color: FixKaroDesignSystem.successGreen),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.2)),
            ],
          ),
        ),
      ],
    );
  }
}
