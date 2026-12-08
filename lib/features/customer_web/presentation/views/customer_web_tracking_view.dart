import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';

import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/data/tracking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/booking/presentation/booking_receipt_dialog.dart';
import 'customer_web_booking_details_modal.dart';
import 'customer_web_support_modal.dart';
import '../../../booking/presentation/extra_work_quotes_card.dart';
import '../../../booking/presentation/job_photos_card.dart';
import '../../../booking/presentation/safety_sheet.dart';
import '../../../booking/presentation/pay_online.dart';
import '../widgets/customer_web_responsive_container.dart';

class CustomerWebTrackingView extends StatefulWidget {
  final BookingModel? initialBooking;
  final ValueChanged<BookingModel>? onOpenChat;
  final VoidCallback? onBackToBookings;
  final ValueChanged<BookingModel>? onRateBooking;

  const CustomerWebTrackingView({
    super.key,
    this.initialBooking,
    this.onOpenChat,
    this.onBackToBookings,
    this.onRateBooking,
  });

  @override
  State<CustomerWebTrackingView> createState() => _CustomerWebTrackingViewState();
}

class _CustomerWebTrackingViewState extends State<CustomerWebTrackingView> {
  final BookingRepository _bookingRepository = BookingRepository.instance;
  final WorkerTrackingRepository _trackingRepo = WorkerTrackingRepository.instance;
  BookingModel? _activeBooking;
  String? _startJobOtp;
  String? _completionPin;
  bool _isRefreshing = false;
  bool _isConfirming = false;
  String? _refreshError;

