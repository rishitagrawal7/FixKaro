import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/booking_repository.dart';
import '../data/tracking_repository.dart';
import '../domain/booking_model.dart';
import 'chat_screen.dart';

class ActiveBookingTrackingScreen extends StatefulWidget {
  const ActiveBookingTrackingScreen({
    super.key,
    required this.bookingId,
  });

  final String bookingId;

  @override
  State<ActiveBookingTrackingScreen> createState() =>
      _ActiveBookingTrackingScreenState();
}

class _ActiveBookingTrackingScreenState
    extends State<ActiveBookingTrackingScreen> {
  final BookingRepository _bookingRepo = BookingRepository.instance;
  final WorkerTrackingRepository _trackingRepo =
      WorkerTrackingRepository.instance;

  @override
  void initState() {
    super.initState();
    _trackingRepo.startTrackingSession(widget.bookingId, 'pro-101');
  }

  @override
  void dispose() {
    _trackingRepo.stopTrackingSession();
    super.dispose();
  }

  BookingModel? _getBooking() {
    final list = _bookingRepo.bookingsNotifier.value;
    try {
      return list.firstWhere((b) => b.id == widget.bookingId);
    } catch (_) {
      return list.isNotEmpty ? list.first : null;
    }
  }

  void _advanceState(BookingModel booking, BookingStatus targetStatus) {
    final success = _bookingRepo.updateBookingStatus(booking.id, targetStatus);
    if (success) {
      setState(() {});
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cannot transition from ${booking.status} to ${targetStatus.displayName}',
          ),
        ),
      );
    }
  }

  Color _getTrackingStatusColor(TrackingStatusState status) {
    switch (status) {
      case TrackingStatusState.live:
        return FixKaroDesignSystem.successGreen;
      case TrackingStatusState.recent:
        return FixKaroTheme.softFawn;
      case TrackingStatusState.stale:
        return Colors.amber.shade800;
      case TrackingStatusState.offline:
      case TrackingStatusState.unavailable:
        return FixKaroDesignSystem.errorRose;
      case TrackingStatusState.connecting:
        return Colors.blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<BookingModel>>(
      valueListenable: _bookingRepo.bookingsNotifier,
      builder: (context, bookings, _) {
        final booking = _getBooking();

        if (booking == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Track Booking')),
            body: const FixKaroEmptyState(
              title: 'Booking Not Found',
              description: 'The requested booking details could not be located.',
            ),
          );
        }

        final statusEnum = booking.statusEnum;
        final pro = booking.assignedProfessional;
        final isExceptional = statusEnum == BookingStatus.reassigning ||
            statusEnum == BookingStatus.noProfessionalAvailable ||
            statusEnum == BookingStatus.failed ||
            statusEnum == BookingStatus.cancelled;

        final isTrackingEligible = statusEnum == BookingStatus.professionalAssigned ||
            statusEnum == BookingStatus.professionalAccepted ||
            statusEnum == BookingStatus.onTheWay ||
            statusEnum == BookingStatus.arrived ||
            statusEnum == BookingStatus.serviceStarted;

        final hasAssignedPro = pro != null &&
            (isTrackingEligible || statusEnum == BookingStatus.serviceCompleted);

        return Scaffold(
          appBar: AppBar(
            title: Text('Track Booking #${booking.id}'),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header & Live Status Card
                      FixKaroSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Live Booking Status',
                                    style: Theme.of(context).textTheme.titleLarge,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FixKaroStatusBadge(
                                  label: statusEnum.displayName,
                                  color: statusEnum == BookingStatus.serviceCompleted
                                      ? FixKaroDesignSystem.successGreen
                                      : isExceptional
                                          ? FixKaroDesignSystem.errorRose
                                          : FixKaroTheme.softFawn,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Exceptional State Banner vs Progress Pipeline
                            if (isExceptional)
                              _ExceptionalStateBanner(
                                status: statusEnum,
                                cancellationReason: booking.cancellationReason,
                              )
                            else
                              _StatusPipelineWidget(currentStatus: statusEnum),
                          ],
                        ),
                      ),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),

                      // Real Tracking Stream & ETA Status Card
                      ValueListenableBuilder<TrackingStatusState>(
                        valueListenable: _trackingRepo.statusNotifier,
                        builder: (context, trackingStatus, _) {
                          final trackingColor = _getTrackingStatusColor(trackingStatus);

                          return FixKaroSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_rounded,
                                      color: trackingColor,
                                      size: 24,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'GPS Location Stream State',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium,
                                          ),
                                          Text(
                                            trackingStatus.displayName,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge
                                                ?.copyWith(
                                                  color: trackingColor,
                                                  fontSize: 16,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: trackingColor.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        trackingStatus.name.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: trackingColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 20),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.schedule_rounded,
                                      color: FixKaroTheme.softFawn,
                                      size: 24,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Estimated Arrival (ETA)',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            (isTrackingEligible && hasAssignedPro)
                                                ? 'Estimated Arrival: ~${pro.etaMinutes} mins'
                                                : statusEnum ==
                                                        BookingStatus.serviceStarted
                                                    ? 'Service currently in progress'
                                                    : statusEnum ==
                                                            BookingStatus.serviceCompleted
                                                        ? 'Service completed successfully'
                                                        : trackingStatus ==
                                                                TrackingStatusState.offline
                                                            ? 'ETA paused — Specialist is currently offline'
                                                            : 'ETA will appear once your professional is on the way',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),

                      // Assigned Professional Card
                      if (hasAssignedPro) ...[
                        FixKaroSectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Assigned Service Specialist',
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 26,
                                    backgroundColor: FixKaroTheme.softFawn,
                                    child: Text(
                                      pro.name.substring(0, 1),
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: FixKaroTheme.carbonBlack,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              pro.name,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge,
                                            ),
                                            if (pro.isVerified) ...[
                                              const SizedBox(width: 6),
                                              const Icon(
                                                Icons.verified_rounded,
                                                color: Colors.blue,
                                                size: 18,
                                              ),
                                            ],
                                          ],
                                        ),
                                        Text(
                                          '${pro.category} • ${pro.vehicleNumber}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.star_rounded,
                                              color: Colors.amber,
                                              size: 16,
                                            ),
                                            Text(
                                              ' ${pro.rating} (${pro.completedJobs} jobs done)',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 20),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Calling ${pro.name} at ${pro.phone}...',
                                            ),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.phone_rounded, size: 18),
                                      label: const Text('Call Specialist'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => ChatScreen(booking: booking),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                                      label: const Text('In-App Chat'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      ] else if (statusEnum == BookingStatus.searchingForProfessional ||
                          statusEnum == BookingStatus.confirmed) ...[
                        FixKaroSectionCard(
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                color: FixKaroTheme.softFawn,
                                size: 24,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Searching for Professional',
                                      style: Theme.of(context).textTheme.titleLarge,
                                    ),
                                    Text(
                                      'Matching a background-verified specialist near ${booking.address.locality ?? booking.address.city}...',
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      ],

                      // Google Maps Integration Boundary Container
                      ValueListenableBuilder<TrackingLocation?>(
                        valueListenable: _trackingRepo.locationNotifier,
                        builder: (context, realLocation, _) {
                          return ValueListenableBuilder<TrackingStatusState>(
                            valueListenable: _trackingRepo.statusNotifier,
                            builder: (context, trackingStatus, _) {
                              return _GoogleMapsBoundaryWidget(
                                address: booking.address,
                                assignedPro: pro,
                                realLocation: realLocation,
                                trackingStatus: trackingStatus,
                                isTrackingEligible: isTrackingEligible,
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),

                      // Service Details Snapshot
                      FixKaroSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Service Details Snapshot',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            Text('Service: ${booking.service.name}'),
                            Text('Recipient: ${booking.recipient.displaySummary}'),
                            Text('Address: ${booking.address.fullAddress}'),
                            Text('Date & Time: ${booking.formattedDate} • ${booking.timeSlot}'),
                            Text('Total Amount: ₹${booking.totalPrice.toStringAsFixed(0)} (${booking.paymentMethod})'),
                          ],
                        ),
                      ),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),

                      // Real Location Injection Controls (for simulation & manual testing)
                      FixKaroSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tracking Stream Controls (Firestore Ready)',
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () {
                                    _trackingRepo.updateRealLocation(
                                      TrackingLocation(
                                        latitude: 28.6139,
                                        longitude: 77.2090,
                                        accuracy: 8.5,
                                        heading: 90.0,
                                        speed: 12.0,
                                        timestamp: DateTime.now(),
                                        isOnline: true,
                                        status: TrackingStatusState.live,
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.gps_fixed_rounded, size: 16),
                                  label: const Text('Inject Real GPS Update'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    _trackingRepo.setWorkerOffline(
                                      bookingId: booking.id,
                                      workerName: pro?.name ?? 'Specialist',
                                    );
                                  },
                                  icon: const Icon(Icons.signal_cellular_off_rounded, size: 16),
                                  label: const Text('Set Worker Offline'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton(
                                  onPressed: () => _advanceState(booking, BookingStatus.searchingForProfessional),
                                  child: const Text('Searching'),
                                ),
                                ElevatedButton(
                                  onPressed: () => _advanceState(booking, BookingStatus.professionalAssigned),
                                  child: const Text('Assigned'),
                                ),
                                ElevatedButton(
                                  onPressed: () => _advanceState(booking, BookingStatus.professionalAccepted),
                                  child: const Text('Accepted'),
                                ),
                                ElevatedButton(
                                  onPressed: () => _advanceState(booking, BookingStatus.onTheWay),
                                  child: const Text('On the Way'),
                                ),
                                ElevatedButton(
                                  onPressed: () => _advanceState(booking, BookingStatus.arrived),
                                  child: const Text('Arrived'),
                                ),
                                ElevatedButton(
                                  onPressed: () => _advanceState(booking, BookingStatus.serviceStarted),
                                  child: const Text('Service Started'),
                                ),
                                ElevatedButton(
                                  onPressed: () => _advanceState(booking, BookingStatus.serviceCompleted),
                                  child: const Text('Completed'),
                                ),
                              ],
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
        );
      },
    );
  }
}

