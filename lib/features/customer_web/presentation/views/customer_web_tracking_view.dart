import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';

import '../../../../features/booking/data/booking_repository.dart';
import '../../../booking/data/cash_payment_recorder.dart';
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
import '../../../../core/services/localization_service.dart';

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

  late final CashPaymentRecorder _cashRecorder = CashPaymentRecorder(
    record: (id, amount, key) => _bookingRepository.recordCashPaymentOnBackend(id, amount, idempotencyKey: key),
    // Settled is whatever the server says once the professional has confirmed: ask for it, do not assume it
    onRecorded: (id) => unawaited(_bookingRepository.syncBookingsFromBackend()),
  );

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
      if (mounted) setState(() => _refreshError = tr('web.tracking.could_not_refresh_status_check'));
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
    final workerName = booking.assignedProfessional?.name ?? tr('web.tracking.specialist');

    Widget mapContent;
    if (hasValidLocation && status != TrackingStatusState.offline && status != TrackingStatusState.unavailable) {
      // Show lat/lng info panel (google_maps_flutter requires platform view; show coordinate card on web)
      mapContent = _buildCoordinateMapCard(location, workerName, status);
    } else if (status == TrackingStatusState.offline) {
      mapContent = _buildMapPlaceholder(
        icon: Icons.wifi_off_rounded,
        label: tr('web.tracking.is_currently_offline', {'workerName': workerName}),
        sublabel: tr('web.tracking.location_will_resume_when_specialist'),
        color: FixKaroDesignSystem.warningAmber,
      );
    } else if (status == TrackingStatusState.connecting) {
      mapContent = _buildMapPlaceholder(
        icon: Icons.radar_rounded,
        label: tr('web.tracking.connecting_to_live_location'),
        sublabel: tr('web.tracking.establishing_gps_connection_with_your'),
        color: FixKaroDesignSystem.brandNavy,
      );
    } else {
      mapContent = _buildMapPlaceholder(
        icon: Icons.location_off_rounded,
        label: tr('web.tracking.live_location_not_available'),
        sublabel: tr('web.tracking.specialist_location_will_appear_here'),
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
            Text(
              tr('web.tracking.live_gps_tracking'),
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
                status.label,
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
                          status == TrackingStatusState.live ? tr('web.tracking.live_updated_s_ago', {'freshnessSecs': freshnessSecs}) : status.label,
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
          TextButton.icon(
            onPressed: () => launchUrl(
              ApiConfig.mapsAt(lat, lng),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Icons.map_outlined, size: 16),
            label: Text(tr('web.tracking.open_in_google_maps')),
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
        return tr('web.tracking.matching_your_specialist');
      case BookingStatus.professionalAssigned:
      case BookingStatus.professionalAccepted:
        return tr('web.tracking.your_specialist_is_assigned');
      case BookingStatus.confirmed:
        return tr('booking_confirmed');
      case BookingStatus.onTheWay:
        return tr('web.tracking.specialist_is_on_the_way');
      case BookingStatus.arrived:
        return tr('web.tracking.specialist_arrived_at_doorstep');
      case BookingStatus.serviceStarted:
        return tr('web.tracking.repair_in_progress');
      case BookingStatus.serviceCompleted:
        return tr('web.tracking.service_completed');
      case BookingStatus.cancelled:
        return tr('web.tracking.booking_cancelled');
      default:
        return status.label;
    }
  }

  String _getStatusSubtitle(BookingStatus status, BookingModel booking) {
    if (status == BookingStatus.onTheWay) {
      final eta = booking.assignedProfessional?.etaMinutes;
      return (eta != null && eta > 0)
          ? tr('web.tracking.estimated_arrival_minutes', {'eta': eta})
          : tr('web.tracking.your_professional_is_on_the');
    }
    if (status == BookingStatus.arrived) {
      return tr('web.tracking.technician_is_waiting_at_your');
    }
    if (status == BookingStatus.serviceStarted) {
      return tr('web.tracking.active_diagnostic_and_service_underway');
    }
    return tr('web.tracking.service_address', {'fullAddress': booking.address.fullAddress});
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
              Text(
                tr('web.tracking.no_active_service_in_progress'),
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
              ),
              const SizedBox(height: 8),
              Text(
                tr('web.tracking.you_do_not_have_any'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: widget.onBackToBookings,
                icon: const Icon(Icons.receipt_long_rounded, size: 18),
                label: Text(tr('view_bookings')),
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
    final workerName = booking.assignedProfessional?.name ?? tr('web.tracking.we_are_finding_your_professional');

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
                    Text(
                      tr('web.tracking.live_service_tracking'),
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: FixKaroDesignSystem.brandNavy),
                    ),
                    Text(
                      tr('web.tracking.booking', {'displayReference': booking.displayReference}),
                      style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('web.tracking.safety'),
                icon: const Icon(Icons.shield_outlined),
                onPressed: () => showSafetySheet(context, bookingId: booking.id),
              ),
              IconButton(
                tooltip: tr('web.tracking.refresh_status'),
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
                                const Icon(Icons.person_outline, color: FixKaroDesignSystem.successGreen, size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  booking.assignedProfessional?.isVerified ?? false ? tr('web.tracking.id_verified') : tr('web.tracking.professional'),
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
                          label: Text(tr('web.tracking.open_chat')),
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
                      label: Text(tr('web.tracking.chat_with_specialist')),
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
                        Row(
                          children: [
                            Icon(Icons.verified_user_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                            SizedBox(width: 8),
                            Text(
                              tr('web.tracking.service_verification_codes'),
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
                                    Text(
                                      tr('web.tracking.start_service_otp'),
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
                                    Text(
                                      tr('web.tracking.share_with_pro_on_arrival'),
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
                                    Text(
                                      tr('web.tracking.completion_pin'),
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
                                    Text(
                                      tr('web.tracking.share_after_work_is_done'),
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
                            SnackBar(content: Text(tr('web.tracking.service_started_specialist_is_now'))),
                          );
                        },
                        icon: _isConfirming
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(tr('web.tracking.confirm_entry_start_service')),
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
                            SnackBar(content: Text(tr('web.tracking.service_marked_completed_thank_you'))),
                          );
                          widget.onRateBooking?.call(booking);
                        },
                        icon: _isConfirming
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check_circle_rounded, size: 18),
                        label: Text(tr('web.tracking.confirm_completion_rate')),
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
                      label: Text(tr('web.tracking.view_booking_invoice_details')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroDesignSystem.brandNavy,
                        side: BorderSide(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                    if (statusEnum == BookingStatus.serviceCompleted) ...[
                      if (!booking.isPaymentSettled) ...[
                        ElevatedButton.icon(
                          onPressed: () => payOnlineForBooking(
                            context,
                            booking,
                            onPaymentSuccess: () {
                              if (mounted) setState(() {});
                            },
                          ),
                          icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
                          label: Text(tr('web.tracking.pay_online', {'totalPrice': booking.totalPrice.toStringAsFixed(2)})),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroDesignSystem.brandOrange,
                            foregroundColor: Colors.white,
                            elevation: 2,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          ),
                        ),
                        if (_cashRecorder.hasRecorded(booking.id))
                          Text(
                            tr('active_booking_tracking.cash_waiting_confirm', {'totalPrice': booking.totalPrice.toStringAsFixed(2)}),
                            key: const Key('web_tracking_cash_waiting'),
                          )
                        else
                        OutlinedButton.icon(
                          onPressed: _cashRecorder.isRunning ? null : () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(tr('web.tracking.confirm_cash_payment')),
                                content: Text(tr('web.tracking.confirm_cash_payment_of_paid', {'totalPrice': booking.totalPrice.toStringAsFixed(2)})),
                                actions: [
                                  TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('cancel'))),
                                  ElevatedButton(
                                    onPressed: () => Navigator.of(ctx).pop(true),
                                    style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.brandNavy, foregroundColor: Colors.white),
                                    child: Text(tr('web.tracking.confirm')),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true) {
                              final sending = _cashRecorder.submit(booking.id, booking.totalPrice);
                              if (mounted) setState(() {});
                              final outcome = await sending;
                              if (!mounted) return;
                              setState(() {});
                              if (outcome == CashRecordOutcome.alreadyRunning) return;
                              messenger.showSnackBar(SnackBar(
                                content: Text(tr(switch (outcome) {
                                  CashRecordOutcome.recorded => 'active_booking_tracking.cash_payment_request_sent',
                                  CashRecordOutcome.unknown => 'err_result_unknown',
                                  _ => 'active_booking_tracking.cash_payment_not_recorded',
                                })),
                              ));
                            }
                          },
                          icon: const Icon(Icons.money_rounded, size: 16),
                          label: Text(tr('web.tracking.settle_with_cash')),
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
                        label: Text(tr('web.tracking.view_receipt')),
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
                      label: Text(tr('web.tracking.fixkaro_help_safety')),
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
      {'title': tr('web.tracking.booking_placed'), 'desc': tr('web.tracking.order_confirmed_on_backend'), 'done': true},
      {
        'title': tr('web.tracking.specialist_assigned'),
        'desc': booking.assignedProfessional != null
            ? tr('web.tracking.assigned', {'name': booking.assignedProfessional!.name})
            : tr('web.tracking.matching_specialist'),
        'done': booking.assignedProfessional != null ||
            statusEnum == BookingStatus.professionalAssigned ||
            statusEnum == BookingStatus.professionalAccepted ||
            statusEnum == BookingStatus.onTheWay ||
            statusEnum == BookingStatus.arrived ||
            statusEnum == BookingStatus.serviceStarted ||
            statusEnum == BookingStatus.serviceCompleted,
      },
      {
        'title': tr('web.tracking.on_the_way'),
        'desc': tr('web.tracking.technician_is_en_route_to'),
        'done': statusEnum == BookingStatus.onTheWay ||
            statusEnum == BookingStatus.arrived ||
            statusEnum == BookingStatus.serviceStarted ||
            statusEnum == BookingStatus.serviceCompleted,
      },
      {
        'title': tr('web.tracking.doorstep_arrival_repair'),
        'desc': statusEnum == BookingStatus.arrived
            ? tr('web.tracking.specialist_arrived_at_location')
            : (statusEnum == BookingStatus.serviceStarted
                ? tr('web.tracking.diagnostic_active_repair_underway')
                : tr('web.tracking.service_execution')),
        'done': statusEnum == BookingStatus.arrived ||
            statusEnum == BookingStatus.serviceStarted ||
            statusEnum == BookingStatus.serviceCompleted,
      },
      {
        'title': tr('web.tracking.job_completed'),
        'desc': tr('web.tracking.quality_check_invoice_generated'),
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