  Timer? _trackingPollingTimer;
  final ValueNotifier<int> _pollTick = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _resolveActiveBooking();
    _bookingRepository.bookingsNotifier.addListener(_onBookingsChanged);
    _startTrackingPolling();
  }

  @override
  void didUpdateWidget(CustomerWebTrackingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialBooking?.id != widget.initialBooking?.id) {
      _resolveActiveBooking();
    }
  }

  @override
  void dispose() {
    _trackingPollingTimer?.cancel();
    _pollTick.dispose();
    _trackingRepo.stopTrackingSession();
    _bookingRepository.bookingsNotifier.removeListener(_onBookingsChanged);
    super.dispose();
  }

  void _onBookingsChanged() {
    if (!mounted) return;
    _resolveActiveBooking();
  }

  void _resolveActiveBooking() {
    final bookings = _bookingRepository.bookingsNotifier.value;
    final targetId = widget.initialBooking?.id ?? _activeBooking?.id;

    BookingModel? resolved;

    if (targetId != null) {
      final match = bookings.where((b) => b.id == targetId).firstOrNull;
      if (match != null) {
        resolved = match;
      }
    }

    if (resolved == null) {
      final activeList = bookings.where((b) => !b.statusEnum.isTerminal).toList();
      resolved = widget.initialBooking ?? (activeList.isNotEmpty ? activeList.first : null);
    }

    if (!identical(resolved, _activeBooking)) {
      if (mounted) {
        setState(() => _activeBooking = resolved);
      } else {
        _activeBooking = resolved;
      }
    }
  }

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;
    setState(() { _isRefreshing = true; _refreshError = null; });
    try {
      await _bookingRepository.syncBookingsFromBackend();
    } catch (_) {
      if (mounted) setState(() => _refreshError = 'Could not refresh status. Check your connection.');
    }
    if (mounted) setState(() => _isRefreshing = false);
  }

  // ---- GPS Tracking ----

  void _startTrackingPolling() {
    _trackingPollingTimer?.cancel();
    final booking = _activeBooking;
    if (booking == null) return;
    final workerId = booking.assignedProfessional?.id ?? '';
    _trackingRepo.startTrackingSession(booking.id, workerId);
    _pollWorkerLocation(); // immediate first poll
    final isFlutterTest = const bool.fromEnvironment('FLUTTER_TEST') ||
        WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding');
    if (!isFlutterTest) {
      _trackingPollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (!mounted) return;
        _pollTick.value++;
        _pollWorkerLocation();
      });
    }
  }

  Future<void> _pollWorkerLocation() async {
    final booking = _activeBooking;
    if (booking == null) return;
    // Skip tracking for terminal statuses
    final statusEnum = BookingStatusX.fromString(booking.status);
    if (statusEnum.isTerminal || statusEnum == BookingStatus.serviceCompleted) {
      _trackingPollingTimer?.cancel();
      return;
    }
    try {
      final rawRes = await _bookingRepository.refreshLiveBooking(booking.id);
      if (rawRes == null || !mounted) return;
      final res = rawRes['data'] is Map<String, dynamic>
          ? rawRes['data'] as Map<String, dynamic>
          : rawRes;

      if (res['startJobOtp'] != null && res['startJobOtp'].toString().isNotEmpty) {
        if (mounted) setState(() => _startJobOtp = res['startJobOtp'].toString());
      }
      if (res['completionPin'] != null && res['completionPin'].toString().isNotEmpty) {
        if (mounted) setState(() => _completionPin = res['completionPin'].toString());
      }

      final serverStatusStr = res['bookingStatus'] as String?;
      if (serverStatusStr != null) {
        final serverStatus = BookingStatusX.fromString(serverStatusStr);
        if (serverStatus == BookingStatus.serviceCompleted || serverStatus == BookingStatus.cancelled) {
          _trackingPollingTimer?.cancel();
          _trackingRepo.stopTrackingSession();
          return;
        }
      }

      final workerLoc = (res['workerLocation'] ?? res['lastKnownLocation']) as Map<String, dynamic>?;
      if (workerLoc != null &&
          workerLoc['latitude'] != null &&
          workerLoc['longitude'] != null) {
        final isStale = workerLoc['isStale'] == true;
        final updatedAtStr = workerLoc['updatedAt'] as String? ?? res['lastUpdatedAt'] as String?;
        final timestamp = updatedAtStr != null ? DateTime.tryParse(updatedAtStr) ?? DateTime.now() : DateTime.now();

        _trackingRepo.updateRealLocation(TrackingLocation(
          latitude: (workerLoc['latitude'] as num).toDouble(),
          longitude: (workerLoc['longitude'] as num).toDouble(),
          accuracy: (workerLoc['accuracy'] as num?)?.toDouble() ?? 10.0,
          heading: (workerLoc['heading'] as num?)?.toDouble() ?? 0.0,
          speed: (workerLoc['speed'] as num?)?.toDouble() ?? 0.0,
          timestamp: timestamp,
          isOnline: !isStale,
          status: isStale ? TrackingStatusState.stale : TrackingStatusState.live,
        ));
      } else {
        // Backend responded but no location data yet
        if (_trackingRepo.locationNotifier.value == null) {
          _trackingRepo.statusNotifier.value = TrackingStatusState.unavailable;
        }
      }
    } catch (_) {
      // Swallow; don't surface polling errors to user
    }
  }

  // ---- Live Map Widget ----

  Widget _buildLiveMapSection(BookingModel booking) {
    return ValueListenableBuilder<TrackingStatusState>(
      valueListenable: _trackingRepo.statusNotifier,
      builder: (context, status, _) {
        return ValueListenableBuilder<TrackingLocation?>(
          valueListenable: _trackingRepo.locationNotifier,
          builder: (context, location, _) {
            return _buildMapFrame(booking, status, location);
          },
        );
      },
    );
  }

  Widget _buildMapFrame(BookingModel booking, TrackingStatusState status, TrackingLocation? location) {
    final bool hasValidLocation = location != null && location.isValid;
    final workerName = booking.assignedProfessional?.name ?? 'Specialist';

    Widget mapContent;
    if (hasValidLocation && status != TrackingStatusState.offline && status != TrackingStatusState.unavailable) {
      // Show lat/lng info panel (google_maps_flutter requires platform view; show coordinate card on web)
      mapContent = _buildCoordinateMapCard(location, workerName, status);
    } else if (status == TrackingStatusState.offline) {
      mapContent = _buildMapPlaceholder(
        icon: Icons.wifi_off_rounded,
        label: '$workerName is currently offline',
        sublabel: 'Location will resume when specialist is back online',
        color: FixKaroDesignSystem.warningAmber,
      );
    } else if (status == TrackingStatusState.connecting) {
      mapContent = _buildMapPlaceholder(
        icon: Icons.radar_rounded,
        label: 'Connecting to live location...',
        sublabel: 'Establishing GPS connection with your specialist',
        color: FixKaroDesignSystem.brandNavy,
      );
    } else {
      mapContent = _buildMapPlaceholder(
        icon: Icons.location_off_rounded,
        label: 'Live location not available',
        sublabel: 'Specialist location will appear here once en route',
        color: const Color(0xFF64748B),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.location_on_rounded, size: 15, color: FixKaroDesignSystem.brandNavy),
            const SizedBox(width: 5),
            const Text(
              'Live GPS Tracking',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: _statusColor(status).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _statusColor(status).withValues(alpha: 0.3)),
              ),
              child: Text(
                status.displayName,
                style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: _statusColor(status)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 200,
            width: double.infinity,
            child: mapContent,
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Color _statusColor(TrackingStatusState status) {
    switch (status) {
      case TrackingStatusState.live:
        return FixKaroDesignSystem.successGreen;
      case TrackingStatusState.recent:
        return FixKaroDesignSystem.brandNavy;
      case TrackingStatusState.stale:
        return FixKaroDesignSystem.warningAmber;
      case TrackingStatusState.offline:
        return FixKaroDesignSystem.errorRose;
      case TrackingStatusState.connecting:
        return FixKaroDesignSystem.brandNavy;
      case TrackingStatusState.unavailable:
        return const Color(0xFF64748B);
    }
  }

  Widget _buildCoordinateMapCard(TrackingLocation location, String workerName, TrackingStatusState status) {
    final lat = location.latitude.toStringAsFixed(5);
    final lng = location.longitude.toStringAsFixed(5);
    final speed = (location.speed * 3.6).toStringAsFixed(0); // m/s → km/h
    final accuracy = location.accuracy.toStringAsFixed(0);
    final freshnessSecs = DateTime.now().difference(location.timestamp).inSeconds;

    return Container(
      color: const Color(0xFFE8F5E9),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.brandNavy,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.two_wheeler_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workerName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroDesignSystem.brandNavy),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _statusColor(status),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          status == TrackingStatusState.live ? 'Live • Updated ${freshnessSecs}s ago' : status.displayName,
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _mapInfoChip(Icons.gps_fixed_rounded, '$lat, $lng', 'GPS Position'),
              _mapInfoChip(Icons.speed_rounded, '$speed km/h', 'Speed'),
              _mapInfoChip(Icons.my_location_rounded, '±${accuracy}m', 'Accuracy'),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Maps view requires Maps JS API key in web/index.html',
            style: const TextStyle(fontSize: 9, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _mapInfoChip(IconData icon, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: FixKaroDesignSystem.brandNavy),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
              Text(label, style: const TextStyle(fontSize: 9, color: Color(0xFF64748B))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMapPlaceholder({
    required IconData icon,
    required String label,
    required String sublabel,
    required Color color,
  }) {
    return Container(
      color: const Color(0xFFF8FAFC),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: color),
            const SizedBox(height: 10),
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                sublabel,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getStatusTitle(BookingStatus status) {
    switch (status) {
      case BookingStatus.searchingForProfessional:
      case BookingStatus.reassigning:
        return 'Matching Your Specialist...';
      case BookingStatus.professionalAssigned:
      case BookingStatus.professionalAccepted:
      case BookingStatus.confirmed:
        return 'Booking Confirmed - Specialist Assigned';
      case BookingStatus.onTheWay:
        return 'Specialist is On The Way';
      case BookingStatus.arrived:
        return 'Specialist Arrived at Doorstep';
      case BookingStatus.serviceStarted:
        return 'Repair In Progress';
      case BookingStatus.serviceCompleted:
        return 'Service Completed';
      case BookingStatus.cancelled:
        return 'Booking Cancelled';
      default:
        return status.displayName;
    }
  }

  String _getStatusSubtitle(BookingStatus status, BookingModel booking) {
    if (status == BookingStatus.onTheWay) {
      final eta = booking.assignedProfessional?.etaMinutes;
      return (eta != null && eta > 0)
          ? 'Estimated arrival: ~$eta minutes'
          : 'Your professional is on the way.';
    }
    if (status == BookingStatus.arrived) {
      return 'Technician is waiting at your doorstep/gate.';
    }
    if (status == BookingStatus.serviceStarted) {
      return 'Active diagnostic and service underway.';
    }
    return 'Service address: ${booking.address.fullAddress}';
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);

    if (_activeBooking == null) {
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
                child: const Icon(Icons.near_me_disabled_rounded, color: Color(0xFF64748B), size: 48),
              ),
              const SizedBox(height: 20),
              const Text(
                'No Active Service in Progress',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
              ),
              const SizedBox(height: 8),
              const Text(
                'You do not have any live bookings currently en route or in progress.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: widget.onBackToBookings,
                icon: const Icon(Icons.receipt_long_rounded, size: 18),
                label: const Text('View All Bookings'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.brandNavy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 2,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final booking = _activeBooking!;
    final statusEnum = BookingStatusX.fromString(booking.status);
    final workerName = booking.assignedProfessional?.name ?? 'Verified FixKaro Specialist';

    return CustomerWebResponsiveContainer(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header & Back & Refresh
          Row(
            children: [
              IconButton(
                onPressed: widget.onBackToBookings,
                icon: const Icon(Icons.arrow_back, color: Color(0xFF64748B)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Live Service Tracking',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: FixKaroDesignSystem.brandNavy),
                    ),
                    Text(
                      'Booking ${booking.displayReference}',
                      style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Safety',
                icon: const Icon(Icons.shield_outlined),
                onPressed: () => showSafetySheet(context, bookingId: booking.id),
              ),
              IconButton(
                tooltip: 'Refresh Status',
                onPressed: _isRefreshing ? null : _handleRefresh,
                icon: _isRefreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroDesignSystem.brandNavy),
                      )
                    : const Icon(Icons.refresh_rounded, color: FixKaroDesignSystem.brandNavy),
              ),
            ],
          ),
          if (_refreshError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                    child: Text(_refreshError!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _refreshError = null),
                    child: const Icon(Icons.close, size: 14, color: FixKaroDesignSystem.errorRose),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 28),

          // Main tracking container
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 4),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Service status banner
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: statusEnum == BookingStatus.serviceCompleted
                        ? const Color(0xFFF0FDF4)
                        : const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: statusEnum == BookingStatus.serviceCompleted
                          ? const Color(0xFF86EFAC)
                          : FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        statusEnum == BookingStatus.serviceCompleted
                            ? Icons.check_circle_rounded
                            : Icons.directions_car_filled_rounded,
                        color: statusEnum == BookingStatus.serviceCompleted
                            ? const Color(0xFF0D9488)
                            : FixKaroDesignSystem.brandOrange,
                        size: 28,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _getStatusTitle(statusEnum),
                              style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _getStatusSubtitle(statusEnum, booking),
                              style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Live GPS Map (hidden for completed/terminal bookings)
                if (statusEnum != BookingStatus.serviceCompleted && !statusEnum.isTerminal)
                  _buildLiveMapSection(booking),

                // Stepper Timeline
                _buildTimeline(booking),
                const SizedBox(height: 32),

                // Specialist Card & Actions
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 26,
                        backgroundColor: FixKaroDesignSystem.brandNavy,
                        child: Icon(Icons.person, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              workerName,
                              style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.verified, color: FixKaroDesignSystem.successGreen, size: 14),
                                const SizedBox(width: 4),
                                const Text(
                                  'FixKaro Certified Specialist',
                                  style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                                ),
                                const SizedBox(width: 10),
                                if ((booking.assignedProfessional?.rating ?? 0) > 0) ...[
                                  const Icon(Icons.star, color: FixKaroDesignSystem.warningAmber, size: 14),
                                  const SizedBox(width: 2),
                                  Text(
                                    booking.assignedProfessional!.rating.toStringAsFixed(1),
                                    style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!isMobile) ...[
                        OutlinedButton.icon(
                          onPressed: () => widget.onOpenChat?.call(booking),
                          icon: const Icon(Icons.chat_rounded, size: 16),
                          label: const Text('Open Chat'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: FixKaroDesignSystem.brandNavy,
                            side: BorderSide(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3)),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isMobile) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => widget.onOpenChat?.call(booking),
                      icon: const Icon(Icons.chat_rounded, size: 16),
                      label: const Text('Chat with Specialist'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroDesignSystem.brandNavy,
                        side: BorderSide(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],

                // Doorstep Verification Codes (Start OTP & Completion PIN)
                const SizedBox(height: 18),
                ExtraWorkQuotesCard(booking: booking, refresh: _pollTick),
                JobPhotosCard(booking: booking),
                if (!statusEnum.isTerminal && statusEnum != BookingStatus.serviceCompleted) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.18)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.verified_user_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                            SizedBox(width: 8),
                            Text(
                              'Service Verification Codes',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroDesignSystem.brandNavy),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: FixKaroDesignSystem.cardSurface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Start Service OTP',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _startJobOtp ?? booking.effectiveStartOtp,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 3,
                                        color: FixKaroDesignSystem.brandNavy,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'Share with pro on arrival',
                                      style: TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: FixKaroDesignSystem.cardSurface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Completion PIN',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _completionPin ?? booking.effectiveEndOtp,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 3,
                                        color: FixKaroDesignSystem.brandNavy,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'Share after work is done',
                                      style: TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],

                // Tracking Actions & Order Options
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (statusEnum == BookingStatus.arrived) ...[
                      ElevatedButton.icon(
                        onPressed: _isConfirming ? null : () async {
                          setState(() => _isConfirming = true);
                          final messenger = ScaffoldMessenger.of(context);
                          await BookingRepository.instance.confirmServiceStart(booking.id);
                          if (!mounted) return;
                          setState(() {
                            _isConfirming = false;
                            _activeBooking = _activeBooking?.copyWith(status: BookingStatus.serviceStarted.displayName);
                          });
                          messenger.showSnackBar(
                            const SnackBar(content: Text('Service started! Specialist is now executing the repair.')),
                          );
                        },
                        icon: _isConfirming
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text('Confirm Entry & Start Service'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.successGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ],
                    if (statusEnum == BookingStatus.serviceStarted) ...[
                      ElevatedButton.icon(
                        onPressed: _isConfirming ? null : () async {
                          setState(() => _isConfirming = true);
                          final messenger = ScaffoldMessenger.of(context);
                          await BookingRepository.instance.confirmServiceCompletion(booking.id);
                          if (!mounted) return;
                          setState(() {
                            _isConfirming = false;
                            _activeBooking = _activeBooking?.copyWith(status: BookingStatus.serviceCompleted.displayName);
                          });
                          messenger.showSnackBar(
                            const SnackBar(content: Text('Service marked completed! Thank you.')),
                          );
                          widget.onRateBooking?.call(booking);
                        },
                        icon: _isConfirming
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check_circle_rounded, size: 18),
                        label: const Text('Confirm Completion & Rate'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.brandNavy,
                          foregroundColor: Colors.white,
                          elevation: 2,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: () => CustomerWebBookingDetailsModal.show(context, booking: booking),
                      icon: const Icon(Icons.receipt_long_rounded, size: 16),
                      label: const Text('View Booking & Invoice Details'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroDesignSystem.brandNavy,
                        side: BorderSide(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                    if (statusEnum == BookingStatus.serviceCompleted) ...[
                      if (booking.paymentStatus != 'Paid Online' &&
                          booking.paymentStatus != 'Settled in Cash' &&
                          booking.paymentStatus != 'Paid via Cash') ...[
                        ElevatedButton.icon(
                          onPressed: () => payOnlineForBooking(
                            context,
                            booking,
                            onPaymentSuccess: () {
                              if (mounted) setState(() {});
                            },
                          ),
                          icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
                          label: Text('Pay ₹${booking.totalPrice.toStringAsFixed(0)} online'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroDesignSystem.brandOrange,
                            foregroundColor: Colors.white,
                            elevation: 2,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Confirm Cash Payment'),
                                content: Text('Confirm cash payment of ₹${booking.totalPrice.toStringAsFixed(0)} paid to specialist?'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                                  ElevatedButton(
                                    onPressed: () => Navigator.of(ctx).pop(true),
                                    style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.brandNavy, foregroundColor: Colors.white),
                                    child: const Text('Confirm'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true) {
                              _bookingRepository.updatePaymentStatus(
                                booking.id,
                                paymentStatus: 'Settled in Cash',
                                paymentMethod: 'Cash on Delivery',
                              );
                              _bookingRepository.recordCashPaymentOnBackend(booking.id, booking.totalPrice);
                              if (mounted) setState(() {});
                            }
                          },
                          icon: const Icon(Icons.money_rounded, size: 16),
                          label: const Text('Settle with Cash'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: FixKaroDesignSystem.brandNavy,
                            side: BorderSide(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3)),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          ),
                        ),
                      ],
                      ElevatedButton.icon(
                        onPressed: () => showDialog(
                          context: context,
                          builder: (ctx) => BookingReceiptDialog(booking: booking),
                        ),
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('Official GST Tax Invoice'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.brandNavy,
                          foregroundColor: Colors.white,
                          elevation: 2,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: () => CustomerWebSupportModal.show(context),
                      icon: const Icon(Icons.support_agent_rounded, size: 16),
                      label: const Text('FixKaro Help & Safety'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF64748B),
                        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildTimeline(BookingModel booking) {
    final statusEnum = BookingStatusX.fromString(booking.status);

    final steps = [
      {'title': 'Booking Placed', 'desc': 'Order confirmed on backend', 'done': true},
      {
        'title': 'Specialist Assigned',
        'desc': booking.assignedProfessional != null
            ? '${booking.assignedProfessional!.name} assigned'
            : 'Matching specialist',
        'done': booking.assignedProfessional != null ||
            statusEnum == BookingStatus.professionalAssigned ||
            statusEnum == BookingStatus.professionalAccepted ||
            statusEnum == BookingStatus.onTheWay ||
            statusEnum == BookingStatus.arrived ||
            statusEnum == BookingStatus.serviceStarted ||
            statusEnum == BookingStatus.serviceCompleted,
      },
      {
        'title': 'On The Way',
        'desc': 'Technician is en route to address',
        'done': statusEnum == BookingStatus.onTheWay ||
            statusEnum == BookingStatus.arrived ||
            statusEnum == BookingStatus.serviceStarted ||
            statusEnum == BookingStatus.serviceCompleted,
      },
      {
        'title': 'Doorstep Arrival & Repair',
        'desc': statusEnum == BookingStatus.arrived
            ? 'Specialist arrived at location'
            : (statusEnum == BookingStatus.serviceStarted
                ? 'Diagnostic & active repair underway'
                : 'Service execution'),
        'done': statusEnum == BookingStatus.arrived ||
            statusEnum == BookingStatus.serviceStarted ||
            statusEnum == BookingStatus.serviceCompleted,
      },
      {
        'title': 'Job Completed',
        'desc': 'Quality check & invoice generated',
        'done': statusEnum == BookingStatus.serviceCompleted,
      },
    ];

    return Column(
      children: List.generate(steps.length, (i) {
        final step = steps[i];
        final isDone = step['done'] as bool;
        final isLast = i == steps.length - 1;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDone ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardSurface,
                    border: Border.all(
                      color: isDone ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardBorder,
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: isDone
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : Text(
                            '${i + 1}',
                            style: const TextStyle(color: Color(0xFF64748B), fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
                if (!isLast)
                  Container(
                    width: 2,
                    height: 36,
                    color: isDone ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardBorder,
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step['title'] as String,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDone ? FixKaroDesignSystem.brandNavy : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    step['desc'] as String,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  if (!isLast) const SizedBox(height: 18),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}
