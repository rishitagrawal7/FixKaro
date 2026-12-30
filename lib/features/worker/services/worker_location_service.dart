import 'dart:async';
import '../../../core/services/localization_service.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../../../app.dart';
import '../data/worker_repository.dart';
import '../presentation/widgets/worker_consent.dart';
import '../domain/worker_task_model.dart';
import '../../booking/data/tracking_repository.dart';

enum WorkerGpsStatus {
  idle,
  requestingPermission,
  permissionDenied,
  permissionDeniedForever,
  gpsDisabled,
  acquiring,
  active,
  networkOffline,
  error,
}

class WorkerGpsTelemetry {
  final WorkerGpsStatus status;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final double? heading;
  final double? speed;
  final DateTime? timestamp;
  final DateTime? lastSentAt;
  final String? errorMessage;
  final String? activeJobId;

  const WorkerGpsTelemetry({
    this.status = WorkerGpsStatus.idle,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.heading,
    this.speed,
    this.timestamp,
    this.lastSentAt,
    this.errorMessage,
    this.activeJobId,
  });

  bool get isLive =>
      status == WorkerGpsStatus.active &&
      latitude != null &&
      longitude != null;

  String get statusDisplay {
    switch (status) {
      case WorkerGpsStatus.idle:
        return tr('worker.gps.standby');
      case WorkerGpsStatus.requestingPermission:
        return tr('worker.gps.requesting_permission');
      case WorkerGpsStatus.permissionDenied:
        return tr('worker.gps.permission_denied');
      case WorkerGpsStatus.permissionDeniedForever:
        return tr('worker.gps.blocked');
      case WorkerGpsStatus.gpsDisabled:
        return tr('worker.gps.off');
      case WorkerGpsStatus.acquiring:
        return tr('worker.gps.acquiring');
      case WorkerGpsStatus.active:
        return accuracy != null
            ? tr('worker.gps.live_accuracy', {'meters': accuracy!.toStringAsFixed(0)})
            : tr('worker.gps.live');
      case WorkerGpsStatus.networkOffline:
        return tr('worker.gps.offline_queued');
      case WorkerGpsStatus.error:
        return errorMessage ?? tr('worker.gps.error');
    }
  }

  WorkerGpsTelemetry copyWith({
    WorkerGpsStatus? status,
    double? latitude,
    double? longitude,
    double? accuracy,
    double? heading,
    double? speed,
    DateTime? timestamp,
    DateTime? lastSentAt,
    String? errorMessage,
    String? activeJobId,
  }) {
    return WorkerGpsTelemetry(
      status: status ?? this.status,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracy: accuracy ?? this.accuracy,
      heading: heading ?? this.heading,
      speed: speed ?? this.speed,
      timestamp: timestamp ?? this.timestamp,
      lastSentAt: lastSentAt ?? this.lastSentAt,
      errorMessage: errorMessage ?? this.errorMessage,
      activeJobId: activeJobId ?? this.activeJobId,
    );
  }
}

/// Offline coordinate queue entry
class _QueuedLocationSample {
  final double latitude;
  final double longitude;
  final double accuracy;
  final double heading;
  final double speed;
  final DateTime timestamp;
  final String bookingId;

  _QueuedLocationSample({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.heading,
    required this.speed,
    required this.timestamp,
    required this.bookingId,
  });

  bool get isExpired =>
      DateTime.now().difference(timestamp).inMinutes >= 3;
}

/// Production Service managing worker real-time GPS location telemetry.
/// Uses Geolocator with Android Foreground Service notification support,
/// battery-efficient distance filtering, stale location rejection,
/// offline queueing with expiry, and instant teardown on arrival/completion.
class WorkerLocationService {
  WorkerLocationService._();
  static final WorkerLocationService instance = WorkerLocationService._();

  final WorkerRepository _repository = WorkerRepository.instance;

  final ValueNotifier<WorkerGpsTelemetry> telemetryNotifier =
      ValueNotifier<WorkerGpsTelemetry>(const WorkerGpsTelemetry());

  StreamSubscription<Position>? _positionStreamSub;
  Timer? _activeTrackingTimer;
  String? _activeTrackingJobId;
  bool _isTracking = false;
  /// Bumped by every stop, so a start that is still waiting on the GPS knows it has been overtaken.
  int _generation = 0;

