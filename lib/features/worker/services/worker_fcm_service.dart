import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import '../../../app.dart';
import '../../../core/widgets/legal_consent.dart';
import '../data/worker_repository.dart';
import '../presentation/worker_task_details_screen.dart';
import '../../../core/services/localization_service.dart';

enum WorkerNotificationTarget {
  jobDetails,
  notificationsInbox,
  earnings,
  home,
}

class WorkerNotificationRoute {
  final WorkerNotificationTarget target;
  final String? jobId;
  final String channelId;

  const WorkerNotificationRoute({
    required this.target,
    this.jobId,
    required this.channelId,
  });
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('[FCM-BG] Background notification received: ${message.messageId} - ${message.data}');
}

class WorkerFcmService {
  WorkerFcmService._();
  static final WorkerFcmService instance = WorkerFcmService._();

  static const String channelNewJob = 'fixkaro_worker_new_job_high';
  static const String channelCancellation = 'fixkaro_worker_cancellation_high';
  static const String channelGeneral = 'fixkaro_worker_general';

  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  bool _listening = false;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _messageOpenedSub;

  Future<void> initialize() async {
    try {
      // 1. Request notification permissions
      // PV-04: say why before the system prompt; never prompt when the person said "Not now"
      final current = await _fcm.getNotificationSettings();
      final mayAsk = current.authorizationStatus != AuthorizationStatus.notDetermined ||
          await explainPermission(PermissionReason.notifications);
      final settings = mayAsk
          ? await _fcm.requestPermission(
              alert: true,
              announcement: false,
              badge: true,
              carPlay: false,
              criticalAlert: false,
              provisional: false,
              sound: true,
            )
          : current;

      debugPrint('[FCM] Permission status: ${settings.authorizationStatus}');

      // Listeners are attached once; the token is sent again after every sign-in
      if (!_listening) {
        _listening = true;
        // 2. Register background handler
        FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

        // 3. Register foreground handler
        _foregroundSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          debugPrint('[FCM-FG] Message received: ${message.notification?.title} - ${message.data}');
          _handleIncomingJobMessage(message);
        });

        // 4. Handle notification tap when app opened from background
        _messageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
          debugPrint('[FCM-TAP-BG] App opened from notification: ${message.data}');
          _handleNotificationTap(message);
        });

        // 5. Handle notification tap when app launched from terminated state
        final initialMessage = await _fcm.getInitialMessage();
        if (initialMessage != null) {
          debugPrint('[FCM-TAP-TERM] App launched from notification: ${initialMessage.data}');
          _handleNotificationTap(initialMessage);
        }
      }

      // 6. Token handling & sync with backend
      final token = await _fcm.getToken();
      if (token != null && token.isNotEmpty) {
        debugPrint('[FCM] Token retrieved: ${token.substring(0, 10)}...');
        await _registerTokenWithBackend(token);
      }

      // 7. Token refresh listener
      _tokenRefreshSub ??= _fcm.onTokenRefresh.listen((newToken) async {
        debugPrint('[FCM] Token refreshed.');
        await _registerTokenWithBackend(newToken);
      });
    } catch (e) {
      debugPrint('[FCM] Initialization warning (expected on desktop/emulator without Google Play): $e');
    }
  }

  Future<void> _registerTokenWithBackend(String token) async {
    try {
      await WorkerRepository.instance.registerFcmToken(token);
    } catch (e) {
      debugPrint('[FCM] Register token with backend failed: $e');
    }
  }

  void _handleIncomingJobMessage(RemoteMessage message) {
    handleForegroundPayload(
      message.data,
      title: message.notification?.title,
      body: message.notification?.body,
    );
  }

  static WorkerNotificationRoute resolveRouteForPayload(Map<String, dynamic> data) {
    final type = (data['type'] ?? '').toString().toUpperCase();
    final rawJobId = data['jobId'] ?? data['bookingId'] ?? data['taskId'] ?? data['id'];
    final jobId = rawJobId?.toString().trim();

    final isCancel = type.contains('CANCEL');
    final channelId = isCancel
        ? channelCancellation
        : (type.contains('JOB') || type.contains('TASK') || type.contains('BOOKING')
            ? channelNewJob
            : channelGeneral);

    // A job taken away has no details screen for this worker any more
    if (jobId != null && jobId.isNotEmpty && type != 'JOB_REMOVED') {
      return WorkerNotificationRoute(
        target: WorkerNotificationTarget.jobDetails,
        jobId: jobId,
        channelId: channelId,
      );
    }
    if (type.contains('PAYOUT') || type.contains('EARNING')) {
      return WorkerNotificationRoute(
        target: WorkerNotificationTarget.earnings,
        channelId: channelGeneral,
      );
    }
    if (type.isNotEmpty) {
      return WorkerNotificationRoute(
        target: WorkerNotificationTarget.notificationsInbox,
        channelId: channelId,
      );
    }
    return const WorkerNotificationRoute(
      target: WorkerNotificationTarget.home,
      channelId: channelGeneral,
    );
  }

  static bool refreshesJobsForPayload(Map<String, dynamic> data) {
    final type = (data['type'] ?? '').toString().toUpperCase();
    return const {
      'JOB_ASSIGNED',
      'NEW_TASK',
      'BOOKING_ASSIGNED',
      'JOB_CANCELLED',
      'BOOKING_CANCELLED',
      'JOB_REMOVED',
      'JOB_RESCHEDULED',
    }.contains(type);
  }

  void handleForegroundPayload(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) {
    if (refreshesJobsForPayload(data)) {
      WorkerRepository.instance.refreshTasksFromBackend();
      WorkerRepository.instance.fetchNotificationsFromBackend();
    }

    final ctx = FixKaroApp.navigatorKey.currentContext;
    if (ctx != null && ctx.mounted && (title != null || body != null)) {
      final route = resolveRouteForPayload(data);
      final bannerText = [title, body].where((e) => e != null && e.isNotEmpty).join(': ');
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text(bannerText),
          behavior: SnackBarBehavior.floating,
          action: route.jobId != null
              ? SnackBarAction(
                  label: tr('worker.fcm_service.view'),
                  onPressed: () => navigateToJob(route.jobId!),
                )
              : null,
        ),
      );
    }
  }

  void _handleNotificationTap(RemoteMessage message) {
    final route = resolveRouteForPayload(message.data);
    if (route.target != WorkerNotificationTarget.jobDetails || route.jobId == null) {
      debugPrint('[FCM] No valid job ID in notification payload.');
      return;
    }
    navigateToJob(route.jobId!);
  }

  /// Navigates directly to the Worker task details screen.
  /// If task data isn't loaded locally yet, it fetches/refreshes it first.
  Future<void> navigateToJob(String jobId) async {
    final repo = WorkerRepository.instance;

    // Check if task exists locally; if not, fetch details from backend
    var task = repo.getTaskById(jobId);
    task ??= await repo.fetchJobDetailsFromBackend(jobId);

    // A tap that launched the app arrives before its first screen exists
    for (var i = 0; i < 50 && FixKaroApp.navigatorKey.currentState == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final navState = FixKaroApp.navigatorKey.currentState;
    if (navState == null) {
      debugPrint('[FCM] Navigator state not available yet for job $jobId');
      return;
    }

    // Push task details screen
    navState.push(
      MaterialPageRoute(
        builder: (_) => WorkerTaskDetailsScreen(taskId: jobId),
      ),
    );
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _foregroundSub?.cancel();
    _messageOpenedSub?.cancel();
  }
}
