import 'core/widgets/friendly_error.dart';
import 'core/widgets/offline_host.dart';
import 'core/widgets/session_ended.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'core/network/step_up_coordinator.dart';
import 'features/auth/step_up/step_up_dialog.dart';
import 'core/l10n/strings_worker.dart';
import 'package:flutter/material.dart';

import 'app.dart' show FixKaroApp;
import 'firebase_options.dart';
import 'l10n/app_localizations.dart';
import 'features/worker/presentation/worker_main_navigation.dart';
import 'features/worker/presentation/worker_login_screen.dart';
import 'features/worker/data/worker_repository.dart';
import 'features/worker/presentation/worker_maintenance_screen.dart';
import 'core/theme/fixkaro_theme.dart';
import 'core/widgets/app_status_views.dart';

import 'core/services/localization_service.dart';
import 'core/services/storage_service.dart';
import 'dart:ui' show PlatformDispatcher;
import 'core/services/app_config_service.dart';
import 'core/services/crash_reporting_service.dart';
import 'core/services/startup_guard.dart';
import 'core/services/firebase_crash_reporting.dart';
import 'features/worker/services/worker_connectivity_service.dart';
import 'features/worker/services/worker_fcm_service.dart';
import 'features/worker/services/worker_startup.dart';
import 'features/worker/services/worker_language_voice_service.dart';

Future<void> main() async {
  configureReleaseLogging();
  FixKaroLocalization.addStrings(workerStrings);
  WidgetsFlutterBinding.ensureInitialized();
  await runGuardedStartup(_startWorkerApp, appName: 'FixKaro Worker');
}

Future<void> _startWorkerApp() async {
  await FixKaroStorageService.instance.init();
  // Loads the saved language so the first frame already shows it
  WorkerLanguageVoiceService.instance;
  AppConfigService.instance.initialize(clientType: AppClientType.workerApp);
  WorkerStartup.loadRemoteFlags();
  FlutterError.onError = (details) {
    CrashReportingService.instance.recordError(
      details.exception,
      details.stack,
      reason: 'Flutter framework error (worker)',
    );
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    CrashReportingService.instance.recordError(error, stack, reason: 'PlatformDispatcher unhandled error');
    return true;
  };

  StepUpCoordinator.prompt = promptStepUp;
  SessionEnded.watch(FixKaroApp.navigatorKey);
  FriendlyErrorView.install();
  runApp(const WorkerApp());
  // After the first frame: nothing below may keep a worker on a blank screen (slow network, a permission
  // dialog, Firebase). Each step has its own time limit.
  unawaited(WorkerStartup.startBackgroundServices(
    initFirebase: () => Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
    onFirebaseReady: FirebaseCrashReporting.enable,
    initNotifications: WorkerFcmService.instance.initialize,
    initConnectivity: WorkerConnectivityService.instance.initialize,
  ));
}

class WorkerApp extends StatelessWidget {
  const WorkerApp({super.key});

  @override
  Widget build(BuildContext context) {
    // One language setting for the whole app, like the customer app.
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, language, _) {
        final locale = Locale(FixKaroLocalization.instance.languageCode);
        return MaterialApp(
          key: ValueKey(language),
          // Lets a tapped notification open the job
          navigatorKey: FixKaroApp.navigatorKey,
          debugShowCheckedModeBanner: false,
          title: 'FixKaro Worker',
          theme: FixKaroTheme.lightTheme,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) {
        return ValueListenableBuilder<bool>(
          valueListenable: AppConfigService.instance.isMaintenanceActiveNotifier,
          builder: (context, isMaintenance, _) {
            if (isMaintenance) {
              final msg = AppConfigService.instance.currentConfig?['maintenanceMessage']?.toString();
              return WorkerMaintenanceScreen(maintenanceMessage: msg);
            }
            return ValueListenableBuilder<bool>(
              valueListenable: AppConfigService.instance.isForceUpdateRequiredNotifier,
              builder: (context, forceUpdate, _) {
                if (forceUpdate) {
                  final minVer = AppConfigService.instance.currentConfig?['minAppVersion']?.toString() ?? '1.0.0';
                  return WorkerMaintenanceScreen(
                    isForceUpdate: true,
                    minVersion: minVer,
                  );
                }
                return OfflineHost(
                  isOnline: WorkerConnectivityService.instance.isOnlineNotifier,
                  child: UpdateAvailableHost(child: child ?? const SizedBox.shrink()),
                );
              },
            );
          },
        );
      },
      // Workers must sign in: the app does nothing useful without their account
      home: WorkerRepository.instance.isLoggedInNotifier.value
          ? const WorkerMainNavigation()
          : const WorkerLoginScreen(),
    );
      },
    );
  }
}