  double? _lastSentLat;
  double? _lastSentLng;
  DateTime? _lastSentAt;
  /// When the live location stream last gave a usable fix. The 15-second backup check stays quiet while it is healthy.
  DateTime? _lastStreamFixAt;

  /// The backup check only asks the GPS for a fix when the stream has gone quiet, so the two never run
  /// together (that doubled battery use and radio wake-ups on cheap phones).
  @visibleForTesting
  static bool backupPollNeeded({required DateTime now, DateTime? lastStreamFixAt, Duration quiet = const Duration(seconds: 30)}) =>
      lastStreamFixAt == null || now.difference(lastStreamFixAt) > quiet;

  final List<_QueuedLocationSample> _offlineQueue = [];

  bool get isTracking => _isTracking;
  String? get activeTrackingJobId => _activeTrackingJobId;

  /// Start tracking for a specific active job (e.g. en-route / onTheWay).
  Future<void> startTrackingForJob(String jobId) async {
    if (_isTracking && _activeTrackingJobId == jobId) {
      return; // Already actively tracking this job
    }

    stopTracking();

    final generation = _generation;
    _activeTrackingJobId = jobId;
    _isTracking = true;

    _updateTelemetry(
      status: WorkerGpsStatus.acquiring,
      activeJobId: jobId,
    );

    debugPrint('[WorkerLocationService] Starting active tracking for job: $jobId');

    // 1. Verify permissions and GPS service status
    final hasPermission = await _ensurePermissionsAndService();
    if (!hasPermission || generation != _generation) {
      return;
    }

    // 2. Immediate position lock attempt
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (_isTracking && _isPositionValidAndFresh(pos)) {
        await _processAndSendPosition(pos, jobId);
      }
    } catch (e) {
      debugPrint('[WorkerLocationService] Initial getCurrentPosition lock: $e');
    }

    // The read above can take 8 s: opening a stream for a finished job would leave GPS running
    if (generation != _generation) return;

