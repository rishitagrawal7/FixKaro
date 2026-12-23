import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/network/user_message.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';

class RescheduleBookingModal extends StatefulWidget {
  const RescheduleBookingModal({
    super.key,
    required this.booking,
    required this.onRescheduled,
    this.loadSlots,
    this.checkAvailability,
    this.reschedule,
  });

  final BookingModel booking;
  final VoidCallback onRescheduled;

  /// Network calls, replaceable in tests. Default: BookingRepository.
  final Future<Map<String, dynamic>?> Function(String bookingId)? loadSlots;
  final Future<Map<String, dynamic>> Function(String date, String slot)? checkAvailability;
  final Future<bool> Function(String date, String slot, String reason)? reschedule;

  /// The spinner never waits longer than this; after it the person sees an error and can retry.
  static const timeout = Duration(seconds: 25);

  /// For the change itself. The API client's own limit normally ends it first.
  static const writeTimeout = Duration(seconds: 90);

  @override
  State<RescheduleBookingModal> createState() => _RescheduleBookingModalState();
}

class _RescheduleBookingModalState extends State<RescheduleBookingModal> {
  final BookingRepository _repository = BookingRepository.instance;
  final TextEditingController _reasonController = TextEditingController();

  late String _selectedDate;
  String _selectedSlot = '09:00 AM - 11:00 AM';
  bool _isSubmitting = false;
  bool _isLoadingSlots = false;
  bool _slotsFailed = false;
  String? _errorMessage;

  List<String> _availableSlots = [
    '09:00 AM - 11:00 AM',
    '11:00 AM - 01:00 PM',
    '02:00 PM - 04:00 PM',
    '04:00 PM - 06:00 PM',
    '06:00 PM - 08:00 PM',
  ];
  List<String> _availableDates = [];

  @override
  void initState() {
    super.initState();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _selectedDate = tomorrow.toISOStringDate();
    _reasonController.text = '';
    _fetchBackendAvailability();
  }

  Future<void> _fetchBackendAvailability() async {
    setState(() {
      _isLoadingSlots = true;
      _slotsFailed = false;
    });
    Map<String, dynamic>? data;
    try {
      final load = widget.loadSlots ?? _repository.fetchBookingAvailableSlots;
      data = await load(widget.booking.id).timeout(RescheduleBookingModal.timeout);
    } catch (_) {
      data = null;
    }
    if (!mounted) return;
    setState(() {
      _isLoadingSlots = false;
      // No answer: say so, keep the standard slots (the server checks the slot again on confirm)
      _slotsFailed = data == null;
      if (data != null) {
        if (data['availableSlots'] is List) {
          final slots = (data['availableSlots'] as List).map((e) => e.toString()).toList();
          if (slots.isNotEmpty) {
            _availableSlots = slots;
            if (!_availableSlots.contains(_selectedSlot)) {
              _selectedSlot = _availableSlots.first;
            }
          }
        }
        if (data['availableDates'] is List) {
          final dates = (data['availableDates'] as List).map((e) => e.toString()).toList();
          if (dates.isNotEmpty) {
            _availableDates = dates;
            if (!_availableDates.contains(_selectedDate)) {
              _selectedDate = _availableDates.first;
            }
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  bool get _isEligible {
    final statusName = widget.booking.statusEnum.name.toUpperCase();
    return !['COMPLETED', 'CANCELLED', 'WORK_IN_PROGRESS', 'IN_PROGRESS'].contains(statusName);
  }

  Future<void> _handleConfirmReschedule() async {
    if (!_isEligible || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      // Inside the try, so a network error or timeout here clears the spinner too
      final preCheck = await (widget.checkAvailability != null
              ? widget.checkAvailability!(_selectedDate, _selectedSlot)
              : _repository.checkBookingAvailability(
                  date: _selectedDate,
                  slot: _selectedSlot,
                  bookingId: widget.booking.id,
                  technicianId: widget.booking.assignedProfessional?.id,
                ))
          .timeout(RescheduleBookingModal.timeout);

      if (preCheck['hasConflict'] == true) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _errorMessage = tr('reschedule_booking.slot_conflict');
        });
        return;
      }

      final reason = _reasonController.text.trim();
      final success = await (widget.reschedule != null
              ? widget.reschedule!(_selectedDate, _selectedSlot, reason)
              : _repository.rescheduleBooking(
                  widget.booking.id,
                  newScheduledDate: _selectedDate,
                  newScheduledSlot: _selectedSlot,
                  reason: reason,
                ))
          // The write gets longer: cutting it short could report "failed" for a change the server still makes
          .timeout(RescheduleBookingModal.writeTimeout);

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('reschedule_booking.appointment_rescheduled_to', {'_selectedDate': _selectedDate, '_selectedSlot': _selectedSlot})),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        widget.onRescheduled();
        Navigator.of(context).pop();
      } else {
        setState(() {
          _errorMessage = tr('reschedule_booking.failed_slot');
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = userMessage(e);
      });
    } on TimeoutException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = userMessage(e));
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = tr('reschedule_booking.failed'));
    } finally {
      // Whatever happened, the button never stays spinning
      if (mounted && _isSubmitting) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = widget.booking.date.toIso8601String().split('T')[0];
    final currentScheduleStr = '$formattedDate (${timeSlotLabel(widget.booking.timeSlot)})';

    return Container(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('reschedule_booking.reschedule_appointment'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Text(tr('reschedule_booking.booking_id', {'id': widget.booking.id.substring(0, widget.booking.id.length > 8 ? 8 : widget.booking.id.length), 'service': widget.booking.service.name}),
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                ],
              ),
              IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
            ],
          ),
          const Divider(height: 24),

