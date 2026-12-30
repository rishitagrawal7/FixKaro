import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/user_message.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/booking_repository.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/utils/visible_poller.dart';

/// Customer-facing live worker tracking, server-derived waiting timer,
/// service confirmation, rating & review, and dispute reporting sheet.
class BookingTrackingSheet extends StatefulWidget {
  const BookingTrackingSheet({
    super.key,
    required this.bookingId,
    required this.bookingReference,
    this.customerLatitude,
    this.customerLongitude,
  });

  final String bookingId;
  final String bookingReference;
  final double? customerLatitude;
  final double? customerLongitude;

  static Future<void> show(
    BuildContext context, {
    required String bookingId,
    required String bookingReference,
    double? customerLatitude,
    double? customerLongitude,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BookingTrackingSheet(
        bookingId: bookingId,
        bookingReference: bookingReference,
        customerLatitude: customerLatitude,
        customerLongitude: customerLongitude,
      ),
    );
  }

  @override
  State<BookingTrackingSheet> createState() => _BookingTrackingSheetState();
}

class _BookingTrackingSheetState extends State<BookingTrackingSheet> {
  final BookingRepository _repo = BookingRepository.instance;
  GoogleMapController? _mapController;

  late final VisiblePoller _poller = VisiblePoller(
    interval: () => const Duration(seconds: 10),
    isVisible: () => mounted && TickerMode.valuesOf(context).enabled,
    onPoll: () => _loadTracking(silent: true),
  );
  Timer? _countdownTimer;

  bool _isLoading = true;
  bool _isConfirming = false;
  String? _errorMessage;
  Map<String, dynamic>? _trackingData;

