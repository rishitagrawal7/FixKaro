import 'package:fixkaro_app/features/booking/presentation/help_cards.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../data/payment_repository.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../../../core/network/api_client.dart';
import '../../profile/data/notification_repository.dart';
import '../data/booking_repository.dart';
import '../data/cash_payment_recorder.dart';
import '../data/tracking_repository.dart';
import '../domain/booking_model.dart';
import 'booking_tracking_sheet.dart';
import 'chat_screen.dart';
import 'booking_receipt_dialog.dart';
import 'extra_work_quotes_card.dart';
import 'job_photos_card.dart';
import 'safety_sheet.dart';
import 'pay_online.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';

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
  bool _payBusy = false;

  /// One online-payment request at a time; the buttons stay disabled until it ends.
  Future<void> _payOnline(BookingModel booking, {VoidCallback? onPaymentSuccess}) async {
    if (_payBusy) return;
    setState(() => _payBusy = true);
    try {
      await payOnlineForBooking(context, booking, onPaymentSuccess: onPaymentSuccess);
    } finally {
      if (mounted) setState(() => _payBusy = false);
    }
  }

  late final CashPaymentRecorder _cashRecorder = CashPaymentRecorder(
    record: (id, amount, key) => _bookingRepo.recordCashPaymentOnBackend(id, amount, idempotencyKey: key),
    // Settled is whatever the server says once the professional has confirmed: ask for it, do not assume it
    onRecorded: (id) => unawaited(_bookingRepo.syncBookingsFromBackend()),
  );
  final WorkerTrackingRepository _trackingRepo =
      WorkerTrackingRepository.instance;
  Timer? _pollingTimer;
  final ValueNotifier<int> _pollTick = ValueNotifier(0);
  String? _startJobOtp;
  String? _completionPin;
  // A booking this phone does not have yet (opened from a notification): still reading, or could not read
  bool _lookupDone = false;
  bool _lookupFailed = false;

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
      final previousStatus = _getBooking()?.statusEnum;
      Object? error;
      final rawRes = await _bookingRepo.refreshLiveBooking(widget.bookingId, onError: (e) => error = e);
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
          final serverStatus = _getBooking()?.statusEnum ?? BookingStatusX.fromString(serverStatusStr);

          // A completed job is watched until it is paid: the worker confirms the cash after finishing (A-T01)
          final done = serverStatus == BookingStatus.serviceCompleted && _getBooking()?.isAwaitingPayment == false;
          if (done || serverStatus == BookingStatus.cancelled) {
            _pollingTimer?.cancel();
            _trackingRepo.stopTrackingSession();
          }

          final changed = previousStatus != null && previousStatus != serverStatus;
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
      // A 404 is the server saying there is no such booking; anything else is a read that failed
      final e = error;
      final notFound = e is ApiException && e.statusCode == 404;
      _finishLookup(failed: !notFound && (e != null || rawRes == null));
    } catch (_) {
      _finishLookup(failed: true);
    }
  }

  void _finishLookup({required bool failed}) {
    if (!mounted || (_lookupDone && _lookupFailed == failed)) return;
    setState(() {
      _lookupDone = true;
      _lookupFailed = failed;
    });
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
            appBar: AppBar(title: Text(tr('active_booking_tracking.track_booking'))),
            body: !_lookupDone
                ? const Center(child: CircularProgressIndicator())
                : _lookupFailed
                    ? LoadFailedView(onRetry: _pollTracking)
                    : FixKaroEmptyState(
                        title: tr('active_booking_tracking.booking_not_found'),
                        description: tr('active_booking_tracking.booking_not_found_desc'),
                      ),
          );
        }

        final statusEnum = booking.statusEnum;
        final pro = booking.assignedProfessional;
        final isExceptional = statusEnum == BookingStatus.reassigning ||
            statusEnum == BookingStatus.noProfessionalAvailable ||
            statusEnum == BookingStatus.failed ||
            statusEnum == BookingStatus.cancelled;

        // Where they are only matters once they have set off; the job may be days away
        final isTrackingEligible = statusEnum == BookingStatus.onTheWay;

        final hasAssignedPro = pro != null && !isExceptional;
        final startOtpStr = _startJobOtp ?? booking.startJobOtp;
        final endOtpStr = _completionPin ?? booking.endJobOtp;
        final hasStartOtp = startOtpStr != null && startOtpStr.trim().isNotEmpty;
        final hasEndOtp = endOtpStr != null && endOtpStr.trim().isNotEmpty;

        return Scaffold(
          appBar: AppBar(
            title: Text(tr('active_booking_tracking.booking', {'displayReference': booking.displayReference})),
            actions: [
              IconButton(
                tooltip: tr('active_booking_tracking.safety'),
                icon: const Icon(Icons.shield_outlined),
                onPressed: () => showSafetySheet(context, bookingId: booking.id),
              ),
            ],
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
                                    tr('active_booking_tracking.live_booking_status'),
                                    style: Theme.of(context).textTheme.titleLarge,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: FixKaroStatusBadge(
                                    label: statusEnum.label,
                                    color: statusEnum == BookingStatus.serviceCompleted
                                        ? FixKaroDesignSystem.successGreen
                                        : isExceptional
                                            ? FixKaroDesignSystem.errorRose
                                            : FixKaroTheme.softFawn,
                                  ),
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

                      if (booking.statusEnum == BookingStatus.pending || booking.statusEnum == BookingStatus.failed) ...[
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
                                      tr('active_booking_tracking.payment_pending'),
                                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                tr('active_booking_tracking.payment_for_this_booking_is'),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroTheme.mutedText),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  if (FeatureFlagService.instance.offerOnlinePayment &&
                                      !CashPaymentRecorder.blocksOnlinePayment(booking.id)) Expanded(
                                    child: ElevatedButton.icon(
                                      key: const Key('tracking_retry_payment'),
                                      onPressed: _payBusy ? null : () => _payOnline(
                                          booking,
                                          onPaymentSuccess: () {
                                            _bookingRepo.updateBookingStatus(booking.id, BookingStatus.confirmed);
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text(tr('active_booking_tracking.payment_completed_successfully'))),
                                            );
                                          },
                                        ),
                                      icon: const Icon(Icons.refresh_rounded, size: 18),
                                      label: Text(tr('active_booking_tracking.retry_payment')),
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
                                            title: Text(tr('active_booking_tracking.cancel_booking')),
                                            content: Text(tr('active_booking_tracking.are_you_sure_you_want', {'cancellationNotice': booking.cancellationNotice})),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.of(ctx).pop(false),
                                                child: Text(tr('active_booking_tracking.no')),
                                              ),
                                              ElevatedButton(
                                                onPressed: () => Navigator.of(ctx).pop(true),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: FixKaroDesignSystem.errorRose,
                                                  foregroundColor: Colors.white,
                                                ),
                                                child: Text(tr('active_booking_tracking.cancel')),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirmed == true) {
                                          final cancelled = await _bookingRepo.cancelBookingWithBackend(booking.id, reason: 'Customer cancelled pending payment');
                                          if (!cancelled && context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text(tr(_bookingRepo.cancelOutcomeUnknown ? 'err_result_unknown' : 'active_booking_tracking.could_not_cancel_the_booking'))),
                                            );
                                          }
                                        }
                                      },
                                      icon: const Icon(Icons.cancel_outlined, size: 18),
                                      label: Text(tr('active_booking_tracking.cancel')),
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
                      JobPhotosCard(booking: booking),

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
                                  Flexible(child: Text(
                                    tr('active_booking_tracking.security_verification_codes'),
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        )),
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
                                              tr('active_booking_tracking.start_job_otp'),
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
                                              tr('active_booking_tracking.share_upon_worker_arrival'),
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
                                              tr('active_booking_tracking.completion_pin'),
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
                                              tr('active_booking_tracking.share_only_after_service_completion'),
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
                                            tr('active_booking_tracking.live_location'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium,
                                          ),
                                          Text(
                                            isTrackingEligible ? trackingStatus.label : tr('active_booking_tracking.shown_once_they_set_off'),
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
                                    if (isTrackingEligible) Container(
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
                                            tr('active_booking_tracking.estimated_arrival_eta'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            (isTrackingEligible && hasAssignedPro)
                                                ? (pro.etaMinutes > 0
                                                    ? tr('active_booking_tracking.eta_mins', {'etaMinutes': pro.etaMinutes})
                                                    : tr('active_booking_tracking.on_the_way'))
                                                : statusEnum ==
                                                        BookingStatus.serviceStarted
                                                    ? tr('active_booking_tracking.service_in_progress')
                                                    : statusEnum ==
                                                            BookingStatus.serviceCompleted
                                                        ? tr('active_booking_tracking.service_completed')
                                                        : statusEnum == BookingStatus.arrived
                                                            ? tr('active_booking_tracking.pro_arrived')
                                                            : tr('active_booking_tracking.eta_pending'),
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
                                tr('active_booking_tracking.assigned_service_specialist'),
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 26,
                                    backgroundColor: FixKaroTheme.softFawn,
                                    foregroundImage: (pro.avatarUrl?.startsWith('http') ?? false) ? NetworkImage(pro.avatarUrl!) : null,
                                    child: Text(
                                      pro.name.isEmpty ? '?' : pro.name.substring(0, 1),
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
                                            Flexible(child: Text(
                                              pro.name,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge,
                                            )),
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
                                        // Only when the server says so
                                        if (pro.isVerified)
                                          Text(tr('worker_card.verified'), key: const Key('worker_verified'), style: Theme.of(context).textTheme.labelMedium),
                                        Text(
                                          pro.category,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                        if (pro.rating > 0) Row(
                                          children: [
                                            const Icon(
                                              Icons.star_rounded,
                                              color: Colors.amber,
                                              size: 16,
                                            ),
                                            Flexible(child: Text(
                                              tr('active_booking_tracking.jobs_done', {'rating': pro.rating.toStringAsFixed(1), 'completedJobs': pro.completedJobs}),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            )),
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
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => ChatScreen(booking: booking),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                                      label: Text(tr('active_booking_tracking.in_app_chat')),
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
                                      tr('active_booking_tracking.searching_for_professional'),
                                      style: Theme.of(context).textTheme.titleLarge,
                                    ),
                                    Text(
                                      tr('active_booking_tracking.matching_a_background_verified_specialist', {'locality': booking.address.locality ?? booking.address.city}),
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingLg),
                        SlowSearchNotice(since: booking.createdAt),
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

                      BookingHelpCard(booking: booking),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),

                      // Post-Service Settlement Section (UPI QR & Cash Settlement)
                      // Only once the work is done: the card says so, and the bill can still change before that (A-T04)
                      // Money already received is shown at any stage
                      if (statusEnum == BookingStatus.serviceCompleted ||
                          (statusEnum == BookingStatus.serviceStarted && booking.isPaymentSettled)) ...[
                        if (!booking.isPaymentSettled && _cashRecorder.hasRecorded(booking.id)) ...[
                          // The customer said they paid cash: wait for the professional, never ask again
                          FixKaroSectionCard(
                            key: const Key('tracking_cash_waiting'),
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                const Icon(Icons.hourglass_top_rounded, color: FixKaroTheme.softFawn, size: 22),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(tr('active_booking_tracking.cash_waiting_confirm', {'totalPrice': booking.totalPrice.toStringAsFixed(2)})),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: FixKaroDesignSystem.spacingLg),
                        ] else if (!booking.isPaymentSettled) ...[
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
                                        tr('active_booking_tracking.post_service_payment_due'),
                                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      tr('active_booking_tracking.fmt_amount_totalprice', {'totalPrice': booking.totalPrice.toStringAsFixed(2)}),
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
                                  tr('active_booking_tracking.your_service_has_been_completed'),
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: FixKaroTheme.mutedText,
                                      ),
                                ),
                                const SizedBox(height: 16),
                                if (CashPaymentRecorder.isUnanswered(booking.id) && !_cashRecorder.isRunning) ...[
                                  Text(tr('cash_claim_unanswered'), key: const Key('tracking_cash_unknown')),
                                  const SizedBox(height: 12),
                                ],
                                Row(
                                  children: [
                                    if (FeatureFlagService.instance.offerOnlinePayment &&
                                        !CashPaymentRecorder.blocksOnlinePayment(booking.id)) ...[
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        key: const Key('tracking_pay_online'),
                                        onPressed: _payBusy ? null : () => _payOnline(
                                            booking,
                                            onPaymentSuccess: () {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(
                                                  content: Text(tr('active_booking_tracking.payment_successful_thank_you')),
                                                ),
                                              );
                                            },
                                          ),
                                        icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                                        label: Text(tr('active_booking_tracking.pay_online')),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: FixKaroTheme.carbonBlack,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    ],
                                    Expanded(
                                      child: ValueListenableBuilder<bool>(
                                        valueListenable: PaymentRepository.instance.paying,
                                        builder: (_, paying, _) => OutlinedButton.icon(
                                        onPressed: paying || _cashRecorder.isRunning ? null : () async {
                                          final confirmed = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              title: Text(tr('active_booking_tracking.confirm_cash_settlement')),
                                              content: Text(
                                                tr('active_booking_tracking.confirm_cash_payment_of_paid', {'totalPrice': booking.totalPrice.toStringAsFixed(2), 'assignedProfessional': booking.assignedProfessional?.name ?? tr('active_booking_tracking.specialist')}),
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.of(ctx).pop(false),
                                                  child: Text(tr('active_booking_tracking.cancel')),
                                                ),
                                                ElevatedButton(
                                                  onPressed: () => Navigator.of(ctx).pop(true),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                                    foregroundColor: Colors.white,
                                                  ),
                                                  child: Text(tr('active_booking_tracking.confirm_cash_paid')),
                                                ),
                                              ],
                                            ),
                                          );

                                          if (confirmed == true) {
                                            // One request at a time; the booking turns settled when the professional confirms
                                            final sending = _cashRecorder.submit(booking.id, booking.totalPrice);
                                            if (mounted) setState(() {});
                                            final outcome = await sending;
                                            if (mounted) setState(() {});
                                            if (context.mounted && outcome != CashRecordOutcome.alreadyRunning) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(
                                                  content: Text(outcome == CashRecordOutcome.recorded
                                                      ? tr('active_booking_tracking.cash_payment_request_sent')
                                                      : tr(outcome == CashRecordOutcome.unknown ? 'err_result_unknown' : 'active_booking_tracking.cash_payment_not_recorded')),
                                                  backgroundColor: outcome == CashRecordOutcome.recorded ? null : FixKaroDesignSystem.errorRose,
                                                ),
                                              );
                                            }
                                          }
                                        },
                                        icon: const Icon(Icons.money_rounded, size: 18),
                                        label: Text(tr('active_booking_tracking.paid_in_cash')),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: FixKaroTheme.carbonBlack,
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                        ),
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
                                        tr('active_booking_tracking.payment_settled', {'paymentStatus': booking.paymentStatusLabel}),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      Text(
                                        tr('active_booking_tracking.settled_official_tax_invoice_available', {'totalPrice': booking.totalPrice.toStringAsFixed(2)}),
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
                                  label: Text(tr('active_booking_tracking.invoice')),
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
                              tr('active_booking_tracking.service_details_snapshot'),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            Text(tr('active_booking_tracking.service', {'service': booking.service.name})),
                            Text(tr('active_booking_tracking.recipient', {'displaySummary': booking.recipient.displaySummary})),
                            Text(tr('active_booking_tracking.address', {'fullAddress': booking.address.fullAddress})),
                            Text(tr('active_booking_tracking.date_time', {'formattedDate': booking.formattedDate, 'timeSlot': timeSlotLabel(booking.timeSlot)})),
                            Text(tr('active_booking_tracking.total_amount', {'totalPrice': booking.totalPrice.toStringAsFixed(2), 'paymentMethod': booking.paymentMethod})),
                          ],
                        ),
                      ),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.label,
                    style: TextStyle(
                      fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                      color: isDone ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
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
        title = status.label;
        description =
            tr('active_booking_tracking.reassigning_desc');
        break;
      case BookingStatus.noProfessionalAvailable:
        icon = Icons.error_outline_rounded;
        color = FixKaroDesignSystem.errorRose;
        title = status.label;
        description =
            tr('active_booking_tracking.no_pro_desc');
        break;
      case BookingStatus.failed:
        icon = Icons.cancel_outlined;
        color = FixKaroDesignSystem.errorRose;
        title = status.label;
        description =
            tr('active_booking_tracking.failed_desc');
        break;
      case BookingStatus.cancelled:
        icon = Icons.block_rounded;
        color = FixKaroDesignSystem.errorRose;
        title = status.label;
        description = cancellationReason != null && cancellationReason!.isNotEmpty
            ? tr('active_booking_tracking.cancel_reason', {'reason': cancellationReason})
            : tr('active_booking_tracking.cancelled_desc');
        break;
      default:
        icon = Icons.info_outline_rounded;
        color = FixKaroTheme.softFawn;
        title = status.label;
        description = tr('active_booking_tracking.booking_status_desc', {'status': status.label});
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
                tr('active_booking_tracking.refund_status', {'refundStatus': refundStatus, 'refundAmountPaise': refundAmountPaise != null ? " (₹${(refundAmountPaise! / 100).toStringAsFixed(0)})" : ""}),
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
                      child: Text(tr('active_booking_tracking.reschedule')),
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
                      child: Text(tr('active_booking_tracking.rebook')),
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
            title: tr('active_booking_tracking.service_delivery_spot'),
            snippet: widget.address.street,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        ),
      );
    }

    if (hasWorkerLoc) {
      final proName = widget.assignedPro?.name ?? tr('fixkaro_specialist');
      markers.add(
        Marker(
          markerId: const MarkerId('specialist_live_location'),
          position: LatLng(widget.realLocation!.latitude, widget.realLocation!.longitude),
          infoWindow: InfoWindow(
            title: tr('active_booking_tracking.live', {'proName': proName}),
            snippet: tr('active_booking_tracking.accuracy', {'meters': widget.realLocation!.accuracy.toStringAsFixed(0)}),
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
                  tr('active_booking_tracking.map'),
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
                  hasWorkerLoc ? tr('active_booking_tracking.live_badge') : widget.isTrackingEligible ? widget.trackingStatus.label.toUpperCase() : tr('active_booking_tracking.not_started_badge'),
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
          // Google Maps on the web needs a key of its own, which is not set up
          if (hasAnyCoords && !kIsWeb) ...[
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
              constraints: const BoxConstraints(minHeight: 180),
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
                    tr('active_booking_tracking.waiting_for_specialist_gps_signal'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr('active_booking_tracking.live_map_will_activate_automatically'),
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
                  tr('active_booking_tracking.address', {'fullAddress': widget.address.fullAddress}),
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
                    bookingReference: BookingRepository.instance.bookingsNotifier.value.where((b) => b.id == widget.bookingId).firstOrNull?.displayReference ?? widget.bookingId,
                    customerLatitude: widget.address.latitude,
                    customerLongitude: widget.address.longitude,
                  );
                },
                icon: const Icon(Icons.fullscreen_rounded, size: 16),
                label: Text(tr('active_booking_tracking.full_view')),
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