          if (!_isEligible) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.block_rounded, color: FixKaroDesignSystem.errorRose),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr('reschedule_booking.rescheduling_is_unavailable_for_completed', {'status': widget.booking.status.toUpperCase()}),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.errorRose),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ] else ...[
            // Schedule Comparison Card
            FixKaroSectionCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.history_rounded, size: 16, color: FixKaroTheme.mutedText),
                      const SizedBox(width: 8),
                      Text(tr('reschedule_booking.current_appointment'), style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(currentScheduleStr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.event_available_rounded, size: 16, color: FixKaroDesignSystem.successGreen),
                      const SizedBox(width: 8),
                      Text(tr('reschedule_booking.proposed_schedule'), style: TextStyle(fontSize: 12, color: FixKaroDesignSystem.successGreen)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(tr('reschedule_booking.fmt_selecteddate_selectedslot', {'_selectedDate': _selectedDate, '_selectedSlot': _selectedSlot}), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Date Picker Chips
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(tr('reschedule_booking.select_new_future_date'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                if (_isLoadingSlots)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (_slotsFailed) ...[
              Row(
                key: const Key('reschedule_slots_failed'),
                children: [
                  Expanded(
                    child: Text(tr('reschedule.slots_failed'),
                        style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.errorRose)),
                  ),
                  TextButton(
                    key: const Key('reschedule_slots_retry'),
                    onPressed: _isLoadingSlots ? null : _fetchBackendAvailability,
                    child: Text(tr('retry')),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: (_availableDates.isNotEmpty
                        ? _availableDates
                        : List.generate(5, (idx) => DateTime.now().add(Duration(days: idx + 1)).toISOStringDate()))
                    .map((dateStr) {
                  final parsed = DateTime.tryParse(dateStr);
                  final label = parsed != null
                      ? '${parsed.day}/${parsed.month} (${_getDayName(parsed.weekday)})'
                      : dateStr;
                  final isSelected = _selectedDate == dateStr;

                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: isSelected,
                      selectedColor: FixKaroTheme.carbonBlack,
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : FixKaroTheme.carbonBlack,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (_) => setState(() => _selectedDate = dateStr),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),

            // Time Slot Chips
            Text(tr('reschedule_booking.select_preferred_time_slot'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _availableSlots.map((slot) {
                final isSelected = _selectedSlot == slot;
                return ChoiceChip(
                  label: Text(slot, style: const TextStyle(fontSize: 12)),
                  selected: isSelected,
                  selectedColor: FixKaroTheme.softFawn,
                  labelStyle: TextStyle(color: isSelected ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
                  onSelected: (_) => setState(() => _selectedSlot = slot),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // Optional Reason Input
            TextField(
              controller: _reasonController,
              decoration: InputDecoration(
                labelText: tr('reschedule_booking.reason_for_rescheduling_optional'),
                hintText: tr('reschedule_booking.e_g_schedule_conflict_travelling'),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 16),

            if (_errorMessage != null) ...[
              Text(_errorMessage!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
              const SizedBox(height: 12),
            ],

            // Submit CTA
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.carbonBlack,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: _isSubmitting ? null : _handleConfirmReschedule,
              child: _isSubmitting
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(tr('reschedule_booking.confirm_appointment_reschedule'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
          ],
        ],
      ),
    ),
    );
  }

  String _getDayName(int weekday) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[(weekday - 1) % 7];
  }
}

extension DateTimeFormatExt on DateTime {
  String toISOStringDate() {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
