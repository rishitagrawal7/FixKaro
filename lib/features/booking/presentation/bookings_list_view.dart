import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import 'active_booking_tracking_screen.dart';
import 'booking_receipt_dialog.dart';
import 'rating_review_dialog.dart';

enum BookingFilterTab { all, upcoming, completed, cancelled }

class BookingsListView extends StatefulWidget {
  const BookingsListView({
    super.key,
    this.onExplorePressed,
  });

  final VoidCallback? onExplorePressed;

  @override
  State<BookingsListView> createState() => _BookingsListViewState();
}

class _BookingsListViewState extends State<BookingsListView> {
  BookingFilterTab _selectedTab = BookingFilterTab.all;

  Color _getStatusColor(BookingStatus status) {
    switch (status) {
      case BookingStatus.confirmed:
      case BookingStatus.professionalAssigned:
      case BookingStatus.professionalAccepted:
      case BookingStatus.onTheWay:
      case BookingStatus.arrived:
      case BookingStatus.serviceStarted:
        return FixKaroTheme.softFawn;
      case BookingStatus.serviceCompleted:
        return FixKaroDesignSystem.successGreen;
      case BookingStatus.cancelled:
      case BookingStatus.failed:
        return FixKaroDesignSystem.errorRose;
      default:
        return FixKaroTheme.softFawn;
    }
  }

