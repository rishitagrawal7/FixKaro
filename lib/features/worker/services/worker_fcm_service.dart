import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import '../../../app.dart';
import '../data/worker_repository.dart';
import '../presentation/worker_task_details_screen.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('[FCM-BG] Background notification received: ${message.messageId} - ${message.data}');
}

class WorkerFcmService {
  WorkerFcmService._();
  static final WorkerFcmService instance = WorkerFcmService._();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _messageOpenedSub;

  Future<void> initialize() async {
    try {
      // 1. Request notification permissions
      final settings = await _fcm.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      debugPrint('[FCM] Permission status: ${settings.authorizationStatus}');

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

      // 6. Token handling & sync with backend
      final token = await _fcm.getToken();
      if (token != null && token.isNotEmpty) {
        debugPrint('[FCM] Token retrieved: ${token.substring(0, 10)}...');
        await _registerTokenWithBackend(token);
      }

      // 7. Token refresh listener
      _tokenRefreshSub = _fcm.onTokenRefresh.listen((newToken) async {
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
    // Whenever a job assignment push is received in foreground, refresh tasks immediately
    final type = message.data['type'];
    if (type == 'JOB_ASSIGNED' || type == 'NEW_TASK' || type == 'BOOKING_ASSIGNED') {
      WorkerRepository.instance.refreshTasksFromBackend();
      WorkerRepository.instance.fetchNotificationsFromBackend();
    }
  }

  void _handleNotificationTap(RemoteMessage message) {
    final rawJobId = message.data['jobId'] ??
        message.data['bookingId'] ??
        message.data['taskId'] ??
        message.data['id'];

    if (rawJobId == null || rawJobId.toString().trim().isEmpty) {
      debugPrint('[FCM] No valid job ID in notification payload.');
      return;
    }

    final jobId = rawJobId.toString().trim();
    navigateToJob(jobId);
  }

  /// Navigates directly to the Worker task details screen.
  /// If task data isn't loaded locally yet, it fetches/refreshes it first.
  Future<void> navigateToJob(String jobId) async {
    final repo = WorkerRepository.instance;

    // Check if task exists locally; if not, fetch details from backend
    var task = repo.getTaskById(jobId);
    task ??= await repo.fetchJobDetailsFromBackend(jobId);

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
