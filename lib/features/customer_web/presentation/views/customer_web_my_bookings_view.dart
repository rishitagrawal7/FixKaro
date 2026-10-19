import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../../features/profile/data/profile_repository.dart';
import '../views/customer_web_auth_modal.dart';
import '../views/customer_web_booking_details_modal.dart';
import '../widgets/customer_web_responsive_container.dart';

class CustomerWebMyBookingsView extends StatefulWidget {
  final ValueChanged<BookingModel>? onTrackBooking;
  final ValueChanged<BookingModel>? onChatBooking;
  final ValueChanged<BookingModel>? onPayBooking;
  final ValueChanged<BookingModel>? onRateBooking;
  final ValueChanged<PopularService>? onRebook;
  final VoidCallback? onBrowseServices;

  const CustomerWebMyBookingsView({
    super.key,
    this.onTrackBooking,
    this.onChatBooking,
    this.onPayBooking,
    this.onRateBooking,
    this.onRebook,
    this.onBrowseServices,
  });

  @override
  State<CustomerWebMyBookingsView> createState() => _CustomerWebMyBookingsViewState();
}

class _CustomerWebMyBookingsViewState extends State<CustomerWebMyBookingsView>
    with SingleTickerProviderStateMixin {
  final BookingRepository _bookingRepository = BookingRepository.instance;
  late TabController _tabController;
  bool _isSyncing = false;
  String? _syncError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    // Auto-sync from backend on open so the list is always fresh
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ProfileRepository.instance.isLoggedInNotifier.value) {
        _handleSync();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _handleSync() async {
    if (_isSyncing) return;
    setState(() {
      _isSyncing = true;
      _syncError = null;
    });

    try {
      await _bookingRepository.syncBookingsFromBackend();
      if (!mounted) return;
      setState(() => _isSyncing = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSyncing = false;
        _syncError = 'Failed to sync latest bookings from server.';
      });
    }
  }

  Color _getStatusColor(String statusRaw) {
    final status = BookingStatusX.fromString(statusRaw);
    switch (status) {
      case BookingStatus.pending:
      case BookingStatus.searchingForProfessional:
      case BookingStatus.reassigning:
        return FixKaroDesignSystem.warningAmber;
      case BookingStatus.confirmed:
      case BookingStatus.professionalAssigned:
      case BookingStatus.professionalAccepted:
        return FixKaroDesignSystem.successGreen;
      case BookingStatus.onTheWay:
      case BookingStatus.arrived:
      case BookingStatus.serviceStarted:
        return FixKaroTheme.softFawn;
      case BookingStatus.serviceCompleted:
        return FixKaroDesignSystem.successGreen;
      case BookingStatus.cancelled:
      case BookingStatus.failed:
      case BookingStatus.noProfessionalAvailable:
        return FixKaroDesignSystem.errorRose;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ProfileRepository.instance.isLoggedInNotifier,
      builder: (context, isLoggedIn, _) {
        if (!isLoggedIn) {
          return CustomerWebResponsiveContainer(
            padding: const EdgeInsets.symmetric(vertical: 80, horizontal: 20),
            child: Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      shape: BoxShape.circle,
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Icon(Icons.lock_outline_rounded, color: FixKaroTheme.carbonBlack, size: 48),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Log In to View Your Bookings',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Track active repairs, view booking history, and chat with your assigned technicians.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => CustomerWebAuthModal.show(context),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Log In Now'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroTheme.carbonBlack,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ValueListenableBuilder<List<BookingModel>>(
          valueListenable: _bookingRepository.bookingsNotifier,
          builder: (context, allBookings, _) {
            final activeBookings = allBookings
                .where((b) => !BookingStatusX.fromString(b.status).isTerminal)
                .toList();
            final upcomingBookings = allBookings.where((b) {
              final s = BookingStatusX.fromString(b.status);
              return s == BookingStatus.confirmed ||
                  s == BookingStatus.pending ||
                  s == BookingStatus.professionalAssigned;
            }).toList();
            final completedBookings = allBookings
                .where((b) => BookingStatusX.fromString(b.status) == BookingStatus.serviceCompleted)
                .toList();

            return CustomerWebResponsiveContainer(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'My Service Bookings',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: FixKaroTheme.carbonBlack,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Track live progress, review invoices, and manage bookings.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _isSyncing ? null : _handleSync,
                        icon: _isSyncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroTheme.softFawn),
                              )
                            : const Icon(Icons.refresh_rounded, color: FixKaroTheme.softFawn),
                        tooltip: 'Sync Bookings',
                      ),
                    ],
                  ),
                  if (_syncError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, size: 16, color: FixKaroDesignSystem.errorRose),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(_syncError!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _syncError = null),
                            child: const Icon(Icons.close, size: 16, color: FixKaroDesignSystem.errorRose),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // Tab Bar
                  Container(
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.cardSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      indicator: BoxDecoration(
                        color: FixKaroTheme.softFawn,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      labelColor: FixKaroTheme.carbonBlack,
                      unselectedLabelColor: FixKaroTheme.mutedText,
                      labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      tabs: const [
                        Tab(text: 'Active'),
                        Tab(text: 'Upcoming'),
                        Tab(text: 'Completed'),
                        Tab(text: 'All Bookings'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Tab View Content
                  SizedBox(
                    height: 540,
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildBookingsList(activeBookings),
                        _buildBookingsList(upcomingBookings),
                        _buildBookingsList(completedBookings),
                        _buildBookingsList(allBookings),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBookingsList(List<BookingModel> bookings) {
    if (bookings.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_rounded, size: 56, color: FixKaroTheme.mutedText.withValues(alpha: 0.4)),
            const SizedBox(height: 14),
            const Text(
              'No bookings in this tab',
              style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Need a home repair? Browse our catalog and book an expert today.',
              style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: widget.onBrowseServices,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Book a Service'),
              style: OutlinedButton.styleFrom(
                foregroundColor: FixKaroTheme.carbonBlack,
                side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: bookings.length,
      itemBuilder: (context, index) {
        final booking = bookings[index];
        final statusColor = _getStatusColor(booking.status);
        final statusEnum = BookingStatusX.fromString(booking.status);
        final workerName = booking.assignedProfessional?.name;

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.cardSurface,
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
            border: Border.all(color: FixKaroDesignSystem.cardBorder),
            boxShadow: [
              BoxShadow(
                color: FixKaroTheme.carbonBlack.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => CustomerWebBookingDetailsModal.show(
                        context,
                        booking: booking,
                        onTrack: widget.onTrackBooking,
                        onChat: widget.onChatBooking,
                        onPay: widget.onPayBooking,
                        onRate: widget.onRateBooking,
                        onRebook: widget.onRebook,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.heroSurface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                            ),
                            child: const Icon(Icons.build_circle_outlined, color: FixKaroTheme.carbonBlack, size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  booking.service.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                                ),
                                Text(
                                  'ID: ${booking.id}',
                                  style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.open_in_new_rounded, size: 14, color: FixKaroTheme.mutedText),
                          const SizedBox(width: 6),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: booking.paymentStatus == 'Paid Online'
                              ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.12)
                              : FixKaroTheme.softFawn.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: booking.paymentStatus == 'Paid Online'
                                ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.3)
                                : FixKaroTheme.softFawn.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          booking.paymentStatus.toUpperCase(),
                          style: TextStyle(
                            color: booking.paymentStatus == 'Paid Online'
                                ? FixKaroDesignSystem.successGreen
                                : FixKaroTheme.carbonBlack,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          statusEnum.displayName.toUpperCase(),
                          style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Divider(color: FixKaroDesignSystem.cardBorder, height: 24),

              // Details grid
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today, size: 14, color: FixKaroTheme.mutedText),
                        const SizedBox(width: 6),
                        Text(
                          '${booking.date.day}/${booking.date.month}/${booking.date.year} (${booking.timeSlot})',
                          style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 14, color: FixKaroTheme.mutedText),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            booking.address.fullAddress,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Worker assignment & Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (workerName != null)
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: FixKaroTheme.softFawn,
                          child: const Icon(Icons.person, size: 14, color: FixKaroTheme.carbonBlack),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Specialist: $workerName',
                          style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    )
                  else
                    Text(
                      'Matching specialist...',
                      style: TextStyle(color: FixKaroDesignSystem.warningAmber, fontSize: 12),
                    ),

                  // Action buttons
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      if (!statusEnum.isTerminal) ...[
                        if (booking.paymentStatus != 'Paid Online')
                          OutlinedButton.icon(
                            onPressed: () => widget.onPayBooking?.call(booking),
                            icon: const Icon(Icons.payment_rounded, size: 14),
                            label: const Text('Pay Now'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: FixKaroDesignSystem.successGreen,
                              side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => widget.onChatBooking?.call(booking),
                          icon: const Icon(Icons.chat_bubble_outline, size: 14),
                          label: const Text('Chat'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: FixKaroTheme.carbonBlack,
                            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => widget.onTrackBooking?.call(booking),
                          icon: const Icon(Icons.near_me_rounded, size: 14),
                          label: const Text('Track Live'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroTheme.softFawn,
                            foregroundColor: FixKaroTheme.carbonBlack,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            elevation: 0,
                          ),
                        ),
                      ],
                      if (statusEnum == BookingStatus.serviceCompleted) ...[
                        OutlinedButton.icon(
                          onPressed: () => widget.onPayBooking?.call(booking),
                          icon: const Icon(Icons.receipt_outlined, size: 14),
                          label: Text(booking.paymentStatus == 'Paid Online' ? 'Receipt' : 'Pay Now'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: booking.paymentStatus == 'Paid Online'
                                ? FixKaroTheme.mutedText
                                : FixKaroDesignSystem.successGreen,
                            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                        ),
                        if (booking.review != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, size: 14, color: FixKaroDesignSystem.warningAmber),
                                const SizedBox(width: 4),
                                Text(
                                  '${booking.review!.rating.toStringAsFixed(1)} ★ Rated',
                                  style: const TextStyle(
                                    color: FixKaroTheme.carbonBlack,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ElevatedButton.icon(
                            onPressed: () => widget.onRateBooking?.call(booking),
                            icon: const Icon(Icons.star_outline_rounded, size: 14),
                            label: const Text('Rate Fix'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: FixKaroDesignSystem.warningAmber,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              elevation: 0,
                            ),
                          ),
                      ],
                      if (statusEnum.isTerminal && widget.onRebook != null)
                        ElevatedButton.icon(
                          onPressed: () {
                            final svc = _resolveService(booking);
                            widget.onRebook?.call(svc);
                          },
                          icon: const Icon(Icons.replay_rounded, size: 14),
                          label: const Text('Book Again'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroTheme.softFawn,
                            foregroundColor: FixKaroTheme.carbonBlack,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            elevation: 0,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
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
}
