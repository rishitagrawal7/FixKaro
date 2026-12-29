import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../home/data/home_repository.dart';
import '../../profile/data/notification_repository.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import 'booking_summary_screen.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';

class SelectScheduleScreen extends StatefulWidget {
  const SelectScheduleScreen({
    super.key,
    required this.service,
    this.quantity = 1,
    required this.address,
    this.recipient = const BookingRecipient(),
  });

  final PopularService service;
  final int quantity;
  final UserAddress address;
  final BookingRecipient recipient;

  @override
  State<SelectScheduleScreen> createState() => _SelectScheduleScreenState();
}

class _SelectScheduleScreenState extends State<SelectScheduleScreen> {
  final BookingRepository _repository = BookingRepository.instance;
  late List<DateTime> _availableDates;
  late List<String> _allSlots;

  late DateTime _selectedDate;
  String? _selectedSlot;
  bool _isCustomSlot = false;
  DateTime? _customSlotDateTime;

  bool _isFlexibleTiming = false;
  bool _callBeforeArriving = false;
  bool _isNavigating = false;
  final TextEditingController _gateController = TextEditingController();
  final TextEditingController _houseNotesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _availableDates = _repository.getAvailableDates();
    _allSlots = _repository.getAvailableTimeSlots();
    _selectedDate = _availableDates.first;