    // 3. Android Foreground Service Location Stream
    try {
      late final LocationSettings locationSettings;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        locationSettings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15, // 15m distance threshold to conserve battery
          forceLocationManager: false,
          intervalDuration: const Duration(seconds: 10),
          foregroundNotificationConfig: ForegroundNotificationConfig(
            notificationTitle: tr('worker.gps.notification_title'),
            notificationText: tr('worker.gps.notification_text'),
            enableWakeLock: true,
          ),
        );
      } else {
        locationSettings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
        );
      }

      _positionStreamSub = Geolocator.getPositionStream(
        locationSettings: locationSettings,
      ).listen(
        (Position pos) {
          if (_isTracking && _isPositionValidAndFresh(pos)) {
            _lastStreamFixAt = DateTime.now();
            _processAndSendPosition(pos, jobId);
          }
        },
        onError: (err) {
          debugPrint('[WorkerLocationService] Position stream error: $err');
          final errStr = err.toString().toLowerCase();
          if (errStr.contains('permission') || err is PermissionDeniedException) {
            _updateTelemetry(
              status: WorkerGpsStatus.permissionDenied,
              errorMessage: tr('worker.gps.permission_revoked'),
            );
          } else if (errStr.contains('disabled') || errStr.contains('service') || err is LocationServiceDisabledException) {
            _updateTelemetry(
              status: WorkerGpsStatus.gpsDisabled,
              errorMessage: tr('worker.gps.hardware_off'),
            );
          } else {
            _updateTelemetry(
              status: WorkerGpsStatus.error,
              errorMessage: tr('worker.gps.error'),
            );
          }
        },
      );
    } catch (e) {
      debugPrint('[WorkerLocationService] getPositionStream setup failed: $e');
    }

    // 4. Periodic backup heartbeat every 15s in case OS pauses stream
    _activeTrackingTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (!_isTracking || _activeTrackingJobId == null) return;
      if (!backupPollNeeded(now: DateTime.now(), lastStreamFixAt: _lastStreamFixAt)) return;
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 6),
          ),
        );
        if (_isTracking && _isPositionValidAndFresh(pos)) {
          await _processAndSendPosition(pos, _activeTrackingJobId!);
        }
      } on PermissionDeniedException {
        _updateTelemetry(
          status: WorkerGpsStatus.permissionDenied,
          errorMessage: tr('worker.gps.permission_revoked'),
        );
      } on LocationServiceDisabledException {
        _updateTelemetry(
          status: WorkerGpsStatus.gpsDisabled,
          errorMessage: tr('worker.gps.hardware_off'),
        );
      } catch (_) {}
    });
  }

  /// App lifecycle foreground hook to recheck GPS availability safely
  Future<void> onAppResumed() async {
    if (!_isTracking || _activeTrackingJobId == null) return;
    try {
      final hasPermission = await _ensurePermissionsAndService();
      if (!hasPermission) return;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
      if (_isTracking && _isPositionValidAndFresh(pos)) {
        await _processAndSendPosition(pos, _activeTrackingJobId!);
      }
    } catch (_) {}
  }

  /// Stop location tracking when job is finished, arrived, or cancelled.
  void stopTracking() {
    if (!_isTracking && _activeTrackingJobId == null) return;
    debugPrint('[WorkerLocationService] Stopping tracking for job: $_activeTrackingJobId');
    _generation++;
    _positionStreamSub?.cancel();
    _positionStreamSub = null;
    _activeTrackingTimer?.cancel();
    _activeTrackingTimer = null;
    _activeTrackingJobId = null;
    _isTracking = false;
    _lastSentLat = null;
    _lastSentLng = null;
    _lastSentAt = null;
    _lastStreamFixAt = null;
    _offlineQueue.clear();

    _updateTelemetry(
      status: WorkerGpsStatus.idle,
      activeJobId: null,
    );
  }

  /// Automatically sync tracking state based on worker tasks.
  void syncWithTasks(List<WorkerTask> tasks) {
    try {
      final onTheWayTask = tasks.firstWhere(
        (t) =>
            t.status == WorkerTaskStatus.onTheWay &&
            !t.timeline.any((entry) => entry.title.contains('Arrived')),
      );
      startTrackingForJob(onTheWayTask.id);
    } catch (_) {
      if (_isTracking) {
        stopTracking();
      }
    }
  }

  /// Request permissions and verify service is enabled
  Future<bool> _ensurePermissionsAndService() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _updateTelemetry(status: WorkerGpsStatus.gpsDisabled);
        return false;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        // PJ-43: say why and when location is used before the system prompt (asked once)
        if (!WorkerConsent.locationDisclosureAccepted) {
          final ctx = FixKaroApp.navigatorKey.currentContext;
          final agreed = ctx != null && ctx.mounted && await showWorkerLocationDisclosure(ctx);
          if (!agreed) {
            _updateTelemetry(status: WorkerGpsStatus.permissionDenied);
            return false;
          }
        }
        _updateTelemetry(status: WorkerGpsStatus.requestingPermission);
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _updateTelemetry(status: WorkerGpsStatus.permissionDenied);
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _updateTelemetry(status: WorkerGpsStatus.permissionDeniedForever);
        return false;
      }

      return true;
    } catch (e) {
      debugPrint('[WorkerLocationService] Permission check error: $e');
      return false;
    }
  }

  /// Check coordinate boundary, reject zero-island and stale positions (>60s)
  bool _isPositionValidAndFresh(Position pos) {
    if (pos.latitude < -90.0 || pos.latitude > 90.0) return false;
    if (pos.longitude < -180.0 || pos.longitude > 180.0) return false;
    if (pos.latitude == 0.0 && pos.longitude == 0.0) return false;

    // Discard stale location (>60 seconds old)
    final diff = DateTime.now().difference(pos.timestamp).inSeconds.abs();
    if (diff > 60) {
      debugPrint('[WorkerLocationService] Discarding stale position sample ($diff s old)');
      return false;
    }
    return true;
  }

  /// Distance and interval filter to avoid flooding network & draining battery
  bool _shouldSendSample(Position pos) {
    if (_lastSentLat == null || _lastSentLng == null || _lastSentAt == null) {
      return true;
    }
    final dLat = (pos.latitude - _lastSentLat!).abs();
    final dLng = (pos.longitude - _lastSentLng!).abs();
    final elapsedSec = DateTime.now().difference(_lastSentAt!).inSeconds;

    // Significant movement (~15m) or heartbeat elapsed (25s)
    if (dLat > 0.00015 || dLng > 0.00015 || elapsedSec >= 25) {
      return true;
    }
    return false;
  }

  Position? _lastFix;
  DateTime? _lastFixAt;

  /// The last valid fix from live tracking, if under [maxAge] old. Arrival falls back to it
  /// when a fresh GPS read is slow (cold GPS indoors), so the radius check still has a location.
  Position? recentFix({Duration maxAge = const Duration(minutes: 2), DateTime? now}) {
    final at = _lastFixAt;
    if (_lastFix == null || at == null) return null;
    return (now ?? DateTime.now()).difference(at) <= maxAge ? _lastFix : null;
  }

  @visibleForTesting
  void recordFixForTesting(Position pos, DateTime at) {
    _lastFix = pos;
    _lastFixAt = at;
  }

  Future<void> _processAndSendPosition(Position pos, String jobId) async {
    _lastFix = pos;
    _lastFixAt = DateTime.now();
    if (!_isTracking || !_repository.isLoggedInNotifier.value) return;

    if (!_shouldSendSample(pos)) return;

    final now = DateTime.now();

    // Flush any pending non-expired offline samples first
    await _flushOfflineQueue();

    try {
      final success = await _repository.updateLocation(
        latitude: pos.latitude,
        longitude: pos.longitude,
        accuracy: pos.accuracy,
        heading: pos.heading,
        speed: pos.speed,
        timestamp: pos.timestamp,
        bookingId: jobId,
      );

      if (success) {
        _lastSentLat = pos.latitude;
        _lastSentLng = pos.longitude;
        _lastSentAt = now;

        _updateTelemetry(
          status: WorkerGpsStatus.active,
          latitude: pos.latitude,
          longitude: pos.longitude,
          accuracy: pos.accuracy,
          heading: pos.heading,
          speed: pos.speed,
          timestamp: pos.timestamp,
          lastSentAt: now,
          activeJobId: jobId,
        );

        // Broadcast to customer tracking repository
        WorkerTrackingRepository.instance.updateRealLocation(
          TrackingLocation(
            latitude: pos.latitude,
            longitude: pos.longitude,
            accuracy: pos.accuracy,
            heading: pos.heading,
            speed: pos.speed,
            timestamp: pos.timestamp,
            isOnline: true,
            status: TrackingStatusState.live,
          ),
        );
      } else {
        _enqueueOfflineSample(pos, jobId);
        _updateTelemetry(status: WorkerGpsStatus.networkOffline);
      }
    } catch (e) {
      debugPrint('[WorkerLocationService] Location transmission failed: $e');
      _enqueueOfflineSample(pos, jobId);
      _updateTelemetry(status: WorkerGpsStatus.networkOffline);
    }
  }

  void _enqueueOfflineSample(Position pos, String jobId) {
    if (_offlineQueue.length >= 5) {
      _offlineQueue.removeAt(0); // Bound queue to prevent memory leak
    }
    _offlineQueue.add(_QueuedLocationSample(
      latitude: pos.latitude,
      longitude: pos.longitude,
      accuracy: pos.accuracy,
      heading: pos.heading,
      speed: pos.speed,
      timestamp: pos.timestamp,
      bookingId: jobId,
    ));
  }

  Future<void> _flushOfflineQueue() async {
    if (_offlineQueue.isEmpty) return;

    // Purge expired entries (>3 minutes old) to NEVER replay stale coordinates as live
    _offlineQueue.removeWhere((s) => s.isExpired);

    if (_offlineQueue.isEmpty) return;

    final recentSample = _offlineQueue.removeLast();
    _offlineQueue.clear(); // Only send latest valid sample

    try {
      await _repository.updateLocation(
        latitude: recentSample.latitude,
        longitude: recentSample.longitude,
        accuracy: recentSample.accuracy,
        heading: recentSample.heading,
        speed: recentSample.speed,
        timestamp: recentSample.timestamp,
        bookingId: recentSample.bookingId,
      );
    } catch (_) {}
  }

  void _updateTelemetry({
    required WorkerGpsStatus status,
    double? latitude,
    double? longitude,
    double? accuracy,
    double? heading,
    double? speed,
    DateTime? timestamp,
    DateTime? lastSentAt,
    String? errorMessage,
    String? activeJobId,
  }) {
    telemetryNotifier.value = telemetryNotifier.value.copyWith(
      status: status,
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      heading: heading,
      speed: speed,
      timestamp: timestamp,
      lastSentAt: lastSentAt,
      errorMessage: errorMessage,
      activeJobId: activeJobId,
    );
  }

  void dispose() {
    stopTracking();
    telemetryNotifier.dispose();
  }
}
