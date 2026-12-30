import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'dart:async';
import '../../../../core/network/user_message.dart';
import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../customer/presentation/customer_invoice_view.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/localization_service.dart';
import '../../../../core/l10n/status_labels.dart';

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
            onPay: FeatureFlagService.instance.offerOnlinePayment ? onPay : null,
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
  bool _isReportingNoShow = false;
  Timer? _countdownTimer;
  Duration? _timeUntilVisit;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
    _initCountdown();
    _refresh();
  }

  /// Loads the live details: the codes, the professional and the payment.
  Future<void> _refresh() async {
    await BookingRepository.instance.refreshLiveBooking(widget.booking.id);
    final fresh = BookingRepository.instance.bookingsNotifier.value
        .where((b) => b.id == widget.booking.id)
        .firstOrNull;
    if (mounted && fresh != null) setState(() => _booking = fresh);
  }

  Future<void> _reportWorkerNoShow() async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('booking_tracking.report_professional_no_show')),
        content: Text(tr('booking_tracking.report_that_the_assigned_professional')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('booking_tracking.cancel'))),
          FilledButton(
            key: const Key('confirm_worker_no_show'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('booking_tracking.report')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _isReportingNoShow = true);
    final res = await BookingRepository.instance.reportWorkerNoShowOnBackend(_booking.id);
    messenger.showSnackBar(SnackBar(
      content: Text(res != null
          ? tr(BookingRepository.noShowMessageKey(res))
          : BookingRepository.instance.lastNoShowError ?? tr('booking_tracking.no_show_failed')),
    ));
    if (!mounted) return;
    await _refresh();
    if (mounted) setState(() => _isReportingNoShow = false);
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
    // The banner shows hours and minutes: a tick that changes neither is not worth a rebuild
    final shown = _timeUntilVisit;
    if (mounted && (shown == null || shown.inMinutes != diff.inMinutes || shown.isNegative != diff.isNegative)) {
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
    String reasonLabel(String r) => switch (r) {
          'Change of plans / Want to reschedule' => tr('web.booking_details.reason_plans'),
          'Booked by mistake' => tr('web.booking_details.reason_mistake'),
          'Technician delayed / Slot inconvenient' => tr('web.booking_details.reason_delayed'),
          'Found another repair alternative' => tr('web.booking_details.reason_alternative'),
          'Service fee higher than expected' => tr('web.booking_details.reason_fee'),
          'Other reason' => tr('web.booking_details.reason_other'),
          _ => r,
        };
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
                        Text(
                          tr('cancel_booking'),
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('web.booking_details.are_you_sure_you_want', {'bookingId': _booking.bookingReference ?? _booking.id}),
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('web.booking_details.reason_for_cancellation'),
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
                          items: reasons.map((r) => DropdownMenuItem(value: r, child: Text(reasonLabel(r)))).toList(),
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
                          hintText: tr('web.booking_details.please_describe_the_cancellation_reason'),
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
                    const SizedBox(height: 16),
                    CancellationNoticeText(booking: _booking, style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: _isCancelling ? null : () => Navigator.of(dialogCtx).pop(),
                          child: Text(tr('web.booking_details.keep_booking'), style: TextStyle(color: Color(0xFF64748B))),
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

                                  Map<String, dynamic>? result;
                                  try {
                                    result = await BookingRepository.instance.cancelBookingOnBackend(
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
                                        content: Text(userMessage(e, fallbackKey: 'web.booking_details.could_not_cancel_the_booking')),
                                        backgroundColor: FixKaroDesignSystem.errorRose,
                                      ),
                                    );
                                    return;
                                  }

                                  BookingRepository.instance.cancelBooking(
                                    _booking.id,
                                    reason: finalReason,
                                    refundFailed: result?['refundFailed'] == true,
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
                                      content: Text(result?['refundFailed'] == true
                                          ? tr('web.booking_details.cancelled_refund_failed')
                                          : result?['refundPending'] == true
                                          ? tr('web.booking_details.cancelled_refund_confirming')
                                          : isPaid
                                          ? tr('web.booking_details.booking_cancelled_your_refund_will')
                                          : tr('web.booking_details.booking_cancelled_successfully')),
                                      backgroundColor: result?['refundFailed'] == true
                                          ? FixKaroDesignSystem.errorRose
                                          : FixKaroDesignSystem.successGreen,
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
                              : Text(tr('web.booking_details.confirm_cancellation')),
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
    var selectedSlot = availableSlots.contains(_booking.timeSlot) ? _booking.timeSlot : availableSlots.first;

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
                  availabilityConflictReason = res['conflictReason']?.toString() ?? tr('web.booking_details.specialist_has_an_overlapping_booking');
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
                        Text(
                          tr('reschedule'),
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('web.booking_details.choose_a_convenient_date_and', {'bookingId': _booking.bookingReference ?? _booking.id}),
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    Text(tr('web.booking_details.select_new_date'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(4, (i) {
                        final d = now.add(Duration(days: i + 1));
                        final isSel = selectedDate.year == d.year && selectedDate.month == d.month && selectedDate.day == d.day;
                        final label = i == 0 ? tr('web.booking_details.tomorrow') : '${d.day}/${d.month}';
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
                    Text(tr('select_time_slot'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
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
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroDesignSystem.brandNavy)),
                            SizedBox(width: 8),
                            Text(tr('web.booking_details.checking_specialist_availability'), style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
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
                                    availabilityConflictReason ?? tr('web.booking_details.slot_unavailable_due_to_schedule'),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.errorRose),
                                  ),
                                ),
                              ],
                            ),
                            if (suggestedSlots.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(tr('web.booking_details.suggested_available_slots'), style: TextStyle(fontSize: 11, color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w600)),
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
                        child: Row(
                          children: [
                            Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 15),
                            SizedBox(width: 6),
                            Text(tr('web.booking_details.specialist_is_available_for_this'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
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
                          child: Text(tr('cancel'), style: TextStyle(color: Color(0xFF64748B))),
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
                                      availabilityConflictReason = preCheck['conflictReason']?.toString() ?? tr('web.booking_details.this_slot_was_just_booked');
                                      suggestedSlots = (preCheck['suggestedSlots'] as List?)?.map((e) => e.toString()).toList() ?? [];
                                      rescheduleError = tr('web.booking_details.slot_conflict_detected_please_select');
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
                                          content: Text(tr('web.booking_details.booking_rescheduled_to', {'day': selectedDate.day, 'month': selectedDate.month, 'selectedSlot': selectedSlot})),
                                          backgroundColor: FixKaroDesignSystem.successGreen,
                                        ),
                                      );
                                    } else {
                                      setDlgState(() {
                                        isRescheduling = false;
                                        rescheduleError = tr('web.booking_details.unable_to_confirm_reschedule_slot');
                                        isSlotAvailable = false;
                                      });
                                    }
                                  } on ApiException catch (e) {
                                    if (!mounted) return;
                                    setDlgState(() {
                                      isRescheduling = false;
                                      rescheduleError = userMessage(e);
                                      isSlotAvailable = false;
                                    });
                                  } catch (e) {
                                    if (!mounted) return;
                                    setDlgState(() {
                                      isRescheduling = false;
                                      rescheduleError = tr('web.booking_details.failed_to_reschedule', {'e': e});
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
                              : Text(tr('web.booking_details.confirm_reschedule'), style: TextStyle(fontWeight: FontWeight.bold)),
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
    // Once the specialist is on the way the visit can't be moved, and once work starts it can't be
    // cancelled either; the arrival code and countdown only matter before work starts.
    final workStarted = statusEnum == BookingStatus.serviceStarted;
    final canCancel = statusEnum.canBeCancelled;
    final canReschedule = statusEnum.canBeRescheduled;
    // The slot has begun and the assigned professional is still not here
    final canReportNoShow = DateTime.now().isAfter(_booking.date) &&
        const [BookingStatus.professionalAssigned, BookingStatus.professionalAccepted, BookingStatus.onTheWay].contains(statusEnum);

    final base = _booking.basePrice;
    final discount = _booking.discountAmount;
    final fee = _booking.expressFee;
    final tax = _booking.tax;
    final total = _booking.totalPrice;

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
                      Text(
                        tr('web.booking_details.booking_overview'),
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
                          statusEnum.label.toUpperCase(),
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
                    tr('web.booking_details.booking', {'displayReference': _booking.displayReference}),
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
                // Start OTP Banner (until work starts)
                if (!isTerminal && !workStarted) ...[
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('web.booking_details.doorstep_verification_pin'),
                                style: TextStyle(
                                  color: FixKaroDesignSystem.brandNavy,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                tr('web.booking_details.share_this_4_digit_code'),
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
                if (!isTerminal && !workStarted && statusEnum != BookingStatus.arrived && _timeUntilVisit != null) ...[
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
                                _booking.cancellationReason != null
                                    ? tr('web.booking_details.cancelled_with_reason', {'reason': _booking.cancellationReason})
                                    : tr('web.booking_details.cancelled'),
                                style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                switch (_booking.paymentStatus) {
                                  'Refunded' => tr('web.booking_details.your_refund_was_sent_to'),
                                  'Refund Processing' => tr('web.booking_details.your_refund_is_on_its'),
                                  _ => tr('web.booking_details.you_were_not_charged'),
                                },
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
                              ],
                            ),
                          ),
                          Text(
                            tr('web.booking_details.text', {'total': total.toStringAsFixed(0)}),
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
                                  tr('web.booking_details.text_2', {'day': _booking.date.day, 'month': _booking.date.month, 'year': _booking.date.year}),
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
                                  timeSlotLabel(_booking.timeSlot),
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

                if (_booking.assignedProfessional != null) ...[
                // Assigned Technician Section
                Text(
                  tr('web.booking_details.assigned_service_specialist'),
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
                              _booking.assignedProfessional?.name ?? tr('web.booking_details.we_are_finding_your_professional'),
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(Icons.star_rounded, color: FixKaroDesignSystem.warningAmber, size: 14),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    [
                                      if ((_booking.assignedProfessional?.rating ?? 0) > 0)
                                        _booking.assignedProfessional!.rating.toStringAsFixed(1),
                                      if (_booking.assignedProfessional?.isVerified ?? false) tr('web.booking_details.id_verified_by_fixkaro'),
                                    ].join(' • '),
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
                        label: Text(tr('profile'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        style: TextButton.styleFrom(
                          foregroundColor: FixKaroDesignSystem.brandNavy,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                      if (!isTerminal && widget.onChat != null)
                        IconButton(
                          icon: const Icon(Icons.chat_bubble_outline_rounded, color: FixKaroDesignSystem.brandNavy),
                          tooltip: tr('web.booking_details.chat_with_specialist'),
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onChat?.call(_booking);
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                ],

                // Bill: a payment receipt, not a GST invoice yet
                Text(tr('receipt_gst_pending'), key: const Key('receipt_gst_pending'), style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.mutedBrown)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr('web.booking_details.bill_details'),
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                    ),
                    Text(
                      tr('web.booking_details.payment', {'paymentStatus': _booking.paymentStatusLabel}),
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
                      _invoiceRow(tr('web.booking_details.base_service_charge'), '₹${base.toStringAsFixed(2)}'),
                      if (discount > 0)
                        _invoiceRow(tr('discount'), '-₹${discount.toStringAsFixed(2)}', isPromo: true),
                      if (fee > 0)
                        _invoiceRow(tr('web.booking_details.express_fee'), '₹${fee.toStringAsFixed(2)}'),
                      _invoiceRow(tr('web.booking_details.taxes_gst'), '₹${tax.toStringAsFixed(2)}'),
                      if (_booking.extraWork > 0)
                        _invoiceRow(tr('web.booking_details.extra_work'), '₹${_booking.extraWork.toStringAsFixed(2)}'),
                      const Divider(color: FixKaroDesignSystem.cardBorder, height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            tr('web.booking_details.net_amount'),
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                          ),
                          Text(
                            tr('web.booking_details.text', {'total': total.toStringAsFixed(2)}),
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
                          label: Text(tr('web.booking_details.view_receipt')),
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
              Text(
                tr('web.booking_details.warranty_guarantee'),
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
                    _warrantyRow(Icons.replay_rounded, tr('web.booking_details.30_day_service_warranty'), tr('web.booking_details.same_issue_within_30_days')),
                    const SizedBox(height: 8),
                    _warrantyRow(Icons.badge_outlined, tr('web.booking_details.fixkaro_verified_technician'), tr('web.booking_details.background_checked_trained_professional')),
                    const SizedBox(height: 8),
                    _warrantyRow(Icons.thumb_up_alt_outlined, tr('web.booking_details.satisfaction_promise'), tr('web.booking_details.not_satisfied_we_make_it')),
                  ],
                ),
              ),

              if (canReportNoShow) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('report_worker_no_show'),
                    onPressed: _isReportingNoShow ? null : _reportWorkerNoShow,
                    icon: const Icon(Icons.person_off_outlined, size: 16, color: FixKaroDesignSystem.errorRose),
                    label: Text(
                      tr('booking_tracking.report_professional_no_show'),
                      style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],

              // ── Feature 17: Dispute Button ────────────────────────────
              if (isTerminal) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _showDisputeDialog,
                    icon: const Icon(Icons.report_problem_outlined, size: 16, color: FixKaroDesignSystem.errorRose),
                    label: Text(
                      tr('web.booking_details.file_a_complaint_dispute'),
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
              if (canCancel || canReschedule)
                Flexible(
                  child: Wrap(
                    spacing: 8,
                    children: [
                      if (canCancel) TextButton.icon(
                        onPressed: _showCancellationDialog,
                        icon: const Icon(Icons.cancel_outlined, size: 16, color: FixKaroDesignSystem.errorRose),
                        label: Text(tr('cancel_booking'), style: TextStyle(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.w600)),
                      ),
                      if (canReschedule) TextButton.icon(
                        onPressed: _showRescheduleDialog,
                        icon: const Icon(Icons.edit_calendar_outlined, size: 16, color: FixKaroDesignSystem.brandNavy),
                        label: Text(tr('web.booking_details.reschedule'), style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w600)),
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
                      label: Text(tr('web.booking_details.live_tracking')),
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
                      label: Text(tr('web.booking_details.pay_invoice')),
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
                      label: Text(tr('web.booking_details.rate_repair')),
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
                      label: Text(tr('web.booking_details.book_again')),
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

  String _getStartOtp() => _booking.effectiveStartOtp.isEmpty ? '----' : _booking.effectiveStartOtp;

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
    String issueLabel(String t) => switch (t) {
          'Poor Quality' => tr('web.booking_details.issue_quality'),
          'Technician Misconduct' => tr('web.booking_details.issue_misconduct'),
          'Item Damaged' => tr('web.booking_details.issue_damaged'),
          'Work Incomplete' => tr('web.booking_details.issue_incomplete'),
          'Wrong Service' => tr('web.booking_details.issue_wrong'),
          'Other' => tr('web.booking_details.issue_other'),
          _ => t,
        };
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
                        Text(
                          tr('web.booking_details.report_an_issue'),
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(tr('web.booking_details.issue_type'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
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
                          items: issueTypes.map((t) => DropdownMenuItem(value: t, child: Text(issueLabel(t)))).toList(),
                          onChanged: (val) {
                            if (val != null) setDlgState(() => selectedIssue = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(tr('description'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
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
                            hintText: tr('web.booking_details.describe_the_issue_in_detail'),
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
                          child: Text(tr('cancel'), style: TextStyle(color: Color(0xFF64748B))),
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
                                  } catch (e) {
                                    // Not sent: say so and keep the dialog and its text for a retry; never
                                    // "complaint registered" for a complaint the server did not get (TG-28)
                                    setDlgState(() => isSubmitting = false);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                        key: const Key('web_complaint_failed'),
                                        content: Text(userMessage(e, fallbackKey: 'web.booking_details.complaint_not_sent')),
                                        backgroundColor: FixKaroDesignSystem.errorRose,
                                      ));
                                    }
                                    return;
                                  }
                                  if (!mounted) return;
                                  if (!dialogCtx.mounted) return;
                                  Navigator.of(dialogCtx).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(tr('web.booking_details.your_complaint_has_been_registered')),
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
                              : Text(tr('web.booking_details.submit_complaint')),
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
      countdownText = tr('web.booking_details.your_specialist_should_be_arriving');
    } else {
      final hours = diff.inHours;
      final minutes = diff.inMinutes % 60;
      final seconds = diff.inSeconds % 60;
      if (hours > 24) {
        final days = diff.inDays;
        countdownText = tr(days > 1 ? 'web.booking_details.visit_in_days' : 'web.booking_details.visit_in_day', {'days': days, 'timeSlot': timeSlotLabel(_booking.timeSlot)});
      } else if (hours > 0) {
        countdownText = tr('web.booking_details.visit_in_h_m_s', {'hours': hours, 'minutes': minutes, 'seconds': seconds});
      } else {
        countdownText = tr('web.booking_details.visit_in_m_s', {'minutes': minutes, 'seconds': seconds});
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
                  isPast ? tr('web.booking_details.technician_window_open') : tr('web.booking_details.estimated_arrival_countdown'),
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
              child: Text(tr('web.booking_details.live_map'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
            ),
        ],
      ),
    );
  }

  // ── Feature 14: Technician Profile / Trust Information Dialog ─────────────
  void _showTechnicianProfileDialog(BuildContext context) {
    final prof = _booking.assignedProfessional;
    if (prof == null) return;
    final name = prof.name;
    final rating = prof.rating > 0 ? tr('web.booking_details.rating', {'rating': prof.rating.toStringAsFixed(1)}) : tr('web.booking_details.new_on_fixkaro');
    final completedJobs = prof.completedJobs;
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
                    Text(
                      tr('web.booking_details.specialist_profile'),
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
                              Text(rating, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              const SizedBox(width: 8),
                              Text(tr('web.booking_details.jobs_completed', {'completedJobs': completedJobs}), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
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
                Text(tr('web.booking_details.trust_verification'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                const SizedBox(height: 10),
                if (prof.isVerified)
                  _trustBadge(Icons.verified_rounded, tr('web.booking_details.id_verified'), tr('web.booking_details.fixkaro_has_checked_this_professional'))
                else
                  _trustBadge(Icons.info_outline_rounded, tr('web.booking_details.verification_in_progress'), tr('web.booking_details.contact_support_if_you_have')),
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
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _showDisputeDialog();
                        },
                        icon: const Icon(Icons.flag_outlined, size: 14, color: FixKaroDesignSystem.errorRose),
                        label: Text(tr('web.booking_details.report_an_issue'), style: TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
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
