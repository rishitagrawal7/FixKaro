import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../data/worker_api_client.dart';
import '../data/worker_repository.dart';
import '../domain/worker_task_model.dart';

/// Service managing worker real-time location updates
/// when worker is on active job (e.g. onTheWay).
/// Sends coordinates through existing backend endpoint (/api/v1/worker/jobs/:id/location),
/// stops immediately when job is completed, arrived, or cancelled,
/// and handles GPS unavailable and network errors gracefully.
class WorkerLocationService {
  WorkerLocationService._();
  static final WorkerLocationService instance = WorkerLocationService._();

  static const MethodChannel _locationChannel =
      MethodChannel('com.fixkaro.worker/location');

  final WorkerRepository _repository = WorkerRepository.instance;
  WorkerApiClient get _api => _repository.api;

  Timer? _activeTrackingTimer;
  String? _activeTrackingJobId;
  bool _isTracking = false;
  double? _lastSentLat;
  double? _lastSentLng;

  bool get isTracking => _isTracking;
  String? get activeTrackingJobId => _activeTrackingJobId;

  /// Start tracking for a specific en-route/active job.
  /// Periodic updates (every 15s) with distance filter to conserve battery.
  void startTrackingForJob(String jobId) {
    if (_isTracking && _activeTrackingJobId == jobId) {
      return; // Already tracking this job
    }

    stopTracking();

    _activeTrackingJobId = jobId;
    _isTracking = true;

    debugPrint('[WorkerLocationService] Starting active tracking for job: $jobId');

    // Send immediate update, then schedule interval
    _sendLocationUpdate(jobId);

    _activeTrackingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _sendLocationUpdate(jobId);
    });
  }

  /// Stop location tracking when job is finished or worker arrives/cancels.
  void stopTracking() {
    if (!_isTracking) return;
    debugPrint('[WorkerLocationService] Stopping tracking for job: $_activeTrackingJobId');
    _activeTrackingTimer?.cancel();
    _activeTrackingTimer = null;
    _activeTrackingJobId = null;
    _isTracking = false;
  }

  /// Automatically sync tracking state based on worker tasks.
  /// If any task is [WorkerTaskStatus.onTheWay], start tracking.
  /// If no task is [WorkerTaskStatus.onTheWay], ensure tracking is stopped.
  void syncWithTasks(List<WorkerTask> tasks) {
    try {
      final onTheWayTask = tasks.firstWhere(
        (t) => t.status == WorkerTaskStatus.onTheWay,
      );
      startTrackingForJob(onTheWayTask.id);
    } catch (_) {
      if (_isTracking) {
        stopTracking();
      }
    }
  }

  Future<void> _sendLocationUpdate(String jobId) async {
    if (!_isTracking || !_repository.isLoggedInNotifier.value) return;

    try {
      // Attempt platform channel GPS retrieval
      Map<dynamic, dynamic>? coords;
      try {
        coords = await _locationChannel.invokeMapMethod<dynamic, dynamic>('getCurrentPosition');
      } on PlatformException catch (pe) {
        debugPrint('[WorkerLocationService] Platform location channel: ${pe.message}');
      } on MissingPluginException {
        // Expected when testing on desktop or unattached channel
      }

      double? lat;
      double? lng;
      double? accuracy;

      if (coords != null) {
        lat = (coords['latitude'] as num?)?.toDouble();
        lng = (coords['longitude'] as num?)?.toDouble();
        accuracy = (coords['accuracy'] as num?)?.toDouble();
      }

      if (lat == null || lng == null) {
        debugPrint('[WorkerLocationService] GPS coordinates currently unavailable.');
        return;
      }

      // Avoid duplicate sending if coordinates haven't changed meaningfully (< ~5 meters)
      if (_lastSentLat != null && _lastSentLng != null) {
        final dLat = (lat - _lastSentLat!).abs();
        final dLng = (lng - _lastSentLng!).abs();
        if (dLat < 0.00005 && dLng < 0.00005) {
          return; // Minimal movement; skip to conserve battery & network
        }
      }

      _lastSentLat = lat;
      _lastSentLng = lng;

      await _api.updateLocation(
        latitude: lat,
        longitude: lng,
        accuracy: accuracy ?? 10.0,
        bookingId: jobId,
      );

      debugPrint('[WorkerLocationService] Location sent for job $jobId: ($lat, $lng)');
    } catch (e) {
      debugPrint('[WorkerLocationService] Location transmission failed: $e');
    }
  }

  void dispose() {
    stopTracking();
  }
}
