import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'crash_reporting_service.dart';

/// Sends crashes to Firebase Crashlytics. Android release builds only: Crashlytics has no
/// web support, and debug crashes would only add noise.
class FirebaseCrashReporting extends CrashReportingService {
  FirebaseCrashReporting._();

  /// Call after Firebase.initializeApp().
  static void enable() {
    if (kIsWeb || !kReleaseMode || defaultTargetPlatform != TargetPlatform.android) return;
    CrashReportingService.configure(FirebaseCrashReporting._());
  }

  @override
  void recordError(Object error, StackTrace? stackTrace, {String? reason}) {
    unawaited(
      FirebaseCrashlytics.instance.recordError(error, stackTrace, reason: reason).catchError((_) {}),
    );
  }

  @override
  void log(String message) {
    unawaited(FirebaseCrashlytics.instance.log(message).catchError((_) {}));
  }
}
