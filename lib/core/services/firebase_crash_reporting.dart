import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../utils/redact_pii.dart';
import 'crash_reporting_service.dart';

/// Sends crashes to Firebase Crashlytics. Android release builds only: Crashlytics has no
/// web support, and debug crashes would only add noise.
class FirebaseCrashReporting extends CrashReportingService {
  /// [send] and [breadcrumb] are replaced in tests; the app uses Crashlytics.
  @visibleForTesting
  FirebaseCrashReporting({
    Future<void> Function(Object error, StackTrace? stackTrace, {String? reason})? send,
    Future<void> Function(String message)? breadcrumb,
  })  : _send = send ?? _crashlyticsSend,
        _breadcrumb = breadcrumb ?? _crashlyticsLog;

  final Future<void> Function(Object error, StackTrace? stackTrace, {String? reason}) _send;
  final Future<void> Function(String message) _breadcrumb;

  static Future<void> _crashlyticsSend(Object error, StackTrace? stackTrace, {String? reason}) =>
      FirebaseCrashlytics.instance.recordError(error, stackTrace, reason: reason);

  static Future<void> _crashlyticsLog(String message) => FirebaseCrashlytics.instance.log(message);

  /// Call after Firebase.initializeApp().
  static void enable() {
    if (kIsWeb || !kReleaseMode || defaultTargetPlatform != TargetPlatform.android) return;
    CrashReportingService.configure(FirebaseCrashReporting());
  }

  @override
  void recordError(Object error, StackTrace? stackTrace, {String? reason}) {
    // Error messages can echo what a person typed or what the server sent: redact before sending
    unawaited(
      _send(redactPii(error.toString()), stackTrace, reason: reason == null ? null : redactPii(reason))
          .catchError((_) {}),
    );
  }

  @override
  void log(String message) {
    unawaited(_breadcrumb(redactPii(message)).catchError((_) {}));
  }
}
