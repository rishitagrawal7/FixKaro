import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/network/auth_repository.dart';
import 'core/services/customer_connectivity_service.dart';
import 'core/services/feature_flag_service.dart';
import 'core/services/storage_service.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/profile/services/customer_fcm_service.dart';
import 'firebase_options.dart';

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
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    CustomerFcmService.instance.initialize();
  } catch (e) {
    debugPrint('Firebase init error: $e');
  }

  // Restore existing customer session
  await restoreCustomerSession();

  CustomerConnectivityService.instance.initialize();
  // Fetch remote feature flags and emergency controls from backend
  FeatureFlagService.instance.refresh();

  runApp(const FixKaroApp());
}
