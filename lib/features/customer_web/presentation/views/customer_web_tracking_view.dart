import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/data/tracking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/booking/presentation/booking_receipt_dialog.dart';
import 'customer_web_booking_details_modal.dart';
import 'customer_web_support_modal.dart';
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
  bool _isRefreshing = false;
  bool _isConfirming = false;
  String? _refreshError;

  Timer? _trackingPollingTimer;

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

    // Only rebuild if the booking reference actually changed
    if (resolved?.id != _activeBooking?.id || resolved?.status != _activeBooking?.status) {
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
        if (mounted) _pollWorkerLocation();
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
      final rawRes = await _bookingRepository.fetchBookingTracking(booking.id);
      if (rawRes == null || !mounted) return;
      final res = rawRes['data'] is Map<String, dynamic>
          ? rawRes['data'] as Map<String, dynamic>
          : rawRes;

      final serverStatusStr = res['bookingStatus'] as String?;
      if (serverStatusStr != null) {
        final serverStatus = BookingStatus.values.firstWhere(
          (s) => s.name.toLowerCase() == serverStatusStr.toLowerCase(),
          orElse: () => BookingStatus.confirmed,
        );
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
        color: FixKaroTheme.softFawn,
      );
    } else {
      mapContent = _buildMapPlaceholder(
        icon: Icons.location_off_rounded,
        label: 'Live location not available',
        sublabel: 'Specialist location will appear here once en route',
        color: FixKaroTheme.mutedText,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.location_on_rounded, size: 15, color: FixKaroTheme.softFawn),
            const SizedBox(width: 5),
            const Text(
              'Live GPS Tracking',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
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
        return FixKaroTheme.softFawn;
      case TrackingStatusState.stale:
        return FixKaroDesignSystem.warningAmber;
      case TrackingStatusState.offline:
        return FixKaroDesignSystem.errorRose;
      case TrackingStatusState.connecting:
        return FixKaroTheme.softFawn;
      case TrackingStatusState.unavailable:
        return FixKaroTheme.mutedText;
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
                  color: FixKaroTheme.softFawn,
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
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroTheme.carbonBlack),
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
                          style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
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
            style: const TextStyle(fontSize: 9, color: FixKaroTheme.mutedText),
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
          Icon(icon, size: 11, color: FixKaroTheme.softFawn),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
              Text(label, style: const TextStyle(fontSize: 9, color: FixKaroTheme.mutedText)),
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
      color: FixKaroDesignSystem.heroSurface,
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
                style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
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
          : 'Estimated arrival: 15-20 minutes';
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
                child: const Icon(Icons.near_me_disabled_rounded, color: FixKaroTheme.mutedText, size: 48),
              ),
              const SizedBox(height: 20),
              const Text(
                'No Active Service in Progress',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
              ),
              const SizedBox(height: 8),
              const Text(
                'You do not have any live bookings currently en route or in progress.',
                textAlign: TextAlign.center,
                style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 14),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: widget.onBackToBookings,
                icon: const Icon(Icons.receipt_long_rounded, size: 18),
                label: const Text('View All Bookings'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroTheme.carbonBlack,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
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
                icon: const Icon(Icons.arrow_back, color: FixKaroTheme.mutedText),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Live Service Tracking',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: FixKaroTheme.carbonBlack),
                    ),
                    Text(
                      'Booking #${booking.id}',
                      style: const TextStyle(fontSize: 13, color: FixKaroTheme.softFawn, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh Status',
                onPressed: _isRefreshing ? null : _handleRefresh,
                icon: _isRefreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroTheme.softFawn),
                      )
                    : const Icon(Icons.refresh_rounded, color: FixKaroTheme.carbonBlack),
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
              color: FixKaroDesignSystem.cardSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
              boxShadow: [
                BoxShadow(
                  color: FixKaroTheme.carbonBlack.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Service status banner
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: FixKaroTheme.softFawn.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        statusEnum == BookingStatus.serviceCompleted
                            ? Icons.check_circle_rounded
                            : Icons.directions_car_filled_rounded,
                        color: FixKaroTheme.softFawn,
                        size: 28,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _getStatusTitle(statusEnum),
                              style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _getStatusSubtitle(statusEnum, booking),
                              style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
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
                    color: FixKaroDesignSystem.heroSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: FixKaroTheme.softFawn,
                        child: const Icon(Icons.person, color: FixKaroTheme.carbonBlack, size: 28),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              workerName,
                              style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.verified, color: FixKaroDesignSystem.successGreen, size: 14),
                                const SizedBox(width: 4),
                                const Text(
                                  'FixKaro Certified Specialist',
                                  style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                                ),
                                const SizedBox(width: 10),
                                const Icon(Icons.star, color: FixKaroDesignSystem.warningAmber, size: 14),
                                const SizedBox(width: 2),
                                Text(
                                  booking.assignedProfessional?.rating.toStringAsFixed(1) ?? '4.9',
                                  style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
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
                            foregroundColor: FixKaroTheme.carbonBlack,
                            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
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
                        foregroundColor: FixKaroTheme.carbonBlack,
                        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],

                // Doorstep Verification PIN
                if (!statusEnum.isTerminal && statusEnum != BookingStatus.serviceCompleted) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.pin_rounded, color: FixKaroTheme.carbonBlack, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Doorstep Verification PIN',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: FixKaroTheme.carbonBlack),
                              ),
                              const Text(
                                'Share this 4-digit code with your technician upon arrival to verify entry',
                                style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.cardSurface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: FixKaroDesignSystem.cardBorder),
                          ),
                          child: Text(
                            (booking.id.hashCode.abs() % 9000 + 1000).toString(),
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 2, color: FixKaroTheme.carbonBlack),
                          ),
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
                          await BookingRepository.instance.confirmServiceStart(booking.id);
                          if (!mounted) return;
                          setState(() {
                            _isConfirming = false;
                            _activeBooking = _activeBooking?.copyWith(status: BookingStatus.serviceStarted.displayName);
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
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
                          await BookingRepository.instance.confirmServiceCompletion(booking.id);
                          if (!mounted) return;
                          setState(() {
                            _isConfirming = false;
                            _activeBooking = _activeBooking?.copyWith(status: BookingStatus.serviceCompleted.displayName);
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Service marked completed! Thank you.')),
                          );
                          widget.onRateBooking?.call(booking);
                        },
                        icon: _isConfirming
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check_circle_rounded, size: 18),
                        label: const Text('Confirm Completion & Rate'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroTheme.carbonBlack,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: () => CustomerWebBookingDetailsModal.show(context, booking: booking),
                      icon: const Icon(Icons.receipt_long_rounded, size: 16),
                      label: const Text('View Booking & Invoice Details'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroTheme.carbonBlack,
                        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                    if (statusEnum == BookingStatus.serviceCompleted) ...[
                      ElevatedButton.icon(
                        onPressed: () => showDialog(
                          context: context,
                          builder: (ctx) => BookingReceiptDialog(booking: booking),
                        ),
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('Official GST Tax Invoice'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroTheme.carbonBlack,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: () => CustomerWebSupportModal.show(context),
                      icon: const Icon(Icons.support_agent_rounded, size: 16),
                      label: const Text('FixKaro Help & Safety'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroTheme.mutedText,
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
                            style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 10, fontWeight: FontWeight.bold),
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
                      color: isDone ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    step['desc'] as String,
                    style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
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
