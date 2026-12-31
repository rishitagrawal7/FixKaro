import 'core/widgets/offline_host.dart';
import 'core/widgets/friendly_error.dart';
import 'core/services/customer_connectivity_service.dart';
import 'core/services/startup_guard.dart';
import 'app.dart';
import 'core/widgets/session_ended.dart';
import 'package:flutter/material.dart';
import 'core/l10n/strings_customer_web.dart';
import 'core/l10n/strings_customer.dart';
import 'core/design_system/fixkaro_design_system.dart';
import 'core/network/auth_repository.dart';
import 'core/services/feature_flag_service.dart';
import 'dart:ui' show PlatformDispatcher;
import 'core/services/app_config_service.dart';
import 'core/services/crash_reporting_service.dart';
import 'core/services/localization_service.dart';
import 'core/services/storage_service.dart';
import 'core/theme/fixkaro_theme.dart';
import 'features/customer_web/presentation/customer_web_shell.dart';
import 'features/profile/data/profile_repository.dart';
import 'core/services/pricing_config_service.dart';

void main() async {
  FixKaroLocalization.addStrings(customerStrings);
  FixKaroLocalization.addStrings(customerWebStrings);
  configureReleaseLogging();
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize storage and restore customer session if available
  await FixKaroStorageService.instance.init();
  FixKaroLocalization.instance.restoreCustomerLanguage();
  await AuthRepository.instance.init();
  // Fetch remote feature flags and emergency controls from backend
  FeatureFlagService.instance.refresh();
  PricingConfigService.refresh();
  AppConfigService.instance.initialize(clientType: AppClientType.customerWeb);

  if (AuthRepository.instance.isAuthenticated) {
    final user = AuthRepository.instance.currentUserNotifier.value;
    if (user != null) {
      if (user.role == 'CUSTOMER' || user.role == 'ADMIN' || user.role == 'STAFF') {
        await ProfileRepository.instance.onLoginSuccess(user.phone);
      } else {
        // Reject non-customer/non-admin session (e.g. WORKER role) on customer web portal
        await AuthRepository.instance.logout();
      }
    }
  }

  FlutterError.onError = (details) {
    CrashReportingService.instance.recordError(
      details.exception,
      details.stack,
      reason: 'Flutter framework error (web)',
    );
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    CrashReportingService.instance.recordError(error, stack, reason: 'PlatformDispatcher unhandled error');
    return true;
  };

  SessionEnded.watch(FixKaroApp.navigatorKey);
  FriendlyErrorView.install();
  CustomerConnectivityService.instance.initialize();
  runApp(const FixKaroCustomerWebApp());
}

class FixKaroCustomerWebApp extends StatelessWidget {
  final String? initialPath;

  const FixKaroCustomerWebApp({
    super.key,
    this.initialPath,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, language, _) {
        return MaterialApp(
          key: ValueKey(language),
          navigatorKey: FixKaroApp.navigatorKey,
          debugShowCheckedModeBanner: false,
          title: FixKaroLocalization.tr('app_name'),
          theme: FixKaroTheme.lightTheme.copyWith(
            scaffoldBackgroundColor: FixKaroDesignSystem.ivoryMist,
            colorScheme: FixKaroTheme.lightTheme.colorScheme.copyWith(
              primary: FixKaroTheme.softFawn,
              surface: FixKaroDesignSystem.cardSurface,
              onSurface: FixKaroTheme.carbonBlack,
            ),
          ),
          builder: (context, child) {
            return ValueListenableBuilder<bool>(
              valueListenable: AppConfigService.instance.isMaintenanceActiveNotifier,
              builder: (context, isMaintenance, _) {
                if (isMaintenance) {
                  final msg = AppConfigService.instance.currentConfig?['maintenanceMessage']?.toString();
                  return Scaffold(
                    body: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.build_circle, size: 64, color: Colors.orange),
                            const SizedBox(height: 16),
                            Text(tr('web.main.under_scheduled_maintenance'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            Text(msg != null && msg.isNotEmpty ? msg : tr('web.main.fixkaro_is_currently_undergoing_scheduled'), textAlign: TextAlign.center),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return OfflineHost(
                  isOnline: CustomerConnectivityService.instance.isOnlineNotifier,
                  child: child ?? const SizedBox.shrink(),
                );
              },
            );
          },
          home: CustomerWebShell(initialPath: initialPath),
          onGenerateRoute: (settings) {
            return MaterialPageRoute(
              settings: settings,
              builder: (context) => CustomerWebShell(
                initialPath: settings.name ?? initialPath,
              ),
            );
          },
        );
      },
    );
  }
}