  final ValueNotifier<Duration?> _waiting = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    _loadTracking();
    _poller.start();
  }

  /// Back from a page that covered this one: catch up now, not one interval later.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _poller.wake();
  }

  @override
  void dispose() {
    _poller.stop();
    _countdownTimer?.cancel();
    _waiting.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _loadTracking({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    final res = await _repo.fetchBookingTracking(widget.bookingId);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res != null) {
        _trackingData = res;
        _stopPollingIfTerminal();
        _syncCountdownFromServer();
        _syncMapCamera();
      } else if (!silent) {
        _errorMessage = tr('booking_tracking.load_failed');
      }
    });
  }

  void _stopPollingIfTerminal() {
    final status = _trackingData?['bookingStatus'] as String?;
    if (status == 'COMPLETED' || status == 'CANCELLED') {
      _poller.stop();
      _countdownTimer?.cancel();
    }
  }

  void _syncCountdownFromServer() {
    final arrival = _trackingData?['workerArrival'] as Map<String, dynamic>?;
    if (arrival == null || arrival['hasArrived'] != true) {
      _countdownTimer?.cancel();
      _waiting.value = null;
      return;
    }
    final expiredAtStr = arrival['waitingExpiredAt'] as String?;
    if (expiredAtStr == null) return;
    final expiredAt = DateTime.tryParse(expiredAtStr);
    if (expiredAt == null) return;

    final remaining = expiredAt.difference(DateTime.now().toUtc());
    _waiting.value = remaining.isNegative ? Duration.zero : remaining;
    _countdownTimer?.cancel();
    if (remaining.isNegative) return;

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final r = expiredAt.difference(DateTime.now().toUtc());
      _waiting.value = r.isNegative ? Duration.zero : r;
      if (r.isNegative) _countdownTimer?.cancel();
    });
  }

  void _syncMapCamera() {
    final lastKnown = _trackingData?['lastKnownLocation'] as Map<String, dynamic>?;
    if (lastKnown == null || _mapController == null) return;
    _mapController!.animateCamera(CameraUpdate.newLatLng(LatLng(
      (lastKnown['latitude'] as num).toDouble(),
      (lastKnown['longitude'] as num).toDouble(),
    )));
  }

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};
    if (widget.customerLatitude != null && widget.customerLongitude != null) {
      markers.add(Marker(
        markerId: const MarkerId('customer_service_location'),
        position: LatLng(widget.customerLatitude!, widget.customerLongitude!),
        infoWindow: InfoWindow(title: tr('booking_tracking.service_delivery_spot')),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
      ));
    }
    final lastKnown = _trackingData?['lastKnownLocation'] as Map<String, dynamic>?;
    if (lastKnown != null) {
      final workerName =
          (_trackingData?['worker'] as Map<String, dynamic>?)?['fullName'] as String? ?? tr('booking_tracking.worker');
      markers.add(Marker(
        markerId: const MarkerId('worker_live_location'),
        position: LatLng(
          (lastKnown['latitude'] as num).toDouble(),
          (lastKnown['longitude'] as num).toDouble(),
        ),
        infoWindow: InfoWindow(title: tr('booking_tracking.live', {'workerName': workerName})),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ));
    }
    return markers;
  }

  Future<void> _reportWorkerNoShow() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('booking_tracking.report_professional_no_show')),
        content: Text(
            tr('booking_tracking.report_that_the_assigned_professional')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('booking_tracking.cancel'))),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('booking_tracking.report'))),
        ],
      ),
    );
    if (confirm == true && mounted) {
      final res = await _repo.reportWorkerNoShowOnBackend(widget.bookingId);
      if (mounted && res == null && _repo.lastNoShowError != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_repo.lastNoShowError!)));
      }
      if (mounted && res != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(BookingRepository.noShowMessageKey(res)))),
        );
        _loadTracking();
      }
    }
  }

  Future<void> _confirmService() async {
    setState(() => _isConfirming = true);
    final res = await _repo.confirmServiceOnBackend(widget.bookingId);
    if (!mounted) return;
    setState(() => _isConfirming = false);
    if (res != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('booking_tracking.service_confirmed_thank_you_for'))),
      );
      _loadTracking();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('booking_tracking.unable_to_confirm_service_please'))),
      );
    }
  }

  void _showRatingModal() {
    int rating = 5;
    final commentController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(tr('booking_tracking.rate_your_service')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  return IconButton(
                    icon: Icon(
                      index < rating ? Icons.star_rounded : Icons.star_border_rounded,
                      color: Colors.amber,
                      size: 32,
                    ),
                    onPressed: () => setDialogState(() => rating = index + 1),
                  );
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commentController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: tr('booking_tracking.share_feedback_about_the_service'),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(tr('booking_tracking.skip'))),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                final res = await _repo.submitReviewOnBackend(
                  widget.bookingId,
                  rating: rating,
                  comment: commentController.text.trim().isNotEmpty ? commentController.text.trim() : null,
                );
                if (!mounted) return;
                if (res['success'] == true) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('booking_tracking.thank_you_your_review_has'))),
                  );
                  _loadTracking();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('booking_tracking.review_already'))),
                  );
                }
              },
              child: Text(tr('booking_tracking.submit_review')),
            ),
          ],
        ),
      ),
    );
  }

  void _showDisputeModal() {
    String selectedCategory = 'SERVICE_QUALITY';
    final descController = TextEditingController();
    // English names are sent to the server with the dispute; the dropdown shows them translated.
    const categories = {
      'SERVICE_QUALITY': 'Service Quality Issue',
      'WORK_NOT_COMPLETED': 'Work Not Fully Completed',
      'DAMAGE': 'Property Damage',
      'BILLING': 'Billing/Pricing Issue',
      'WORKER_CONDUCT': 'Professional Conduct',
      'OTHER': 'Other Complaint',
    };
    String categoryLabel(String key) => switch (key) {
          'SERVICE_QUALITY' => tr('booking_tracking.cat_quality'),
          'WORK_NOT_COMPLETED' => tr('booking_tracking.cat_incomplete'),
          'DAMAGE' => tr('booking_tracking.cat_damage'),
          'BILLING' => tr('booking_tracking.cat_billing'),
          'WORKER_CONDUCT' => tr('booking_tracking.cat_conduct'),
          'OTHER' => tr('booking_tracking.cat_other'),
          _ => key,
        };

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(tr('booking_tracking.report_an_issue_dispute')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('booking_tracking.category'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: selectedCategory,
                  items: categories.entries.map((e) {
                    return DropdownMenuItem(value: e.key, child: Text(categoryLabel(e.key)));
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() {
                        selectedCategory = val;
                        if (val != 'OTHER') descController.clear();
                      });
                    }
                  },
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                ),
                if (selectedCategory == 'OTHER') ...[
                  const SizedBox(height: 12),
                  Text(tr('booking_tracking.describe_your_issue'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: descController,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 500,
                    decoration: InputDecoration(
                      hintText: tr('booking_tracking.please_describe_what_went_wrong'),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(tr('booking_tracking.cancel'))),
            ElevatedButton(
              onPressed: () async {
                final desc = descController.text.trim();
                if (selectedCategory == 'OTHER' && desc.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('booking_tracking.please_describe_your_issue'))),
                  );
                  return;
                }
                Navigator.pop(dialogContext);
                Object? failure;
                final res = await _repo.createDisputeOnBackend(
                  widget.bookingId,
                  category: selectedCategory,
                  subject: categories[selectedCategory] ?? 'Complaint',
                  description: desc.isNotEmpty ? desc : (categories[selectedCategory] ?? 'Complaint'),
                  onError: (e) => failure = e,
                );
                if (!mounted) return;
                if (res != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('booking_tracking.dispute_submitted_our_support_team'))),
                  );
                  _loadTracking();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    // Already reported, signed out, offline: each said as such
                    SnackBar(content: Text(userMessage(failure ?? '', fallbackKey: 'booking_tracking.unable_to_submit_dispute_or'))),
                  );
                }
              },
              child: Text(tr('booking_tracking.submit_report')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(context),
            const SizedBox(height: FixKaroDesignSystem.spacingMd),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_errorMessage != null)
              _buildError()
            else
              Expanded(child: SingleChildScrollView(child: _buildContent(context))),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('booking_tracking.live_worker_tracking'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text(tr('booking_tracking.ref', {'bookingReference': widget.bookingReference}),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroTheme.mutedText)),
            ],
          ),
        ),
        IconButton(onPressed: _loadTracking, icon: const Icon(Icons.refresh_rounded), tooltip: tr('booking_tracking.refresh')),
        IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
      ],
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            const Icon(Icons.wifi_off_rounded, size: 36, color: Colors.orange),
            const SizedBox(height: 8),
            Text(_errorMessage!, style: const TextStyle(color: FixKaroTheme.mutedText)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _loadTracking, child: Text(tr('booking_tracking.retry'))),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final status = _trackingData?['bookingStatus'] as String? ?? 'CONFIRMED';
    final isAssigned = _trackingData?['isAssigned'] == true;
    final worker = _trackingData?['worker'] as Map<String, dynamic>?;
    final eta = _trackingData?['eta'] as Map<String, dynamic>?;
    final lastKnown = _trackingData?['lastKnownLocation'] as Map<String, dynamic>?;
    final arrival = _trackingData?['workerArrival'] as Map<String, dynamic>?;
    final progress = _trackingData?['executionProgress'] as String? ?? 'NOT_STARTED';
    final confirmedAt = _trackingData?['customerConfirmedAt'] as String?;

    final workerArrived = arrival?['hasArrived'] == true;
    final arrivedAtStr = arrival?['arrivedAt'] as String?;
    final waitingExpired = arrival?['waitingExpired'] == true;

    final defaultLat = lastKnown != null
        ? (lastKnown['latitude'] as num).toDouble()
        : (widget.customerLatitude ?? 28.6139);
    final defaultLng = lastKnown != null
        ? (lastKnown['longitude'] as num).toDouble()
        : (widget.customerLongitude ?? 77.2090);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 200,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: FixKaroDesignSystem.cardBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: GoogleMap(
            initialCameraPosition: CameraPosition(target: LatLng(defaultLat, defaultLng), zoom: 14.0),
            markers: _buildMarkers(),
            onMapCreated: (c) => _mapController = c,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),
        ),
        const SizedBox(height: 12),
        _StatusBadge(status: status, progress: progress),
        const SizedBox(height: 10),
        if (workerArrived && arrivedAtStr != null) ...[
          ValueListenableBuilder<Duration?>(
            valueListenable: _waiting,
            builder: (_, remaining, _) => _ArrivalWaitingCard(
              arrivedAtStr: arrivedAtStr,
              waitingExpired: waitingExpired,
              remainingWaiting: remaining,
              isTerminal: status == 'COMPLETED' || status == 'CANCELLED',
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (!workerArrived && isAssigned) ...[
          _EtaCard(eta: eta),
          const SizedBox(height: 10),
        ],
        if (progress == 'READY_FOR_COMPLETION' || progress == 'COMPLETED' || status == 'COMPLETED') ...[
          _ConfirmationCard(confirmedAt: confirmedAt),
          const SizedBox(height: 10),
        ],
        if (isAssigned && worker != null) ...[
          _WorkerInfoTile(worker: worker),
          const SizedBox(height: 10),
        ],
        _ActionButtons(
          status: status,
          progress: progress,
          workerArrived: workerArrived,
          waitingExpired: waitingExpired,
          confirmedAt: confirmedAt,
          isConfirming: _isConfirming,
          onConfirm: _confirmService,
          onReportNoShow: _reportWorkerNoShow,
          onRateService: _showRatingModal,
          onReportDispute: _showDisputeModal,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status, required this.progress});
  final String status;
  final String progress;

  (String, Color) get _display {
    if (status == 'COMPLETED') return (tr('booking_tracking.st_completed'), Colors.green);
    if (status == 'CANCELLED') return (tr('booking_tracking.st_cancelled'), Colors.red);
    if (progress == 'READY_FOR_COMPLETION') return (tr('booking_tracking.st_ready'), Colors.orange);
    if (progress == 'IN_PROGRESS' || status == 'WORK_IN_PROGRESS') return (tr('booking_tracking.st_in_progress'), Colors.blue);
    if (status == 'WORKER_EN_ROUTE') return (tr('booking_tracking.st_on_the_way'), const Color(0xFF7B5EA7));
    if (status == 'ASSIGNED') return (tr('booking_tracking.st_assigned'), const Color(0xFF4A90D9));
    // Nobody yet, or the last one was taken off the job: not the same as a plain confirmation
    if (status == 'ASSIGNING_WORKER') return (tr('booking_tracking.st_searching'), Colors.orange);
    return (tr('booking_tracking.st_confirmed'), Colors.teal);
  }

  @override
  Widget build(BuildContext context) {
    final (label, color) = _display;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(children: [
        CircleAvatar(backgroundColor: color, radius: 5),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14))),
      ]),
    );
  }
}

