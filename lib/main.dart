import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appFlavor;

import 'admin_main.dart' as admin;
import 'app.dart';
import 'core/network/auth_repository.dart';
import 'core/services/customer_connectivity_service.dart';
import 'core/services/feature_flag_service.dart';
import 'core/services/storage_service.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/profile/presentation/customer_auth_gate.dart' show kDevBypassAuth;
import 'features/profile/services/customer_fcm_service.dart';
import 'firebase_options.dart';
import 'worker_main.dart' as worker;

/// Restores existing customer authentication session on app launch if tokens are present.
Future<void> restoreCustomerSession() async {
  await FixKaroStorageService.instance.init();
  await AuthRepository.instance.init();

  if (AuthRepository.instance.isAuthenticated) {
    final user = AuthRepository.instance.currentUserNotifier.value;
    if (user != null) {
      if (user.role == 'CUSTOMER' || user.role == 'ADMIN' || user.role == 'STAFF') {
        await ProfileRepository.instance.onLoginSuccess(user.phone);
      } else {
        // Non-customer roles (e.g. worker) are cleared on customer mobile app
        await AuthRepository.instance.logout();
      }
    } else {
      await ProfileRepository.instance.onLoginSuccess('');
    }
  }
}

Future<void> main() async {
  if (appFlavor == 'worker') {
    await worker.main();
    return;
  }
  if (appFlavor == 'admin') {
    await admin.main();
    return;
  }

  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    CustomerFcmService.instance.initialize();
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
  if (kDebugMode && kDevBypassAuth && !ProfileRepository.instance.isLoggedInNotifier.value) {
    ProfileRepository.instance.login(); // sets isLoggedInNotifier = true
  }
  // ────────────────────────────────────────────────────────────────────────

  CustomerConnectivityService.instance.initialize();
  // Fetch remote feature flags and emergency controls from backend
  FeatureFlagService.instance.refresh();

  runApp(const FixKaroApp());
}
