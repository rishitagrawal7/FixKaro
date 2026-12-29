import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../booking/data/cash_payment_recorder.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../../features/profile/data/profile_repository.dart';
import '../views/customer_web_auth_modal.dart';
import '../views/customer_web_booking_details_modal.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../widgets/dimensional_3d_card.dart';
import '../../../../core/services/localization_service.dart';
import '../../../../core/l10n/status_labels.dart';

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
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSyncing = false;
        _syncError = tr('web.my_bookings.failed_to_sync_latest_bookings');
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
        return const Color(0xFF2563EB);
      case BookingStatus.onTheWay:
      case BookingStatus.arrived:
      case BookingStatus.serviceStarted:
        return FixKaroDesignSystem.brandOrange;
      case BookingStatus.serviceCompleted:
        return FixKaroDesignSystem.successGreen;
      case BookingStatus.cancelled:
      case BookingStatus.failed:
      case BookingStatus.noProfessionalAvailable:
        return FixKaroDesignSystem.errorRose;
    }
  }

  IconData _getStatusIcon(BookingStatus status) {
    switch (status) {
      case BookingStatus.pending:
      case BookingStatus.searchingForProfessional:
      case BookingStatus.reassigning:
        return Icons.hourglass_top_rounded;
      case BookingStatus.confirmed:
        return Icons.check_circle_outline_rounded;
      case BookingStatus.professionalAssigned:
      case BookingStatus.professionalAccepted:
        return Icons.person_pin_circle_rounded;
      case BookingStatus.onTheWay:
        return Icons.directions_bike_rounded;
      case BookingStatus.arrived:
        return Icons.home_repair_service_rounded;
      case BookingStatus.serviceStarted:
        return Icons.engineering_rounded;
      case BookingStatus.serviceCompleted:
        return Icons.verified_rounded;
      case BookingStatus.cancelled:
      case BookingStatus.failed:
      case BookingStatus.noProfessionalAvailable:
        return Icons.cancel_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);

    return ValueListenableBuilder<bool>(
      valueListenable: ProfileRepository.instance.isLoggedInNotifier,
      builder: (context, isLoggedIn, _) {
        if (!isLoggedIn) {
          return CustomerWebResponsiveContainer(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
            child: Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Dimensional3DCard(
                    elevation: 3,
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.all(32),
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: FixKaroDesignSystem.hero3DGradient,
                            shape: BoxShape.circle,
                            boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
                          ),
                          child: const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 40),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          tr('web.my_bookings.log_in_to_view_your'),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                            letterSpacing: -0.3,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr('web.my_bookings.track_active_repairs_view_booking'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 13, height: 1.4),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => CustomerWebAuthModal.show(context),
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: Text(tr('web.my_bookings.log_in_now'), style: TextStyle(fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: FixKaroDesignSystem.brandOrange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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
              padding: EdgeInsets.symmetric(
                vertical: isMobile ? 14 : 24,
                horizontal: isMobile ? 12 : 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Page Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 10,
                              runSpacing: 6,
                              children: [
                                Text(
                                  tr('web.my_bookings.my_service_bookings'),
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: FixKaroDesignSystem.brandNavy,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                if (activeBookings.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: FixKaroDesignSystem.brandOrange,
                                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                                      boxShadow: [
                                        BoxShadow(
                                          color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      tr('web.my_bookings.active', {'activeBookingsCount': activeBookings.length}),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr('web.my_bookings.track_live_progress_review_invoices'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Tooltip(
                        message: tr('web.my_bookings.sync_latest_status'),
                        child: InkWell(
                          onTap: _isSyncing ? null : _handleSync,
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.heroSurface,
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                              boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                            ),
                            child: const Icon(Icons.refresh_rounded, color: FixKaroDesignSystem.brandOrange, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_syncError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, size: 16, color: FixKaroDesignSystem.errorRose),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _syncError!,
                              style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _syncError = null),
                            child: const Icon(Icons.close, size: 16, color: FixKaroDesignSystem.errorRose),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // 3D Segmented Tab Bar
                  Container(
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.ivoryMist,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: TabBar(
                      controller: _tabController,
                      isScrollable: isMobile,
                      tabAlignment: isMobile ? TabAlignment.start : TabAlignment.fill,
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicator: BoxDecoration(
                        color: FixKaroDesignSystem.brandNavy,
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        boxShadow: [
                          BoxShadow(
                            color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      labelColor: Colors.white,
                      unselectedLabelColor: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.7),
                      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      tabs: [
                        Tab(text: tr('web.my_bookings.active_2')),
                        Tab(text: tr('web.my_bookings.upcoming')),
                        Tab(text: tr('completed')),
                        Tab(text: tr('web.my_bookings.all_bookings')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Tab View Content
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildBookingsList(activeBookings, isMobile: isMobile),
                        _buildBookingsList(upcomingBookings, isMobile: isMobile),
                        _buildBookingsList(completedBookings, isMobile: isMobile),
                        _buildBookingsList(allBookings, isMobile: isMobile),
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

  Widget _buildBookingsList(List<BookingModel> bookings, {required bool isMobile}) {
    if (bookings.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Dimensional3DCard(
              elevation: 1,
              backgroundColor: Colors.white,
              padding: const EdgeInsets.all(28),
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      shape: BoxShape.circle,
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Icon(Icons.inbox_rounded, size: 44, color: FixKaroDesignSystem.brandNavy),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    tr('web.my_bookings.no_bookings_in_this_tab'),
                    style: TextStyle(
                      color: FixKaroDesignSystem.brandNavy,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr('web.my_bookings.need_a_home_repair_browse'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: widget.onBrowseServices,
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(tr('web.my_bookings.book_a_service'), style: TextStyle(fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroDesignSystem.brandOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: bookings.length,
      itemBuilder: (context, index) {
        final booking = bookings[index];
        final statusColor = _getStatusColor(booking.status);
        final statusEnum = BookingStatusX.fromString(booking.status);
        final statusIcon = _getStatusIcon(statusEnum);
        final workerName = booking.assignedProfessional?.name;

        return Dimensional3DCard(
          elevation: 2.5,
          margin: const EdgeInsets.only(bottom: 16),
          padding: EdgeInsets.all(isMobile ? 14 : 18),
          backgroundColor: Colors.white,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row with Service, Price & Badges
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  GestureDetector(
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
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.heroSurface,
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                            border: Border.all(color: FixKaroDesignSystem.cardBorder),
                          ),
                          child: const Icon(
                            Icons.build_circle_outlined,
                            color: FixKaroDesignSystem.brandNavy,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: isMobile ? 210 : 380),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                booking.service.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: FixKaroDesignSystem.brandNavy,
                                ),
                              ),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 4,
                                children: [
                                  Text(
                                    tr('web.my_bookings.booking', {'displayReference': booking.displayReference}),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: FixKaroDesignSystem.mutedBrown,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () {
                                      Clipboard.setData(ClipboardData(text: booking.id));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(tr('web.my_bookings.booking_id_copied_to_clipboard'))),
                                      );
                                    },
                                    child: const Icon(Icons.copy_rounded, size: 12, color: FixKaroDesignSystem.mutedBrown),
                                  ),
                                  const Icon(Icons.open_in_new_rounded, size: 12, color: FixKaroDesignSystem.brandOrange),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Price & Status Badges
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Authoritative Price
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.heroSurface,
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                          border: Border.all(color: FixKaroDesignSystem.cardBorder),
                        ),
                        child: Text(
                          tr('web.my_bookings.text', {'totalPrice': booking.totalPrice.toStringAsFixed(2)}),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                      ),
                      // Payment Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: booking.paymentStatus == 'Paid Online'
                              ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.12)
                              : FixKaroDesignSystem.brandOrange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                          border: Border.all(
                            color: booking.paymentStatus == 'Paid Online'
                                ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.3)
                                : FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          booking.paymentStatusLabel.toUpperCase(),
                          style: TextStyle(
                            color: booking.paymentStatus == 'Paid Online'
                                ? FixKaroDesignSystem.successGreen
                                : FixKaroDesignSystem.brandOrange,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      // Status Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                          border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(statusIcon, size: 12, color: statusColor),
                            const SizedBox(width: 4),
                            Text(
                              statusEnum.label.toUpperCase(),
                              style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // Active Booking Progress Indicator
              if (!statusEnum.isTerminal) ...[
                const SizedBox(height: 12),
                _buildMiniProgressTracker(statusEnum),
              ],

              const Divider(color: FixKaroDesignSystem.cardBorder, height: 20),

              // Details Grid (Date/Time, Address)
              if (isMobile)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildDetailItem(
                      Icons.calendar_today_rounded,
                      '${booking.date.day}/${booking.date.month}/${booking.date.year} (${timeSlotLabel(booking.timeSlot)})',
                    ),
                    const SizedBox(height: 6),
                    _buildDetailItem(
                      Icons.location_on_outlined,
                      booking.address.fullAddress,
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: _buildDetailItem(
                        Icons.calendar_today_rounded,
                        '${booking.date.day}/${booking.date.month}/${booking.date.year} (${timeSlotLabel(booking.timeSlot)})',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildDetailItem(
                        Icons.location_on_outlined,
                        booking.address.fullAddress,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 12),

              // Worker assignment & Action Buttons
              if (isMobile) ...[
                if (workerName != null)
                  Row(
                    children: [
                      const CircleAvatar(
                        radius: 12,
                        backgroundColor: FixKaroDesignSystem.brandNavy,
                        child: Icon(Icons.person, size: 14, color: Colors.white),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('web.my_bookings.specialist', {'workerName': workerName}),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: FixKaroDesignSystem.brandNavy,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (!statusEnum.isTerminal)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.hourglass_top_rounded, size: 12, color: FixKaroDesignSystem.warningAmber),
                          SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              tr('web.my_bookings.matching_specialist'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: FixKaroDesignSystem.warningAmber,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _buildActionButtons(booking, statusEnum),
                ),
              ] else ...[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (workerName != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircleAvatar(
                            radius: 12,
                            backgroundColor: FixKaroDesignSystem.brandNavy,
                            child: Icon(Icons.person, size: 14, color: Colors.white),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            tr('web.my_bookings.specialist', {'workerName': workerName}),
                            style: const TextStyle(
                              color: FixKaroDesignSystem.brandNavy,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      )
                    else if (!statusEnum.isTerminal)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.hourglass_top_rounded, size: 12, color: FixKaroDesignSystem.warningAmber),
                            SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                tr('web.my_bookings.matching_specialist'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: FixKaroDesignSystem.warningAmber,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      const SizedBox.shrink(),

                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      children: _buildActionButtons(booking, statusEnum),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildActionButtons(BookingModel booking, BookingStatus statusEnum) {
    return [
      if (!statusEnum.isTerminal) ...[
        if (!booking.isPaymentSettled && !CashPaymentRecorder.blocksOnlinePayment(booking.id))
          OutlinedButton.icon(
            onPressed: () => widget.onPayBooking?.call(booking),
            icon: const Icon(Icons.payment_rounded, size: 14),
            label: Text(tr(FeatureFlagService.instance.offerOnlinePayment ? 'web.my_bookings.pay_now' : 'web.my_bookings.how_to_pay')),
            style: OutlinedButton.styleFrom(
              foregroundColor: FixKaroDesignSystem.successGreen,
              side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
            ),
          ),
        OutlinedButton.icon(
          onPressed: () => widget.onChatBooking?.call(booking),
          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 14),
          label: Text(tr('web.my_bookings.chat')),
          style: OutlinedButton.styleFrom(
            foregroundColor: FixKaroDesignSystem.brandNavy,
            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
          ),
        ),
        ElevatedButton.icon(
          onPressed: () => widget.onTrackBooking?.call(booking),
          icon: const Icon(Icons.near_me_rounded, size: 14),
          label: Text(tr('web.my_bookings.track_live')),
          style: ElevatedButton.styleFrom(
            backgroundColor: FixKaroDesignSystem.brandOrange,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
            elevation: 0,
          ),
        ),
      ],
      if (statusEnum == BookingStatus.serviceCompleted) ...[
        OutlinedButton.icon(
          onPressed: () => widget.onPayBooking?.call(booking),
          icon: const Icon(Icons.receipt_outlined, size: 14),
          label: Text(booking.isPaymentSettled || CashPaymentRecorder.blocksOnlinePayment(booking.id)
              ? tr('web.my_bookings.receipt')
              : tr(FeatureFlagService.instance.offerOnlinePayment ? 'web.my_bookings.pay_now' : 'web.my_bookings.how_to_pay')),
          style: OutlinedButton.styleFrom(
            foregroundColor: booking.isPaymentSettled || CashPaymentRecorder.blocksOnlinePayment(booking.id)
                ? FixKaroDesignSystem.brandNavy
                : FixKaroDesignSystem.successGreen,
            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
          ),
        ),
        if (booking.review != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
              border: Border.all(color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star_rounded, size: 14, color: FixKaroDesignSystem.warningAmber),
                const SizedBox(width: 4),
                Text(
                  tr('web.my_bookings.rated', {'rating': booking.review!.rating.toStringAsFixed(1)}),
                  style: const TextStyle(
                    color: FixKaroDesignSystem.brandNavy,
                    fontSize: 11,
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
            label: Text(tr('web.my_bookings.rate_fix')),
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroDesignSystem.warningAmber,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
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
          label: Text(tr('web.my_bookings.book_again')),
          style: ElevatedButton.styleFrom(
            backgroundColor: FixKaroDesignSystem.brandNavy,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
            elevation: 0,
          ),
        ),
    ];
  }

  Widget _buildDetailItem(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: FixKaroDesignSystem.brandOrange),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: FixKaroDesignSystem.brandNavy,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniProgressTracker(BookingStatus status) {
    int activeIdx = 0;
    switch (status) {
      case BookingStatus.pending:
      case BookingStatus.confirmed:
      case BookingStatus.searchingForProfessional:
      case BookingStatus.reassigning:
        activeIdx = 0;
        break;
      case BookingStatus.professionalAssigned:
      case BookingStatus.professionalAccepted:
        activeIdx = 1;
        break;
      case BookingStatus.onTheWay:
      case BookingStatus.arrived:
      case BookingStatus.serviceStarted:
        activeIdx = 2;
        break;
      case BookingStatus.serviceCompleted:
        activeIdx = 3;
        break;
      default:
        activeIdx = 0;
    }

    final steps = [tr('web.my_bookings.step_confirmed'), tr('web.my_bookings.step_assigned'), tr('web.my_bookings.step_in_progress'), tr('completed')];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.ivoryMist,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
        border: Border.all(color: FixKaroDesignSystem.cardBorder.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: FixKaroDesignSystem.brandOrange,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    tr('web.my_bookings.status', {'steps': steps[activeIdx]}),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                ],
              ),
              Text(
                tr('web.my_bookings.step_of', {'activeIdx': activeIdx + 1, 'stepsCount': steps.length}),
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: FixKaroDesignSystem.mutedBrown,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: List.generate(steps.length, (i) {
              final isDoneOrCurrent = i <= activeIdx;
              return Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: i < steps.length - 1 ? 4 : 0),
                  decoration: BoxDecoration(
                    color: isDoneOrCurrent ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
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