class _ArrivalWaitingCard extends StatelessWidget {
  const _ArrivalWaitingCard({
    required this.arrivedAtStr,
    required this.waitingExpired,
    required this.remainingWaiting,
    required this.isTerminal,
  });
  final String arrivedAtStr;
  final bool waitingExpired;
  final Duration? remainingWaiting;
  final bool isTerminal;

  @override
  Widget build(BuildContext context) {
    final arrivedAt = DateTime.tryParse(arrivedAtStr)?.toLocal();
    final timeDisplay = arrivedAt != null
        ? '${arrivedAt.hour.toString().padLeft(2, '0')}:${arrivedAt.minute.toString().padLeft(2, '0')}'
        : '--:--';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.location_on_rounded, color: Colors.green, size: 20),
          const SizedBox(width: 8),
          Text(tr('booking_tracking.professional_arrived_at', {'timeDisplay': timeDisplay}),
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 15)),
        ]),
        if (!isTerminal) ...[
          const SizedBox(height: 8),
          if (!waitingExpired && remainingWaiting != null && remainingWaiting!.inSeconds > 0)
            _CountdownRow(remaining: remainingWaiting!)
          else if (waitingExpired)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                tr('booking_tracking.waiting_period_has_expired_please'),
                style: TextStyle(color: Colors.orange, fontSize: 13),
              ),
            ),
        ],
      ]),
    );
  }
}

