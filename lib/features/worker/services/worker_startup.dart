import 'dart:async';

import 'package:flutter/foundation.dart';

/// The slow parts of starting the worker app (Firebase, the notification permission dialog and token
/// registration, the first connectivity check). They run after the first screen is on, each with its own
/// time limit, so a slow or missing network never keeps the app on a blank screen.
class WorkerStartup {
  WorkerStartup._();

  static const firebaseTimeout = Duration(seconds: 10);
  static const notificationsTimeout = Duration(seconds: 20);
  static const connectivityTimeout = Duration(seconds: 5);

  /// Starts the services in order and returns a future that always completes normally. Call it without
  /// awaiting. [onFirebaseReady] runs only if Firebase started (crash reporting needs it).
  static Future<void> startBackgroundServices({
    required Future<void> Function() initFirebase,
    required Future<void> Function() initNotifications,
    required Future<void> Function() initConnectivity,
    void Function()? onFirebaseReady,
    Duration? firebaseLimit,
    Duration? notificationsLimit,
    Duration? connectivityLimit,
  }) async {
    var firebaseUp = false;
    try {
      await initFirebase().timeout(firebaseLimit ?? firebaseTimeout);
      firebaseUp = true;
      onFirebaseReady?.call();
    } catch (e) {
      debugPrint('[Startup] Firebase not ready: $e');
    }
    // Notifications need Firebase; the connectivity check does not, so it never waits behind them
    final connectivity = _guarded('connectivity', initConnectivity, connectivityLimit ?? connectivityTimeout);
    if (firebaseUp) await _guarded('notifications', initNotifications, notificationsLimit ?? notificationsTimeout);
    await connectivity;
  }

  static Future<void> _guarded(String name, Future<void> Function() start, Duration limit) async {
    try {
      await start().timeout(limit);
    } catch (e) {
      debugPrint('[Startup] $name not ready: $e');
    }
  }
}
