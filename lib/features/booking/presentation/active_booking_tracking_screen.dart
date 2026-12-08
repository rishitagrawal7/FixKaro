import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../profile/data/notification_repository.dart';
import '../data/booking_repository.dart';
import '../data/tracking_repository.dart';
import '../domain/booking_model.dart';
import 'booking_tracking_sheet.dart';
import 'chat_screen.dart';
import 'booking_receipt_dialog.dart';
import 'extra_work_quotes_card.dart';
import 'pay_online.dart';

typedef BookingTrackingScreen = ActiveBookingTrackingScreen;


class ActiveBookingTrackingScreen extends StatefulWidget {
  const ActiveBookingTrackingScreen({
    super.key,
    required this.bookingId,
    this.initialStartJobOtp,
    this.initialCompletionPin,
  });

  final String bookingId;
  final String? initialStartJobOtp;
  final String? initialCompletionPin;

  @override
  State<ActiveBookingTrackingScreen> createState() =>
      _ActiveBookingTrackingScreenState();
}

class _ActiveBookingTrackingScreenState
    extends State<ActiveBookingTrackingScreen> {
  final BookingRepository _bookingRepo = BookingRepository.instance;
  final WorkerTrackingRepository _trackingRepo =
      WorkerTrackingRepository.instance;
  Timer? _pollingTimer;
  final ValueNotifier<int> _pollTick = ValueNotifier(0);
  String? _startJobOtp;
  String? _completionPin;

  @override
  void initState() {
    super.initState();
    final booking = _bookingRepo.bookingsNotifier.value
        .where((b) => b.id == widget.bookingId)
        .firstOrNull;
    _startJobOtp = widget.initialStartJobOtp ?? booking?.effectiveStartOtp;
    _completionPin = widget.initialCompletionPin ?? booking?.effectiveEndOtp;
    final proId = booking?.assignedProfessional?.id ?? '';
    _trackingRepo.startTrackingSession(widget.bookingId, proId);
    if (booking == null) {
      _bookingRepo.syncBookingsFromBackend().then((_) {
        if (mounted) {
          final updatedBooking = _getBooking();
          if (updatedBooking?.assignedProfessional?.id != null) {
            _trackingRepo.startTrackingSession(
              widget.bookingId,
              updatedBooking!.assignedProfessional!.id,
            );
          }
        }
      });
    }
    _pollTracking();
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      _pollTick.value++;
      _pollTracking();
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _pollTick.dispose();
    _trackingRepo.stopTrackingSession();
    super.dispose();
  }

  Future<void> _pollTracking() async {
    try {
      final rawRes = await _bookingRepo.fetchBookingTracking(widget.bookingId);
      if (rawRes != null && mounted) {
        final res = rawRes['data'] is Map<String, dynamic>
            ? rawRes['data'] as Map<String, dynamic>
            : rawRes;

        if (res['startJobOtp'] != null && res['startJobOtp'].toString().isNotEmpty) {
          setState(() {
            _startJobOtp = res['startJobOtp'].toString();
          });
        }
        if (res['completionPin'] != null && res['completionPin'].toString().isNotEmpty) {
          setState(() {
            _completionPin = res['completionPin'].toString();
          });
        }

        // Auto-stop tracking if job reached completed or cancelled state
        final serverStatusStr = res['bookingStatus'] as String?;
        if (serverStatusStr != null) {
          final serverStatus = BookingStatus.values.firstWhere(
            (s) => s.name.toLowerCase() == serverStatusStr.toLowerCase() ||
                   s.displayName.toLowerCase() == serverStatusStr.toLowerCase(),
            orElse: () => BookingStatus.confirmed,
          );

          if (serverStatus == BookingStatus.serviceCompleted || serverStatus == BookingStatus.cancelled) {
            _pollingTimer?.cancel();
            _trackingRepo.stopTrackingSession();
          }

          final changed = _bookingRepo.updateBookingStatus(widget.bookingId, serverStatus);
          if (changed && serverStatus != _lastNotifiedStatus) {
            _lastNotifiedStatus = serverStatus;
            _emitStatusNotification(serverStatus, res);
          }
        }

        final workerLoc = (res['workerLocation'] ?? res['lastKnownLocation']) as Map<String, dynamic>?;
        if (workerLoc != null && workerLoc['latitude'] != null && workerLoc['longitude'] != null) {
          final isStale = workerLoc['isStale'] == true;
          final updatedAtStr = workerLoc['updatedAt'] as String? ?? res['lastUpdatedAt'] as String?;
          final timestamp = updatedAtStr != null ? DateTime.tryParse(updatedAtStr) ?? DateTime.now() : DateTime.now();

          _trackingRepo.updateRealLocation(
            TrackingLocation(
              latitude: (workerLoc['latitude'] as num).toDouble(),
              longitude: (workerLoc['longitude'] as num).toDouble(),
              accuracy: (workerLoc['accuracy'] as num?)?.toDouble() ?? 10.0,
              heading: (workerLoc['heading'] as num?)?.toDouble() ?? 0.0,
              speed: (workerLoc['speed'] as num?)?.toDouble() ?? 0.0,
              timestamp: timestamp,
              isOnline: !isStale,
              status: isStale ? TrackingStatusState.stale : TrackingStatusState.live,
            ),
          );
        }
      }
    } catch (_) {}
  }

  BookingStatus? _lastNotifiedStatus;

  void _emitStatusNotification(BookingStatus status, Map<String, dynamic> res) {
    final workerName = (res['workerName'] as String?) ?? 'Your worker';
    final serviceName = (res['serviceName'] as String?) ?? 'service';
    final nr = NotificationRepository.instance;
    switch (status) {
      case BookingStatus.professionalAssigned:
      case BookingStatus.professionalAccepted:
        nr.emitEvent(WorkerAssignedEvent(widget.bookingId, workerName));
        break;
      case BookingStatus.onTheWay:
        nr.emitEvent(WorkerEnRouteEvent(widget.bookingId, workerName));
        break;
      case BookingStatus.arrived:
        nr.emitEvent(WorkerArrivedEvent(widget.bookingId, workerName));
        break;
      case BookingStatus.serviceStarted:
        nr.emitEvent(JobStartedEvent(widget.bookingId, serviceName));
        break;
      case BookingStatus.serviceCompleted:
        final amount = (res['totalAmount'] as num?)?.toStringAsFixed(0) ?? '0';
        nr.emitEvent(JobCompletedEvent(widget.bookingId, serviceName, amount));
        break;
      case BookingStatus.cancelled:
        nr.emitEvent(BookingCancelledEvent(widget.bookingId, serviceName));
        break;
      default:
        break;
    }
  }


  BookingModel? _getBooking() {
    final list = _bookingRepo.bookingsNotifier.value;
    return list.where((b) => b.id == widget.bookingId).firstOrNull;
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

        final hasAssignedPro = pro != null && !isExceptional;
        final startOtpStr = _startJobOtp ?? booking.startJobOtp;
        final endOtpStr = _completionPin ?? booking.endJobOtp;
        final hasStartOtp = startOtpStr != null && startOtpStr.trim().isNotEmpty;
        final hasEndOtp = endOtpStr != null && endOtpStr.trim().isNotEmpty;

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
                                refundStatus: booking.refundStatus,
                                refundAmountPaise: booking.refundAmountPaise,
                                onReschedule: () {
                                  Navigator.of(context).pop();
                                },
                                onRebook: () {
                                  Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
                                },
                              )
                            else
                              _StatusPipelineWidget(currentStatus: statusEnum),
                          ],
                        ),
                      ),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),

                      if (statusEnum == BookingStatus.pending || booking.paymentStatus.toUpperCase() == 'PENDING') ...[
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.pending_actions_rounded, color: Colors.amber, size: 24),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Payment Pending • भुगतान लंबित',
                                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Payment for this booking is pending. Retry payment or cancel this booking.',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroTheme.mutedText),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        payOnlineForBooking(
                                          context,
                                          booking,
                                          onPaymentSuccess: () {
                                            _bookingRepo.updateBookingStatus(booking.id, BookingStatus.confirmed);
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('Payment completed successfully!')),
                                            );
                                          },
                                        );
                                      },
                                      icon: const Icon(Icons.refresh_rounded, size: 18),
                                      label: const Text('Retry Payment'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: FixKaroTheme.carbonBlack,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () async {
                                        final confirmed = await showDialog<bool>(
                                          context: context,
                                          builder: (ctx) => AlertDialog(
                                            title: const Text('Cancel Booking?'),
                                            content: const Text('Are you sure you want to cancel this booking?'),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.of(ctx).pop(false),
                                                child: const Text('No'),
                                              ),
                                              ElevatedButton(
                                                onPressed: () => Navigator.of(ctx).pop(true),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: FixKaroDesignSystem.errorRose,
                                                  foregroundColor: Colors.white,
                                                ),
                                                child: const Text('Cancel'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirmed == true) {
                                          final cancelled = await _bookingRepo.cancelBookingWithBackend(booking.id, reason: 'Customer cancelled pending payment');
                                          if (!cancelled && context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('Could not cancel the booking. Please try again.')),
                                            );
                                          }
                                        }
                                      },
                                      icon: const Icon(Icons.cancel_outlined, size: 18),
                                      label: const Text('Cancel'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: FixKaroDesignSystem.errorRose,
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      ],

                      ExtraWorkQuotesCard(booking: booking, refresh: _pollTick),

                      // Customer Security Verification Card (Start OTP & Completion PIN)
                      if (hasStartOtp || hasEndOtp) ...[
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.verified_user_rounded,
                                    color: FixKaroDesignSystem.successGreen,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Security Verification Codes',
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  if (hasStartOtp)
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: FixKaroDesignSystem.cardSurface,
                                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                                          border: Border.all(color: FixKaroDesignSystem.cardBorder),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Start Job OTP',
                                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                    color: FixKaroTheme.mutedText,
                                                  ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              startOtpStr,
                                              style: const TextStyle(
                                                fontSize: 22,
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 4,
                                                color: FixKaroTheme.carbonBlack,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Share upon worker arrival',
                                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                    fontSize: 11,
                                                    color: FixKaroTheme.mutedText,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  if (hasStartOtp && hasEndOtp)
                                    const SizedBox(width: 12),
                                  if (hasEndOtp)
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: FixKaroDesignSystem.cardSurface,
                                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                                          border: Border.all(color: FixKaroDesignSystem.cardBorder),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Completion PIN',
                                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                    color: FixKaroTheme.mutedText,
                                                  ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              endOtpStr,
                                              style: const TextStyle(
                                                fontSize: 22,
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 4,
                                                color: FixKaroTheme.carbonBlack,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Share only after service completion',
                                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                    fontSize: 11,
                                                    color: FixKaroTheme.mutedText,
                                                  ),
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
                        const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      ],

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
                                      onPressed: () async {
                                        final digits = pro.phone
                                            .replaceAll(RegExp(r'\D'), '');
                                        final uri =
                                            Uri(scheme: 'tel', path: digits);
                                        if (await canLaunchUrl(uri)) {
                                          await launchUrl(uri);
                                        } else {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Call ${pro.name} at ${pro.phone}',
                                                ),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.phone_rounded,
                                        size: 18,
                                      ),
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
                                bookingId: widget.bookingId,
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

                      // Post-Service Settlement Section (UPI QR & Cash Settlement)
                      if (statusEnum == BookingStatus.serviceCompleted ||
                          statusEnum == BookingStatus.serviceStarted) ...[
                        if (booking.paymentStatus != 'Paid Online' &&
                            booking.paymentStatus != 'Settled in Cash' &&
                            booking.paymentStatus != 'Paid via Cash') ...[
                          FixKaroSectionCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.payments_rounded,
                                      color: FixKaroTheme.softFawn,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Post-Service Payment Due',
                                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      '₹${booking.totalPrice.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w900,
                                        color: FixKaroTheme.carbonBlack,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Your service has been completed by your technician. Please settle the payment below.',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: FixKaroTheme.mutedText,
                                      ),
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () {
                                          payOnlineForBooking(
                                            context,
                                            booking,
                                            onPaymentSuccess: () {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(
                                                  content: Text('Payment successful! Thank you.'),
                                                ),
                                              );
                                            },
                                          );
                                        },
                                        icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                                        label: const Text('Pay Online'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: FixKaroTheme.carbonBlack,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () async {
                                          final confirmed = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              title: const Text('Confirm Cash Settlement'),
                                              content: Text(
                                                'Confirm cash payment of ₹${booking.totalPrice.toStringAsFixed(0)} paid to ${booking.assignedProfessional?.name ?? "specialist"}?',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.of(ctx).pop(false),
                                                  child: const Text('Cancel'),
                                                ),
                                                ElevatedButton(
                                                  onPressed: () => Navigator.of(ctx).pop(true),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                                    foregroundColor: Colors.white,
                                                  ),
                                                  child: const Text('Confirm Cash Paid'),
                                                ),
                                              ],
                                            ),
                                          );

                                          if (confirmed == true) {
                                            _bookingRepo.updatePaymentStatus(
                                              booking.id,
                                              paymentStatus: 'Settled in Cash',
                                              paymentMethod: 'Cash on Delivery',
                                            );
                                            _bookingRepo.recordCashPaymentOnBackend(booking.id, booking.totalPrice);
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(
                                                  content: Text('Cash payment recorded and settled. Thank you!'),
                                                ),
                                              );
                                            }
                                          }
                                        },
                                        icon: const Icon(Icons.money_rounded, size: 18),
                                        label: const Text('Paid in Cash'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: FixKaroTheme.carbonBlack,
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: FixKaroDesignSystem.spacingLg),
                        ] else ...[
                          // Payment Settled Card
                          FixKaroSectionCard(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: FixKaroDesignSystem.successGreen,
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Payment Settled (${booking.paymentStatus})',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      Text(
                                        '₹${booking.totalPrice.toStringAsFixed(0)} settled. Official tax invoice available.',
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: FixKaroTheme.mutedText,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () => showDialog(
                                    context: context,
                                    builder: (_) => BookingReceiptDialog(booking: booking),
                                  ),
                                  icon: const Icon(Icons.receipt_long_rounded, size: 16),
                                  label: const Text('Invoice'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: FixKaroDesignSystem.spacingLg),
                        ],
                      ],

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

  static String _stepHindiLabel(BookingStatus status) {
    switch (status) {
      case BookingStatus.confirmed:
        return 'बुकिंग पुष्ट';
      case BookingStatus.searchingForProfessional:
        return 'पेशेवर की तलाश (Finding your professional)';
      case BookingStatus.professionalAssigned:
        return 'पेशेवर नियुक्त';
      case BookingStatus.professionalAccepted:
        return 'पेशेवर ने स्वीकार किया';
      case BookingStatus.onTheWay:
        return 'रास्ते में हैं';
      case BookingStatus.arrived:
        return 'घर पहुँच गए';
      case BookingStatus.serviceStarted:
        return 'सेवा प्रगति पर';
      case BookingStatus.serviceCompleted:
        return 'सेवा पूर्ण';
      default:
        return '';
    }
  }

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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.displayName,
                    style: TextStyle(
                      fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                      color: isDone ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                    ),
                  ),
                  Text(
                    _stepHindiLabel(step),
                    style: TextStyle(
                      fontSize: 11,
                      color: isDone ? FixKaroTheme.carbonBlack.withValues(alpha: 0.7) : FixKaroTheme.mutedText,
                    ),
                  ),
                ],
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
    this.refundStatus,
    this.refundAmountPaise,
    this.onReschedule,
    this.onRebook,
  });

  final BookingStatus status;
  final String? cancellationReason;
  final String? refundStatus;
  final int? refundAmountPaise;
  final VoidCallback? onReschedule;
  final VoidCallback? onRebook;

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
        title = 'Reassigning Professional • नया पेशेवर ढूंढा जा रहा है';
        description =
            'We are matching another verified specialist for your booking. Please stand by.';
        break;
      case BookingStatus.noProfessionalAvailable:
        icon = Icons.error_outline_rounded;
        color = FixKaroDesignSystem.errorRose;
        title = 'No Professional Available • कोई पेशेवर उपलब्ध नहीं';
        description =
            'All specialists in your area are currently busy. You can reschedule or rebook.';
        break;
      case BookingStatus.failed:
        icon = Icons.cancel_outlined;
        color = FixKaroDesignSystem.errorRose;
        title = 'Booking Failed • बुकिंग विफल';
        description =
            'This booking could not be completed. Please contact support or book again.';
        break;
      case BookingStatus.cancelled:
        icon = Icons.block_rounded;
        color = FixKaroDesignSystem.errorRose;
        title = 'Booking Cancelled • बुकिंग रद्द';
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
          if (status == BookingStatus.cancelled && refundStatus != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.4)),
              ),
              child: Text(
                'Refund Status: $refundStatus${refundAmountPaise != null ? " (₹${(refundAmountPaise! / 100).toStringAsFixed(0)})" : ""}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: FixKaroDesignSystem.successGreen,
                ),
              ),
            ),
          ],
          if (status == BookingStatus.noProfessionalAvailable && (onReschedule != null || onRebook != null)) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (onReschedule != null)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onReschedule,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroTheme.carbonBlack,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      child: const Text('Reschedule'),
                    ),
                  ),
                if (onReschedule != null && onRebook != null)
                  const SizedBox(width: 8),
                if (onRebook != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onRebook,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroTheme.carbonBlack,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      child: const Text('Rebook'),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _GoogleMapsBoundaryWidget extends StatefulWidget {
  const _GoogleMapsBoundaryWidget({
    required this.bookingId,
    required this.address,
    this.assignedPro,
    this.realLocation,
    required this.trackingStatus,
    required this.isTrackingEligible,
  });

  final String bookingId;
  final UserAddress address;
  final AssignedProfessional? assignedPro;
  final TrackingLocation? realLocation;
  final TrackingStatusState trackingStatus;
  final bool isTrackingEligible;

  @override
  State<_GoogleMapsBoundaryWidget> createState() => _GoogleMapsBoundaryWidgetState();
}

class _GoogleMapsBoundaryWidgetState extends State<_GoogleMapsBoundaryWidget> {
  GoogleMapController? _mapController;

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_GoogleMapsBoundaryWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.realLocation != null &&
        widget.realLocation!.isValid &&
        widget.realLocation != oldWidget.realLocation &&
        _mapController != null) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLng(
          LatLng(widget.realLocation!.latitude, widget.realLocation!.longitude),
        ),
      );
    }
  }

  Set<Marker> _buildMarkers(bool hasCustomerLoc, bool hasWorkerLoc) {
    final markers = <Marker>{};

    if (hasCustomerLoc) {
      markers.add(
        Marker(
          markerId: const MarkerId('customer_service_location'),
          position: LatLng(widget.address.latitude!, widget.address.longitude!),
          infoWindow: InfoWindow(
            title: 'Service Delivery Spot',
            snippet: widget.address.street,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        ),
      );
    }

    if (hasWorkerLoc) {
      final proName = widget.assignedPro?.name ?? 'Specialist';
      markers.add(
        Marker(
          markerId: const MarkerId('specialist_live_location'),
          position: LatLng(widget.realLocation!.latitude, widget.realLocation!.longitude),
          infoWindow: InfoWindow(
            title: '$proName (Live)',
            snippet: 'Acc: ±${widget.realLocation!.accuracy.toStringAsFixed(0)}m',
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        ),
      );
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final hasWorkerLoc = widget.isTrackingEligible &&
        widget.realLocation != null &&
        widget.realLocation!.isValid &&
        widget.trackingStatus.isTrackingActive;

    final hasCustomerLoc = widget.address.latitude != null &&
        widget.address.longitude != null &&
        widget.address.latitude != 0.0 &&
        widget.address.longitude != 0.0;

    final hasAnyCoords = hasWorkerLoc || hasCustomerLoc;

    final LatLng initialTarget = hasWorkerLoc
        ? LatLng(widget.realLocation!.latitude, widget.realLocation!.longitude)
        : (hasCustomerLoc
            ? LatLng(widget.address.latitude!, widget.address.longitude!)
            : const LatLng(28.6139, 77.2090)); // Fallback center if waiting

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
                  'Live Service Route Map (Boundary)',
                  style: Theme.of(context).textTheme.titleLarge,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hasWorkerLoc
                      ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15)
                      : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  hasWorkerLoc ? 'MAP - REAL GPS ACTIVE' : 'MAP - ${widget.trackingStatus.displayName.toUpperCase()}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: hasWorkerLoc
                        ? FixKaroDesignSystem.successGreen
                        : Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (hasAnyCoords) ...[
            Container(
              height: 220,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: initialTarget,
                  zoom: 14.5,
                ),
                markers: _buildMarkers(hasCustomerLoc, hasWorkerLoc),
                onMapCreated: (controller) => _mapController = controller,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: true,
              ),
            ),
          ] else ...[
            Container(
              height: 180,
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.heroSurface.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.location_searching_rounded,
                    size: 36,
                    color: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Waiting for Specialist GPS Signal',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Live map will activate automatically once the specialist is en route.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: FixKaroTheme.mutedText,
                        ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Address: ${widget.address.fullAddress}',
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  BookingTrackingSheet.show(
                    context,
                    bookingId: widget.bookingId,
                    bookingReference: widget.bookingId,
                    customerLatitude: widget.address.latitude,
                    customerLongitude: widget.address.longitude,
                  );
                },
                icon: const Icon(Icons.fullscreen_rounded, size: 16),
                label: const Text('Full View'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