class _CountdownRow extends StatelessWidget {
  const _CountdownRow({required this.remaining});
  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final mins = remaining.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
    return Row(children: [
      const Icon(Icons.timer_outlined, size: 18, color: Colors.green),
      const SizedBox(width: 6),
      Text(tr('booking_tracking.waiting_period_expires_in', {'mins': mins, 'secs': secs}),
          style: const TextStyle(fontSize: 13, color: Colors.green, fontWeight: FontWeight.w600)),
    ]);
  }
}

class _EtaCard extends StatelessWidget {
  const _EtaCard({required this.eta});
  final Map<String, dynamic>? eta;

  @override
  Widget build(BuildContext context) {
    final mins = eta?['estimatedMinutes'] as num?;
    final distKm = eta?['distanceKm'] as num?;
    if (mins == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(Icons.location_off_outlined, color: Colors.grey, size: 20),
          SizedBox(width: 8),
          Expanded(child: Text(tr('booking_tracking.live_location_unavailable_using_dispatch'), style: TextStyle(color: Colors.grey, fontSize: 12))),
        ]),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        const CircleAvatar(backgroundColor: Colors.blue, radius: 18, child: Icon(Icons.timer_outlined, color: Colors.white, size: 18)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('booking_tracking.eta_mins', {'mins': mins.toInt()}), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue, fontSize: 15)),
          if (distKm != null)
            Text(tr('booking_tracking.km_away', {'distKm': distKm.toStringAsFixed(1)}), style: TextStyle(fontSize: 12, color: Colors.blue.shade700)),
        ])),
      ]),
    );
  }
}

