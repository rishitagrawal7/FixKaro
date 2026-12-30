import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_extras.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';

import '../../../core/network/user_message.dart';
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
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';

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
          fetchedBookings.add(BookingModel.fromJson(item));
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
            // A refused read (401, 403) is a failed load too, never "no bookings"
            _syncErrorMessage = tr('bookings_list.load_failed');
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
              title: Text(tr('bookings_list.cancel_this_booking')),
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
                              Text(timeSlotLabel(booking.timeSlot), style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.confirmation_number_outlined, size: 14, color: FixKaroTheme.softFawn),
                              const SizedBox(width: 6),
                              Text(tr('bookings_list.booking', {'displayReference': booking.displayReference}), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    CancellationNoticeText(booking: booking, style: Theme.of(dialogContext).textTheme.bodySmall),
                    const SizedBox(height: 12),
                    FixKaroInputField(
                      label: tr('bookings_list.cancellation_reason_optional'),
                      hintText: tr('bookings_list.e_g_schedule_conflict_booked'),
                      controller: reasonController,
                    ),
                    if (isCancelling) ...[
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text(tr('bookings_list.processing_cancellation')),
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
                  child: Text(tr('bookings_list.keep_booking')),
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
                                .cancelBooking(booking.id, reason: reason, refundFailed: backendResult?['refundFailed'] == true);
                            BookingRepository.instance.syncBookingsFromBackend();
                            AnalyticsService.instance.logBookingCancelled(booking.id);

                            if (context.mounted) {
                              setState(() {});

                              // Parse refund info from backend response if available.
                              final refundData = backendResult != null
                                  ? backendResult['refund'] as Map<String, dynamic>?
                                  : null;

                              if (backendResult?['refundFailed'] == true) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(tr('bookings_list.cancelled_refund_failed')),
                                    backgroundColor: FixKaroDesignSystem.errorRose,
                                    duration: const Duration(seconds: 8),
                                  ),
                                );
                              } else if (backendResult?['refundPending'] == true) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(tr('bookings_list.cancelled_refund_confirming')),
                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                    duration: const Duration(seconds: 6),
                                  ),
                                );
                              } else if (refundData != null) {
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
                                  refundMessage = tr('bookings_list.refund_processed', {'amount': amountRupees.toStringAsFixed(amountPaise % 100 == 0 ? 0 : 2)});
                                } else {
                                  refundMessage = tr('bookings_list.refund_initiated', {'amount': amountRupees.toStringAsFixed(amountPaise % 100 == 0 ? 0 : 2)});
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
                                  SnackBar(
                                    content: Text(
                                        tr('bookings_list.booking_cancelled_successfully')),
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
                                  content: Text(userMessage(e)),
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
                                  content: Text(tr('bookings_list.cancellation_failed', {'e': e})),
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
                      : Text(tr('bookings_list.confirm_cancellation')),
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
                      tr('bookings_list.reschedule_service'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr('bookings_list.choose_a_new_date_and', {'service': booking.service.name}),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 4),
                    // The server's own rule (booking.controller.ts, reschedule)
                    Text(tr('bookings_list.reschedule_rule'), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 16),
                    Text(tr('bookings_list.choose_new_date'), style: Theme.of(context).textTheme.labelLarge),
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
                            label: Text(tr('bookings_list.fmt_day_month', {'day': date.day, 'month': date.month})),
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
                    Text(tr('bookings_list.choose_new_time_slot'), style: Theme.of(context).textTheme.labelLarge),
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
                                      SnackBar(
                                        content: Text(tr('bookings_list.booking_rescheduled_successfully')),
                                        backgroundColor: FixKaroDesignSystem.successGreen,
                                      ),
                                    );
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(tr('bookings_list.failed_to_reschedule_booking_please')),
                                        backgroundColor: FixKaroDesignSystem.errorRose,
                                      ),
                                    );
                                  }
                                } on ApiException catch (e) {
                                  if (!context.mounted) return;
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(userMessage(e)),
                                      backgroundColor: FixKaroDesignSystem.errorRose,
                                    ),
                                  );
                                } catch (e) {
                                  if (!context.mounted) return;
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(tr('bookings_list.failed_to_reschedule_booking', {'e': e})),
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
                            : Text(tr('bookings_list.confirm_new_schedule')),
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
        return tr('bookings_list.empty_upcoming');
      case BookingFilterTab.completed:
        return tr('bookings_list.empty_completed');
      case BookingFilterTab.cancelled:
        return tr('bookings_list.empty_cancelled');
      case BookingFilterTab.all:
        return tr('bookings_list.empty_all');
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
                    title: tr('bookings_list.log_in_to_see_bookings'),
                    description: tr('bookings_list.login_desc'),
                    action: ElevatedButton.icon(
                      onPressed: () => ensureCustomerAuthenticated(context),
                      icon: const Icon(Icons.login_rounded),
                      label: Text(tr('bookings_list.log_in')),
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
                      label: Text(tr('bookings_list.all', {'bookings': bookings.length})),
                      selected: _selectedTab == BookingFilterTab.all,
                      selectedColor: FixKaroTheme.softFawn,
                      onSelected: (val) {
                        if (val) setState(() => _selectedTab = BookingFilterTab.all);
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        tr('bookings_list.upcoming_active', {'b': bookings.where((b) => !b.statusEnum.isTerminal).length}),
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
                        tr('bookings_list.completed', {'b': bookings.where((b) => b.statusEnum == BookingStatus.serviceCompleted).length}),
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
                        tr('bookings_list.cancelled', {'b': bookings.where((b) => b.statusEnum == BookingStatus.cancelled || b.statusEnum == BookingStatus.failed).length}),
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
                        SnackBar(
                          content: Text(tr('bookings_list.could_not_refresh_bookings_displaying')),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  }
                },
                child: _isInitialSyncing && bookings.isEmpty
                    ? Center(
                        child: FixKaroLoadingState(
                          message: tr('bookings_list.loading_your_bookings'),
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
                                  title: tr('bookings_list.unable_to_load_bookings'),
                                  description: _syncErrorMessage!,
                                  action: ElevatedButton.icon(
                                    onPressed: _performInitialSync,
                                    icon: const Icon(Icons.refresh_rounded, size: 18),
                                    label: Text(tr('bookings_list.retry')),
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
                                          ? tr('bookings_list.no_bookings_yet')
                                          : tr('bookings_list.no_filter_match'),
                                      action: widget.onExplorePressed != null
                                          ? ElevatedButton(
                                              onPressed: widget.onExplorePressed,
                                              child: Text(tr('bookings_list.explore_services')),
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
                              booking.displayReference,
                              style: Theme.of(context).textTheme.bodyMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(child: FixKaroStatusBadge(
                            label: statusEnum.label,
                            color: statusColor,
                          )),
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
                                  tr('bookings_list.fmt_formatteddate_timeslot', {'formattedDate': booking.formattedDate, 'timeSlot': timeSlotLabel(booking.timeSlot)}),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                if (statusHint(statusEnum) case final hint?)
                                  Text(hint, style: Theme.of(context).textTheme.bodySmall),
                                if (!booking.recipient.isForSelf)
                                  Text(
                                    tr('bookings_list.for', {'displaySummary': booking.recipient.displaySummary}),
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
                              tr('bookings_list.fmt_title_city', {'title': booking.address.title, 'city': booking.address.city}),
                              style: Theme.of(context).textTheme.bodyMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            tr('bookings_list.fmt_amount_totalprice', {'totalPrice': booking.totalPrice.toStringAsFixed(2)}),
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      if (statusEnum == BookingStatus.serviceCompleted) ...[
                        const SizedBox(height: 6),
                        Text(
                          tr('bookings_list.payment_status', {'status': booking.paymentStatusLabel}),
                          key: const Key('booking_payment_status'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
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
                              label: Text(tr('bookings_list.track_booking')),
                            ),
                          if (!isTerminal) ShareBookingButton(booking: booking),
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
                              label: Text(tr('bookings_list.book_again')),
                            ),
                          if (booking.paymentStatus == 'Payment Failed' && FeatureFlagService.instance.offerOnlinePayment)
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
                              label: Text(tr('bookings_list.retry_payment')),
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
                            label: Text(tr('bookings_list.receipt')),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                ReportIssueSheet.show(context, booking),
                            icon: const Icon(Icons.report_problem_outlined,
                                size: 16),
                            label: Text(tr('bookings_list.report_issue')),
                          ),
                          if (statusEnum == BookingStatus.serviceCompleted) ...[
                            OutlinedButton.icon(
                              onPressed: () => WarrantyClaimSheet.show(context, booking),
                              icon: const Icon(Icons.verified_outlined, size: 16, color: FixKaroDesignSystem.successGreen),
                              label: Text(tr('bookings_list.claim_warranty'), style: TextStyle(color: FixKaroDesignSystem.successGreen)),
                            ),
                            if (booking.review != null)
                              Chip(
                                avatar: const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                                label: Text(tr('bookings_list.rated', {'rating': booking.review!.rating})),
                              )
                            else
                              OutlinedButton.icon(
                                onPressed: () => RatingReviewDialog.show(context, booking),
                                icon: const Icon(Icons.star_outline_rounded, size: 16),
                                label: Text(tr('bookings_list.rate_service')),
                              ),
                          ] else ...[
                            if (statusEnum.canBeRescheduled)
                              TextButton(
                                onPressed: () =>
                                    _showRescheduleModal(context, booking),
                                child: Text(tr('bookings_list.reschedule')),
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
                                child: Text(tr('bookings_list.cancel')),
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