class _StatusPipelineWidget extends StatelessWidget {
  const _StatusPipelineWidget({required this.currentStatus});

  final BookingStatus currentStatus;

  static const List<BookingStatus> _steps = [
    BookingStatus.confirmed,
    BookingStatus.searchingForProfessional,
    BookingStatus.professionalAssigned,
    BookingStatus.professionalAccepted,
    BookingStatus.onTheWay,
    BookingStatus.arrived,
    BookingStatus.serviceStarted,
    BookingStatus.serviceCompleted,
  ];

  @override
  Widget build(BuildContext context) {
    final currentIndex = _steps.indexOf(currentStatus);

    return Column(
      children: List.generate(_steps.length, (index) {
        final step = _steps[index];
        final isDone = currentIndex >= index && currentIndex != -1;
        final isCurrent = currentStatus == step;

        return Row(
          children: [
            Column(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: isDone
                      ? FixKaroDesignSystem.successGreen
                      : Colors.grey.shade300,
                  child: Icon(
                    isDone ? Icons.check : Icons.circle,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
                if (index < _steps.length - 1)
                  Container(
                    width: 2,
                    height: 24,
                    color: (currentIndex > index && currentIndex != -1)
                        ? FixKaroDesignSystem.successGreen
                        : Colors.grey.shade300,
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                step.displayName,
                style: TextStyle(
                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                  color: isDone ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _ExceptionalStateBanner extends StatelessWidget {
  const _ExceptionalStateBanner({
    required this.status,
    this.cancellationReason,
  });

  final BookingStatus status;
  final String? cancellationReason;

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color color;
    String title;
    String description;

    switch (status) {
      case BookingStatus.reassigning:
        icon = Icons.sync_rounded;
        color = Colors.amber.shade800;
        title = 'Reassigning Professional';
        description =
            'We are matching another verified specialist for your booking. Please stand by.';
        break;
      case BookingStatus.noProfessionalAvailable:
        icon = Icons.error_outline_rounded;
        color = FixKaroDesignSystem.errorRose;
        title = 'No Professional Available';
        description =
            'All specialists in your area are currently busy. You can reschedule or cancel this booking.';
        break;
      case BookingStatus.failed:
        icon = Icons.cancel_outlined;
        color = FixKaroDesignSystem.errorRose;
        title = 'Booking Failed';
        description =
            'This booking could not be completed. Please contact support or book again.';
        break;
      case BookingStatus.cancelled:
        icon = Icons.block_rounded;
        color = FixKaroDesignSystem.errorRose;
        title = 'Booking Cancelled';
        description = cancellationReason != null && cancellationReason!.isNotEmpty
            ? 'Reason: $cancellationReason'
            : 'This booking has been cancelled.';
        break;
      default:
        icon = Icons.info_outline_rounded;
        color = FixKaroTheme.softFawn;
        title = status.displayName;
        description = 'Booking status: ${status.displayName}';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: color,
                        fontSize: 16,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GoogleMapsBoundaryWidget extends StatelessWidget {
  const _GoogleMapsBoundaryWidget({
    required this.address,
    this.assignedPro,
    this.realLocation,
    required this.trackingStatus,
    required this.isTrackingEligible,
  });

  final UserAddress address;
  final AssignedProfessional? assignedPro;
  final TrackingLocation? realLocation;
  final TrackingStatusState trackingStatus;
  final bool isTrackingEligible;

  @override
  Widget build(BuildContext context) {
    final hasValidGps = isTrackingEligible &&
        realLocation != null &&
        realLocation!.isValid &&
        trackingStatus.isTrackingActive;

    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.map_rounded, color: FixKaroTheme.softFawn),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Google Maps Integration Boundary',
                  style: Theme.of(context).textTheme.titleLarge,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hasValidGps
                      ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15)
                      : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  hasValidGps ? 'REAL GPS ACTIVE' : 'MAP BOUNDARY READY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: hasValidGps
                        ? FixKaroDesignSystem.successGreen
                        : Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 180,
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.heroSurface.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Customer Address Marker
                    Column(
                      children: [
                        const Icon(
                          Icons.person_pin_circle_rounded,
                          color: FixKaroDesignSystem.errorRose,
                          size: 32,
                        ),
                        Text(
                          'Customer',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(width: 32),
                    const Icon(
                      Icons.more_horiz_rounded,
                      color: FixKaroTheme.mutedText,
                    ),
                    const SizedBox(width: 32),
                    // Professional Marker
                    Column(
                      children: [
                        Icon(
                          Icons.build_circle_rounded,
                          color: hasValidGps
                              ? FixKaroDesignSystem.successGreen
                              : FixKaroTheme.mutedText,
                          size: 32,
                        ),
                        Text(
                          assignedPro != null ? assignedPro!.name : 'Specialist',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Customer Address: ${address.fullAddress}',
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                if (hasValidGps)
                  Text(
                    'Real GPS: ${realLocation!.latitude.toStringAsFixed(4)}°, ${realLocation!.longitude.toStringAsFixed(4)}° (Acc: ±${realLocation!.accuracy.toStringAsFixed(0)}m)',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.successGreen,
                        ),
                  )
                else
                  Text(
                    trackingStatus == TrackingStatusState.offline
                        ? 'Specialist is offline. Live location stream paused.'
                        : 'No active real GPS stream for this booking.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: FixKaroTheme.mutedText,
                          fontStyle: FontStyle.italic,
                        ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