class _ConfirmationCard extends StatelessWidget {
  const _ConfirmationCard({required this.confirmedAt});
  final String? confirmedAt;

  @override
  Widget build(BuildContext context) {
    if (confirmedAt != null) {
      final dt = DateTime.tryParse(confirmedAt!)?.toLocal();
      final display = dt != null
          ? '${dt.day}/${dt.month} at ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
          : '';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.green.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.green.withValues(alpha: 0.35)),
        ),
        child: Row(children: [
          const Icon(Icons.check_circle_rounded, color: Colors.green, size: 24),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('booking_tracking.service_confirmed'), style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 15)),
            if (display.isNotEmpty)
              Text(tr('booking_tracking.confirmed_on', {'display': display}), style: TextStyle(fontSize: 12, color: Colors.green.shade700)),
          ])),
        ]),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Icon(Icons.pending_outlined, color: Colors.orange, size: 22),
        SizedBox(width: 10),
        Expanded(child: Text(
          tr('booking_tracking.the_professional_has_completed_the'),
          style: TextStyle(color: Colors.orange, fontSize: 13),
        )),
      ]),
    );
  }
}

class _WorkerInfoTile extends StatelessWidget {
  const _WorkerInfoTile({required this.worker});
  final Map<String, dynamic> worker;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: FixKaroTheme.softFawn,
        child: Text((worker['fullName'] as String? ?? 'W')[0].toUpperCase(),
            style: const TextStyle(fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
      ),
      title: Text(worker['fullName'] as String? ?? tr('booking_tracking.service_professional'),
          style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Row(children: [
        const Icon(Icons.star_rounded, size: 16, color: Colors.amber),
        const SizedBox(width: 4),
        Text(tr('booking_tracking.jobs', {'rating': worker['ratingAvg'] ?? '0.0', 'jobs': worker['totalJobs'] ?? 0})),
      ]),
    );
  }
}

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({
    required this.status,
    required this.progress,
    required this.workerArrived,
    required this.waitingExpired,
    required this.confirmedAt,
    required this.isConfirming,
    required this.onConfirm,
    required this.onReportNoShow,
    required this.onRateService,
    required this.onReportDispute,
  });
  final String status;
  final String progress;
  final bool workerArrived;
  final bool waitingExpired;
  final String? confirmedAt;
  final bool isConfirming;
  final VoidCallback onConfirm;
  final VoidCallback onReportNoShow;
  final VoidCallback onRateService;
  final VoidCallback onReportDispute;

  @override
  Widget build(BuildContext context) {
    final isTerminal = status == 'COMPLETED' || status == 'CANCELLED';
    // Only after the professional marks the work ready: before that the server refuses the confirmation (B-04)
    final canConfirm = progress == 'READY_FOR_COMPLETION' && confirmedAt == null && !isTerminal;
    final isCompleted = status == 'COMPLETED' || confirmedAt != null;
    final canReportNoShow = !isTerminal &&
        (status == 'ASSIGNED' || status == 'WORKER_EN_ROUTE') &&
        (waitingExpired || !workerArrived);

    return Column(children: [
      if (canConfirm)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isConfirming ? null : onConfirm,
              icon: isConfirming
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_circle_outline_rounded),
              label: Text(isConfirming ? tr('booking_tracking.confirming') : tr('booking_tracking.confirm_completed')),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ),
      if (isCompleted) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onRateService,
              icon: const Icon(Icons.star_rate_rounded, color: Colors.amber),
              label: Text(tr('booking_tracking.rate_review_service')),
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.softFawn,
                foregroundColor: FixKaroTheme.carbonBlack,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onReportDispute,
              icon: const Icon(Icons.report_problem_outlined, size: 18, color: Colors.redAccent),
              label: Text(tr('booking_tracking.report_an_issue_dispute'), style: TextStyle(color: Colors.redAccent)),
            ),
          ),
        ),
      ],
      if (canReportNoShow)
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onReportNoShow,
            icon: const Icon(Icons.person_off_outlined, size: 18, color: Colors.orange),
            label: Text(tr('booking_tracking.report_professional_no_show'), style: TextStyle(color: Colors.orange)),
          ),
        ),
    ]);
  }
}