import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import 'active_booking_tracking_screen.dart';
import 'booking_receipt_dialog.dart';
import 'rating_review_dialog.dart';
import 'report_issue_sheet.dart';
import 'service_details_screen.dart';
import 'warranty_claim_sheet.dart';
import '../../customer/presentation/customer_payment_status_view.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/presentation/customer_auth_gate.dart';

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
  bool _isInitialSyncing = false;
  String? _syncErrorMessage;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _performInitialSync();
    // When user logs in while this screen is mounted, trigger sync automatically.
    ProfileRepository.instance.isLoggedInNotifier.addListener(_onAuthChanged);
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      BookingRepository.instance.fetchNextBookingsPage();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    ProfileRepository.instance.isLoggedInNotifier.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (ProfileRepository.instance.isLoggedInNotifier.value) {
      _performInitialSync();
    } else {
      // Logged out — clear local state so it shows the login CTA cleanly.
      if (mounted) {
        setState(() {
          _isInitialSyncing = false;
          _syncErrorMessage = null;
        });
      }
    }
  }

  Future<void> _performInitialSync() async {
    if (_isInitialSyncing) return;
    // Skip API call when user is not authenticated — UI shows login CTA instead.
    if (!ProfileRepository.instance.isLoggedInNotifier.value) return;
    final repository = BookingRepository.instance;
    final hasExistingBookings = repository.bookingsNotifier.value.isNotEmpty;

    if (!hasExistingBookings) {
      setState(() {
        _isInitialSyncing = true;
        _syncErrorMessage = null;
      });
    }

    try {
      final list = await repository.fetchCustomerBookingsFromApi();
      final fetchedBookings = <BookingModel>[];
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          try {
            fetchedBookings.add(BookingModel.fromJson(item));
          } catch (_) {}
        }
      }

      if (fetchedBookings.isNotEmpty || repository.bookingsNotifier.value.isNotEmpty) {
        final fetchedIds = fetchedBookings.map((b) => b.id).toSet();
        final localOnly = repository.bookingsNotifier.value.where((b) => !fetchedIds.contains(b.id)).toList();
        repository.bookingsNotifier.value = [...fetchedBookings, ...localOnly];
      } else {
        repository.bookingsNotifier.value = [];
      }

      if (mounted) {
        setState(() {
          _isInitialSyncing = false;
          _syncErrorMessage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitialSyncing = false;
          if (!hasExistingBookings && repository.bookingsNotifier.value.isEmpty) {
            // Don't show error for auth failures (no real session / dev bypass).
            // Auth failures are expected in dev mode — just show empty state.
            final errStr = e.toString();
            final isAuthError = errStr.contains('401') ||
                errStr.contains('403') ||
                errStr.contains('UNAUTHORIZED') ||
                errStr.contains('FORBIDDEN');
            // Treat connection-refused / browser fetch failures as a silent
            // empty state too. These occur when the backend is not running locally
            // (dev mode) — there is no real session, so no bookings to show.
            final isConnectionError = errStr.contains('Failed to fetch') ||
                errStr.contains('Connection refused') ||
                errStr.contains('SocketException') ||
                errStr.contains('ClientException') ||
                errStr.contains('XMLHttpRequest') ||
                errStr.contains('NetworkException') ||
                errStr.contains('ECONNREFUSED');
            if (!isAuthError && !isConnectionError) {
              _syncErrorMessage =
                  'Failed to load bookings. Please check your connection and try again.';
            }
            // For auth/connection errors: leave _syncErrorMessage null →
            // shows "No Bookings Found" empty state (clean, not an error).
          }
        });
      }
    }
  }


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
      barrierDismissible: false,
      builder: (dialogContext) {
        bool isCancelling = false;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Cancel this booking?'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.softSand,
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            booking.service.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: FixKaroTheme.carbonBlack,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.calendar_today_rounded, size: 14, color: FixKaroTheme.softFawn),
                              const SizedBox(width: 6),
                              Text(booking.formattedDate, style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.access_time_rounded, size: 14, color: FixKaroTheme.softFawn),
                              const SizedBox(width: 6),
                              Text(booking.timeSlot, style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.confirmation_number_outlined, size: 14, color: FixKaroTheme.softFawn),
                              const SizedBox(width: 6),
                              Text('Booking ID: ${booking.id}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (booking.paymentStatus == 'Paid Online' ||
                        booking.paymentStatus == 'paid') ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.info_outline,
                              size: 14, color: FixKaroDesignSystem.warningAmber),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'A refund will be initiated if eligible.',
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                      color: FixKaroDesignSystem.warningAmber),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    FixKaroInputField(
                      label: 'Cancellation Reason (Optional)',
                      hintText: 'e.g. Schedule conflict, booked by mistake',
                      controller: reasonController,
                    ),
                    if (isCancelling) ...[
                      const SizedBox(height: 16),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text('Processing cancellation…'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isCancelling
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Keep Booking'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FixKaroDesignSystem.errorRose,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isCancelling
                      ? null
                      : () async {
                          final reason =
                              reasonController.text.trim().isEmpty
                                  ? 'Customer requested cancellation'
                                  : reasonController.text.trim();
                          setDialogState(() => isCancelling = true);

                          try {
                            final backendResult =
                                await BookingRepository.instance
                                    .cancelBookingOnBackend(booking.id,
                                        reason: reason);

                            if (!dialogContext.mounted) return;
                            Navigator.of(dialogContext).pop();

                            // Server confirmed or offline handled — sync local state.
                            BookingRepository.instance
                                .cancelBooking(booking.id, reason: reason);
                            BookingRepository.instance.syncBookingsFromBackend();
                            BookingRepository.instance.fetchPaymentHistory();
                            AnalyticsService.instance.logBookingCancelled(booking.id);

                            if (context.mounted) {
                              setState(() {});

                              // Parse refund info from backend response if available.
                              final refundData = backendResult != null
                                  ? backendResult['refund'] as Map<String, dynamic>?
                                  : null;

                              if (refundData != null) {
                                final amountPaise =
                                    (refundData['amountPaise'] as num?)
                                            ?.toInt() ??
                                        0;
                                final amountRupees = amountPaise / 100;
                                final refundStatus =
                                    refundData['status'] as String? ??
                                        'PROCESSING';

                                final String refundMessage;
                                if (refundStatus == 'PROCESSED') {
                                  refundMessage =
                                      'Booking cancelled. Refund of ₹${amountRupees.toStringAsFixed(0)} is being processed to your original payment method.';
                                } else {
                                  refundMessage =
                                      'Booking cancelled. Refund of ₹${amountRupees.toStringAsFixed(0)} has been initiated.';
                                }

                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Row(
                                      children: [
                                        const Icon(Icons.check_circle,
                                            color: Colors.white, size: 18),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(refundMessage)),
                                      ],
                                    ),
                                    backgroundColor:
                                        FixKaroDesignSystem.successGreen,
                                    duration: const Duration(seconds: 5),
                                  ),
                                );
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'Booking cancelled successfully.'),
                                    backgroundColor:
                                        FixKaroDesignSystem.successGreen,
                                    duration: Duration(seconds: 3),
                                  ),
                                );
                              }
                            }
                          } on ApiException catch (e) {
                            if (!dialogContext.mounted) return;
                            Navigator.of(dialogContext).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(e.message),
                                  backgroundColor:
                                      FixKaroDesignSystem.errorRose,
                                ),
                              );
                            }
                          } catch (e) {
                            if (!dialogContext.mounted) return;
                            Navigator.of(dialogContext).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Cancellation failed: $e'),
                                  backgroundColor:
                                      FixKaroDesignSystem.errorRose,
                                ),
                              );
                            }
                          }
                        },
                  child: isCancelling
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Confirm Cancellation'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showRescheduleModal(BuildContext context, BookingModel booking) {
    final dates = BookingRepository.instance.getAvailableDates();
    final slots = BookingRepository.instance.getAvailableTimeSlots();
    DateTime selectedDate = dates.first;
    String selectedSlot = slots.first;
    bool isRescheduling = false;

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
                        onPressed: isRescheduling
                            ? null
                            : () async {
                                setModalState(() => isRescheduling = true);
                                try {
                                  final ok = await BookingRepository.instance.rescheduleBooking(
                                    booking.id,
                                    newScheduledDate: selectedDate.toIso8601String().split('T')[0],
                                    newScheduledSlot: selectedSlot,
                                  );
                                  if (!context.mounted) return;
                                  Navigator.of(context).pop();
                                  if (ok) {
                                    setState(() {});
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Booking rescheduled successfully!'),
                                        backgroundColor: FixKaroDesignSystem.successGreen,
                                      ),
                                    );
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Failed to reschedule booking. Please try another slot.'),
                                        backgroundColor: FixKaroDesignSystem.errorRose,
                                      ),
                                    );
                                  }
                                } on ApiException catch (e) {
                                  if (!context.mounted) return;
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(e.message),
                                      backgroundColor: FixKaroDesignSystem.errorRose,
                                    ),
                                  );
                                } catch (e) {
                                  if (!context.mounted) return;
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Failed to reschedule booking: $e'),
                                      backgroundColor: FixKaroDesignSystem.errorRose,
                                    ),
                                  );
                                } finally {
                                  if (context.mounted) {
                                    setModalState(() => isRescheduling = false);
                                  }
                                }
                              },
                        child: isRescheduling
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Confirm New Schedule'),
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

    return ValueListenableBuilder<bool>(
      valueListenable: ProfileRepository.instance.isLoggedInNotifier,
      builder: (context, isLoggedIn, _) {
        return ValueListenableBuilder<List<BookingModel>>(
          valueListenable: repository.bookingsNotifier,
          builder: (context, bookings, _) {
            if (!isLoggedIn && bookings.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                  child: FixKaroEmptyState(
                    title: 'Log In to See Bookings',
                    description:
                        'Sign in to view your booking history, track active services, and manage your appointments.',
                    action: ElevatedButton.icon(
                      onPressed: () => ensureCustomerAuthenticated(context),
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Log In'),
                    ),
                  ),
                ),
              );
            }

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
              child: RefreshIndicator(
                onRefresh: () async {
                  try {
                    await repository.syncBookingsFromBackend();
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not refresh bookings. Displaying offline records.'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  }
                },
                child: _isInitialSyncing && bookings.isEmpty
                    ? const Center(
                        child: FixKaroLoadingState(
                          message: 'Loading your bookings...',
                        ),
                      )
                    : _syncErrorMessage != null && bookings.isEmpty
                        ? SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 600),
                                child: FixKaroEmptyState(
                                  title: 'Unable to Load Bookings',
                                  description: _syncErrorMessage!,
                                  action: ElevatedButton.icon(
                                    onPressed: _performInitialSync,
                                    icon: const Icon(Icons.refresh_rounded, size: 18),
                                    label: const Text('Retry'),
                                  ),
                                ),
                              ),
                            ),
                          )
                        : filteredList.isEmpty
                            ? SingleChildScrollView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                                child: Center(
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
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                        itemCount: filteredList.length + (repository.hasMoreBookings && repository.isLoadingMoreBookings ? 1 : 0),
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: FixKaroDesignSystem.spacingMd),
                        itemBuilder: (context, index) {
                          if (index == filteredList.length) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                            );
                          }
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
                          Expanded(
                            child: Text(
                              booking.id,
                              style: Theme.of(context).textTheme.bodyMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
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
                          if (isTerminal)
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ServiceDetailsScreen(
                                      service: booking.service,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.replay_rounded, size: 16),
                              label: const Text('Book Again'),
                            ),
                          if (!isTerminal &&
                              (booking.paymentStatus.toUpperCase() == 'FAILED' ||
                               booking.paymentStatus.toUpperCase() == 'PAYMENT_FAILED'))
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: FixKaroDesignSystem.errorRose,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => CustomerPaymentStatusView(
                                      booking: booking,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.payment_rounded, size: 16),
                              label: const Text('Retry Payment'),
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
                          TextButton.icon(
                            onPressed: () =>
                                ReportIssueSheet.show(context, booking),
                            icon: const Icon(Icons.report_problem_outlined,
                                size: 16),
                            label: const Text('Report Issue'),
                          ),
                          if (statusEnum == BookingStatus.serviceCompleted) ...[
                            OutlinedButton.icon(
                              onPressed: () => WarrantyClaimSheet.show(context, booking),
                              icon: const Icon(Icons.verified_outlined, size: 16, color: FixKaroDesignSystem.successGreen),
                              label: const Text('Claim Warranty', style: TextStyle(color: FixKaroDesignSystem.successGreen)),
                            ),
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
    ),
  ],
);

},
);
      },
    );
  }
}