    final validForInitial = _getValidSlotsForDate(_selectedDate);
    _selectedSlot = validForInitial.isNotEmpty ? validForInitial.first : _allSlots.first;
  }

  @override
  void dispose() {
    _gateController.dispose();
    _houseNotesController.dispose();
    super.dispose();
  }

  Future<void> _pickCustomTime() async {
    // Step 1: pick a date (allow today + 30 days)
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
      helpText: tr('select_schedule.pick_date'),
    );
    if (pickedDate == null || !mounted) return;

    // Step 2: pick a time
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
      helpText: tr('select_schedule.pick_time'),
    );
    if (pickedTime == null || !mounted) return;

    final chosen = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    // Validate: must be at least 2 hours from now
    final earliest = now.add(const Duration(hours: 2));
    if (chosen.isBefore(earliest)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              tr('select_schedule.custom_time_must_be_at'),
            ),
          ),
        );
      return;
    }

    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final formattedTime = pickedTime.format(context);
    final label = 'Custom Slot (${chosen.day} ${months[chosen.month - 1]}, $formattedTime)';

    setState(() {
      _isCustomSlot = true;
      _customSlotDateTime = chosen;
      _selectedDate = pickedDate;
      _selectedSlot = label;
      _isFlexibleTiming = false;
    });
  }

  List<String> _getValidSlotsForDate(DateTime date) {
    final now = DateTime.now();
    final isToday = date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;

    if (!isToday) return _allSlots;

    return _allSlots.where((slot) {
      final hourMatch = RegExp(r'(\d{2}):00\s*(AM|PM)').firstMatch(slot);
      if (hourMatch != null) {
        var startHour = int.parse(hourMatch.group(1)!);
        final period = hourMatch.group(2)!;
        if (period == 'PM' && startHour < 12) startHour += 12;
        if (period == 'AM' && startHour == 12) startHour = 0;
        return startHour > now.hour;
      }
      return true;
    }).toList();
  }

  String _formatDateHeader(DateTime date) {
    final now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return tr('select_schedule.today');
    }
    final tomorrow = now.add(const Duration(days: 1));
    if (date.year == tomorrow.year &&
        date.month == tomorrow.month &&
        date.day == tomorrow.day) {
      return tr('select_schedule.tomorrow');
    }
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[date.weekday - 1];
  }

  String _formatDayMonth(DateTime date) {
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
    return '${date.day} ${months[date.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final validSlots = _getValidSlotsForDate(_selectedDate);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('select_schedule.select_date_time')),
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
                        // Service & Recipient Brief Card
                        FixKaroSectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_month_rounded,
                                    color: FixKaroTheme.softFawn,
                                    size: 28,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          widget.service.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                        ),
                                        Text(
                                          tr('select_schedule.duration', {'duration': widget.service.duration}),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (!widget.recipient.isForSelf) ...[
                                const Divider(height: 16),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.person_pin_rounded,
                                      size: 18,
                                      color: FixKaroTheme.softFawn,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      tr('select_schedule.booking_for', {'displaySummary': widget.recipient.displaySummary}),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingLg),

                        // Date Selection Header
                        Text(
                          tr('select_schedule.choose_date'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 90 * math.max(1.0, MediaQuery.textScalerOf(context).scale(16) / 16),
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _availableDates.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              final date = _availableDates[index];
                              final isSelected =
                                  date.year == _selectedDate.year &&
                                      date.month == _selectedDate.month &&
                                      date.day == _selectedDate.day;

                              return InkWell(
                                onTap: () {
                                  setState(() {
                                    _selectedDate = date;
                                    _isCustomSlot = false;
                                    _customSlotDateTime = null;
                                    final newValidSlots = _getValidSlotsForDate(date);
                                    if (newValidSlots.isNotEmpty &&
                                        (_selectedSlot == null ||
                                            !newValidSlots.contains(_selectedSlot))) {
                                      _selectedSlot = newValidSlots.first;
                                    }
                                  });
                                },
                                borderRadius: BorderRadius.circular(
                                  FixKaroDesignSystem.radiusMd,
                                ),
                                child: Container(
                                  width: 84,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                    horizontal: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? FixKaroTheme.carbonBlack
                                        : FixKaroDesignSystem.cardSurface,
                                    borderRadius: BorderRadius.circular(
                                      FixKaroDesignSystem.radiusMd,
                                    ),
                                    border: Border.all(
                                      color: isSelected
                                          ? FixKaroTheme.carbonBlack
                                          : FixKaroDesignSystem.cardBorder,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        _formatDateHeader(date),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(
                                              color: isSelected
                                                  ? FixKaroDesignSystem
                                                      .heroSurface
                                                  : FixKaroTheme.carbonBlack,
                                              fontSize: 12,
                                            ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _formatDayMonth(date),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: isSelected
                                                  ? Colors.white
                                                  : FixKaroDesignSystem
                                                      .mutedBrown,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingXl),

                        // Time Slot Selection Header & Flexible Timing Option
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr('select_schedule.choose_time_slot'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  tr('select_schedule.flexible'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                Switch(
                                  value: _isFlexibleTiming,
                                  activeThumbColor: FixKaroTheme.softFawn,
                                  onChanged: (val) {
                                    setState(() {
                                      _isFlexibleTiming = val;
                                      _isCustomSlot = false;
                                      _customSlotDateTime = null;
                                      if (val) {
                                        _selectedSlot = 'Flexible (Anytime that day)';
                                      } else if (validSlots.isNotEmpty) {
                                        _selectedSlot = validSlots.first;
                                      }
                                    });
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_isFlexibleTiming)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.heroSurface.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                              border: Border.all(color: FixKaroTheme.softFawn),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.schedule_rounded, color: FixKaroTheme.carbonBlack),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    tr('select_schedule.flexible_schedule_technician_will_coordinate'),
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (validSlots.isEmpty)
                          FixKaroEmptyState(
                            title: tr('select_schedule.no_slots_left_for_today'),
                            description: tr('select_schedule.future_date'),
                          )
                        else
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              // Standard predefined slots
                              ...validSlots.map((slot) {
                                final isSelected =
                                    !_isCustomSlot && _selectedSlot == slot;
                                return ChoiceChip(
                                  label: Text(slot),
                                  selected: isSelected,
                                  selectedColor: FixKaroTheme.softFawn,
                                  backgroundColor: FixKaroDesignSystem.cardSurface,
                                  labelStyle: TextStyle(
                                    color: isSelected
                                        ? FixKaroTheme.carbonBlack
                                        : FixKaroDesignSystem.mutedBrown,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      FixKaroDesignSystem.radiusMd,
                                    ),
                                    side: BorderSide(
                                      color: isSelected
                                          ? FixKaroTheme.softFawn
                                          : FixKaroDesignSystem.cardBorder,
                                    ),
                                  ),
                                  onSelected: (selected) {
                                    if (selected) {
                                      setState(() {
                                        _isCustomSlot = false;
                                        _customSlotDateTime = null;
                                        _selectedSlot = slot;
                                      });
                                    }
                                  },
                                );
                              }),
                              // Custom time chip
                              ActionChip(
                                avatar: Icon(
                                  _isCustomSlot
                                      ? Icons.edit_calendar_rounded
                                      : Icons.add_alarm_rounded,
                                  size: 16,
                                  color: _isCustomSlot
                                      ? FixKaroDesignSystem.cardSurface
                                      : FixKaroTheme.carbonBlack,
                                ),
                                label: Text(
                                  _isCustomSlot
                                      ? timeSlotLabel(_selectedSlot!)
                                      : tr('select_schedule.choose_custom'),
                                ),
                                backgroundColor: _isCustomSlot
                                    ? FixKaroTheme.softFawn
                                    : FixKaroDesignSystem.softSand,
                                labelStyle: TextStyle(
                                  color: _isCustomSlot
                                      ? FixKaroDesignSystem.cardSurface
                                      : FixKaroTheme.carbonBlack,
                                  fontWeight: _isCustomSlot
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    FixKaroDesignSystem.radiusMd,
                                  ),
                                  side: BorderSide(
                                    color: _isCustomSlot
                                        ? FixKaroTheme.softFawn
                                        : FixKaroDesignSystem.cardBorder,
                                  ),
                                ),
                                onPressed: _pickCustomTime,
                              ),
                            ],
                          ),
                        const SizedBox(height: FixKaroDesignSystem.spacingXl),

                        // Access & Delivery Instructions Section
                        FixKaroSectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('select_schedule.access_entry_instructions_optional'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                activeColor: FixKaroTheme.softFawn,
                                title: Text(tr('select_schedule.message_me_before_arriving')),
                                subtitle: Text(tr('select_schedule.your_professional_will_send_a')),
                                value: _callBeforeArriving,
                                onChanged: (val) =>
                                    setState(() => _callBeforeArriving = val ?? false),
                              ),
                              TextField(
                                controller: _gateController,
                                decoration: InputDecoration(
                                  labelText: tr('select_schedule.gate_security_instructions'),
                                  hintText: tr('select_schedule.e_g_passcode_at_gate'),
                                  prefixIcon: Icon(Icons.security_rounded, color: FixKaroTheme.softFawn),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _houseNotesController,
                                decoration: InputDecoration(
                                  labelText: tr('select_schedule.special_house_notes'),
                                  hintText: tr('select_schedule.e_g_ring_doorbell_twice'),
                                  prefixIcon: Icon(Icons.notes_rounded, color: FixKaroTheme.softFawn),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingLg),

                        // Address Confirmation Snippet
                        FixKaroSectionCard(
                          child: Row(
                            children: [
                              const Icon(
                                Icons.location_on_rounded,
                                color: FixKaroTheme.softFawn,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tr('select_schedule.service_address', {'title': widget.address.title}),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge,
                                    ),
                                    Text(
                                      widget.address.fullAddress,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Bottom Sticky Action Bar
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
                      onPressed: (_selectedSlot == null || _isNavigating)
                          ? null
                          : () async {
                              final instructions = SpecialInstructions(
                                callBeforeArriving: _callBeforeArriving,
                                gateInstructions: _gateController.text.trim().isEmpty
                                    ? null
                                    : _gateController.text.trim(),
                                houseNotes: _houseNotesController.text.trim().isEmpty
                                    ? null
                                    : _houseNotesController.text.trim(),
                                isFlexibleTiming: _isFlexibleTiming,
                              );

                              // Use exact custom datetime if selected, otherwise use
                              // the selected predefined date from the calendar strip
                              final bookingDate =
                                  _isCustomSlot && _customSlotDateTime != null
                                      ? _customSlotDateTime!
                                      : _selectedDate;

                              NotificationRepository.instance.emitEvent(
                                BookingScheduleSelectedEvent(
                                  widget.service.name,
                                  _formatDateHeader(bookingDate),
                                  _selectedSlot!,
                                ),
                              );

                              setState(() => _isNavigating = true);
                              try {
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => BookingSummaryScreen(
                                      service: widget.service,
                                      quantity: widget.quantity,
                                      address: widget.address,
                                      date: bookingDate,
                                      timeSlot: _selectedSlot!,
                                      recipient: widget.recipient,
                                      instructions: instructions,
                                    ),
                                  ),
                                );
                              } finally {
                                if (mounted) {
                                  setState(() => _isNavigating = false);
                                }
                              }
                            },
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: Text(tr('select_schedule.proceed_to_summary')),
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
