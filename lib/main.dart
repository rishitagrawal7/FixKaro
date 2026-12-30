import 'core/widgets/friendly_error.dart';
import 'core/network/step_up_coordinator.dart';
import 'features/auth/step_up/step_up_dialog.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/services/localization_service.dart';
import 'core/l10n/strings_customer_web.dart';
import 'core/l10n/strings_customer.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appFlavor;

import 'admin_main.dart' as admin;
import 'app.dart';
import 'core/network/auth_repository.dart';
import 'core/services/app_config_service.dart';
import 'dart:ui' show PlatformDispatcher;
import 'core/services/crash_reporting_service.dart';
import 'core/services/firebase_crash_reporting.dart';
import 'core/services/customer_connectivity_service.dart';
import 'core/services/feature_flag_service.dart';
import 'core/services/storage_service.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/profile/presentation/customer_auth_gate.dart' show kDevBypassAuth;
import 'firebase_options.dart';
import 'worker_main.dart' as worker;
import 'core/services/pricing_config_service.dart';
import 'core/services/startup_guard.dart';
import 'core/widgets/session_ended.dart';
import 'features/profile/presentation/customer_login_screen.dart';

/// Restores existing customer authentication session on app launch if tokens are present.
Future<void> restoreCustomerSession() async {
  await FixKaroStorageService.instance.init();
  FixKaroLocalization.instance.restoreCustomerLanguage();
  await AuthRepository.instance.init();

  if (AuthRepository.instance.isAuthenticated) {
    final user = AuthRepository.instance.currentUserNotifier.value;
    if (user != null) {
      if (user.role == 'CUSTOMER' || user.role == 'ADMIN' || user.role == 'STAFF') {
        // Low-end / 2G: never hold the first frame on the profile request; it finishes in the background
        await ProfileRepository.instance.onLoginSuccess(user.phone).timeout(const Duration(seconds: 3), onTimeout: () {});
      } else {
        // Non-customer roles (e.g. worker) are cleared on customer mobile app
        await AuthRepository.instance.logout();
      }
    } else {
      await ProfileRepository.instance.onLoginSuccess('').timeout(const Duration(seconds: 3), onTimeout: () {});
    }
  }
}

Future<void> main() async {
  configureReleaseLogging();
  FixKaroLocalization.addStrings(customerStrings);
  FixKaroLocalization.addStrings(customerWebStrings);
  if (appFlavor == 'worker') {
    await worker.main();
    return;
  }
  if (appFlavor == 'admin') {
    await admin.main();
    return;
  }

  WidgetsFlutterBinding.ensureInitialized();
  // A failed or stuck start-up shows a clear screen with Retry, never a blank one
  await runGuardedStartup(_startCustomerApp);
}

Future<void> _startCustomerApp() async {
  try {
    // Missing google-services / Firebase config: the app still starts, without push and crash reports
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform).timeout(const Duration(seconds: 8));
    FirebaseCrashReporting.enable();
    // Push is set up after sign-in (ProfileRepository.onLoginSuccess): no notification prompt before login (PV-04)
  } catch (e) {
    debugPrint('Firebase init error: $e');
  }

  // Restore existing customer session
  await restoreCustomerSession();

  // ── DEV BYPASS ──────────────────────────────────────────────────────────
  // When kDevBypassAuth is true (debug builds only), mark the session as
  // logged-in so Profile/Bookings render the authenticated UI immediately.
  // No OTP is sent or received. Remove this block together with kDevBypassAuth
  // in customer_auth_gate.dart to restore normal authentication.
  if (!kReleaseMode && kDebugMode && kDevBypassAuth && !ProfileRepository.instance.isLoggedInNotifier.value) {
    ProfileRepository.instance.login(); // sets isLoggedInNotifier = true
  }
  // ────────────────────────────────────────────────────────────────────────

  CustomerConnectivityService.instance.initialize();
  // Fetch remote feature flags and emergency controls from backend
  FeatureFlagService.instance.refresh();
  PricingConfigService.refresh();
  AppConfigService.instance.initialize(clientType: AppClientType.customerApp);

  FlutterError.onError = (details) {
    CrashReportingService.instance.recordError(
      details.exception,
      details.stack,
      reason: 'Flutter framework error',
    );
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    CrashReportingService.instance.recordError(error, stack, reason: 'PlatformDispatcher unhandled error');
    return true;
  };

  StepUpCoordinator.prompt = promptStepUp;
  SessionEnded.watch(FixKaroApp.navigatorKey, signInRoute: CustomerLoginScreen.routeName);
  FriendlyErrorView.install();
  runApp(const FixKaroApp(showIntro: true));
}