  void _showCancelDialog(BuildContext context, BookingModel booking) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Cancel Booking'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Are you sure you want to cancel booking ${booking.id} (${booking.service.name})?',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              FixKaroInputField(
                label: 'Cancellation Reason (Optional)',
                hintText: 'e.g. Schedule conflict, booked by mistake',
                controller: reasonController,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Keep Booking'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.errorRose,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final reason = reasonController.text.trim().isEmpty
                    ? 'Customer request'
                    : reasonController.text.trim();
                BookingRepository.instance.cancelBooking(booking.id, reason: reason);
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Booking cancelled successfully.')),
                );
              },
              child: const Text('Cancel Booking'),
            ),
          ],
        );
      },
    );
  }

  void _showRescheduleModal(BuildContext context, BookingModel booking) {
    final dates = BookingRepository.instance.getAvailableDates();
    final slots = BookingRepository.instance.getAvailableTimeSlots();
    DateTime selectedDate = dates.first;
    String selectedSlot = slots.first;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reschedule Service',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Choose a new date and time slot for ${booking.service.name}.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    Text('Choose New Date', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 50,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: dates.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final date = dates[index];
                          final isSelected = date.day == selectedDate.day &&
                              date.month == selectedDate.month;
                          return ChoiceChip(
                            label: Text('${date.day}/${date.month}'),
                            selected: isSelected,
                            onSelected: (val) {
                              if (val) {
                                setModalState(() {
                                  selectedDate = date;
                                });
                              }
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Choose New Time Slot', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: slots.map((slot) {
                        final isSelected = selectedSlot == slot;
                        return ChoiceChip(
                          label: Text(slot),
                          selected: isSelected,
                          onSelected: (val) {
                            if (val) {
                              setModalState(() {
                                selectedSlot = slot;
                              });
                            }
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          BookingRepository.instance.rescheduleBooking(
                            booking.id,
                            newDate: selectedDate,
                            newTimeSlot: selectedSlot,
                          );
                          Navigator.of(context).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Booking rescheduled successfully!'),
                            ),
                          );
                        },
                        child: const Text('Confirm New Schedule'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<BookingModel> _filterBookings(List<BookingModel> allBookings) {
    switch (_selectedTab) {
      case BookingFilterTab.upcoming:
        return allBookings.where((b) => !b.statusEnum.isTerminal).toList();
      case BookingFilterTab.completed:
        return allBookings.where((b) => b.statusEnum == BookingStatus.serviceCompleted).toList();
      case BookingFilterTab.cancelled:
        return allBookings.where((b) => b.statusEnum == BookingStatus.cancelled || b.statusEnum == BookingStatus.failed).toList();
      case BookingFilterTab.all:
        return allBookings;
    }
  }

  String _getEmptyStateTitle() {
    switch (_selectedTab) {
      case BookingFilterTab.upcoming:
        return 'No Active / Upcoming Bookings';
      case BookingFilterTab.completed:
        return 'No Completed Bookings';
      case BookingFilterTab.cancelled:
        return 'No Cancelled Bookings';
      case BookingFilterTab.all:
        return 'No Bookings Found';
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = BookingRepository.instance;

    return ValueListenableBuilder<List<BookingModel>>(
      valueListenable: repository.bookingsNotifier,
      builder: (context, bookings, _) {
        final filteredList = _filterBookings(bookings);

        return Column(
          children: [
            // Filter Tabs Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('All (${bookings.length})'),
                      selected: _selectedTab == BookingFilterTab.all,
                      selectedColor: FixKaroTheme.softFawn,
                      onSelected: (val) {
                        if (val) setState(() => _selectedTab = BookingFilterTab.all);
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        'Upcoming / Active (${bookings.where((b) => !b.statusEnum.isTerminal).length})',
                      ),
                      selected: _selectedTab == BookingFilterTab.upcoming,
                      selectedColor: FixKaroTheme.softFawn,
                      onSelected: (val) {
                        if (val) setState(() => _selectedTab = BookingFilterTab.upcoming);
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        'Completed (${bookings.where((b) => b.statusEnum == BookingStatus.serviceCompleted).length})',
                      ),
                      selected: _selectedTab == BookingFilterTab.completed,
                      selectedColor: FixKaroTheme.softFawn,
                      onSelected: (val) {
                        if (val) setState(() => _selectedTab = BookingFilterTab.completed);
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        'Cancelled (${bookings.where((b) => b.statusEnum == BookingStatus.cancelled || b.statusEnum == BookingStatus.failed).length})',
                      ),
                      selected: _selectedTab == BookingFilterTab.cancelled,
                      selectedColor: FixKaroTheme.softFawn,
                      onSelected: (val) {
                        if (val) setState(() => _selectedTab = BookingFilterTab.cancelled);
                      },
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),

            // Main Content Area
            Expanded(
              child: filteredList.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 600),
                          child: FixKaroEmptyState(
                            title: _getEmptyStateTitle(),
                            description: bookings.isEmpty
                                ? 'You haven\'t booked any home services yet. Explore our top services and schedule standard doorstep care.'
                                : 'No bookings matched the selected filter.',
                            action: widget.onExplorePressed != null
                                ? ElevatedButton(
                                    onPressed: widget.onExplorePressed,
                                    child: const Text('Explore Services'),
                                  )
                                : null,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                      itemCount: filteredList.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: FixKaroDesignSystem.spacingMd),
                      itemBuilder: (context, index) {
                        final booking = filteredList[index];
                        final statusEnum = booking.statusEnum;
                        final statusColor = _getStatusColor(statusEnum);
                        final isTerminal = statusEnum.isTerminal;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: FixKaroSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            booking.id,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const Spacer(),
                          FixKaroStatusBadge(
                            label: statusEnum.displayName,
                            color: statusColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.softSand,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.build_rounded,
                              color: FixKaroTheme.softFawn,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  booking.service.name,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${booking.formattedDate} • ${booking.timeSlot}',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                if (!booking.recipient.isForSelf)
                                  Text(
                                    'For: ${booking.recipient.displaySummary}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 18,
                            color: FixKaroTheme.mutedText,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${booking.address.title} (${booking.address.city})',
                              style: Theme.of(context).textTheme.bodyMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '₹${booking.totalPrice.toStringAsFixed(0)}',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const Divider(height: 20),

                      // Actions Row
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (!isTerminal)
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ActiveBookingTrackingScreen(
                                      bookingId: booking.id,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.my_location_rounded, size: 16),
                              label: const Text('Track Booking'),
                            ),
                          OutlinedButton.icon(
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (_) =>
                                    BookingReceiptDialog(booking: booking),
                              );
                            },
                            icon: const Icon(Icons.receipt_long_rounded, size: 16),
                            label: const Text('Receipt'),
                          ),
                          if (statusEnum == BookingStatus.serviceCompleted) ...[
                            if (booking.review != null)
                              Chip(
                                avatar: const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                                label: Text('Rated ${booking.review!.rating}★'),
                              )
                            else
                              OutlinedButton.icon(
                                onPressed: () => RatingReviewDialog.show(context, booking),
                                icon: const Icon(Icons.star_outline_rounded, size: 16),
                                label: const Text('Rate Service'),
                              ),
                          ] else ...[
                            if (!isTerminal)
                              TextButton(
                                onPressed: () =>
                                    _showRescheduleModal(context, booking),
                                child: const Text('Reschedule'),
                              ),
                            if (statusEnum.canBeCancelled)
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: FixKaroDesignSystem.errorRose,
                                  side: const BorderSide(
                                    color: FixKaroDesignSystem.errorRose,
                                  ),
                                ),
                                onPressed: () =>
                                    _showCancelDialog(context, booking),
                                child: const Text('Cancel'),
                              ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
},
);
}
}
