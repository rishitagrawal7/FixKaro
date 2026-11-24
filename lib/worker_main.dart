import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'features/worker/presentation/worker_main_navigation.dart';
import 'core/theme/fixkaro_theme.dart';

import 'core/services/storage_service.dart';
import 'dart:ui' show PlatformDispatcher;
import 'core/services/app_config_service.dart';
import 'core/services/crash_reporting_service.dart';
import 'features/worker/services/worker_connectivity_service.dart';
import 'features/worker/services/worker_fcm_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FixKaroStorageService.instance.init();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    await WorkerFcmService.instance.initialize();
  } catch (e) {
    debugPrint('Firebase init error: $e');
  }
  await WorkerConnectivityService.instance.initialize();
  AppConfigService.instance.initialize(clientType: AppClientType.workerApp);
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

  runApp(const WorkerApp());
}

class WorkerApp extends StatelessWidget {
  const WorkerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FixKaro Worker',
      theme: FixKaroTheme.lightTheme,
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
                        const Text('Partner App Under Maintenance', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text(msg != null && msg.isNotEmpty ? msg : 'The FixKaro Partner Portal is undergoing maintenance. Please retry shortly.', textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ),
              );
            }
            return ValueListenableBuilder<bool>(
              valueListenable: AppConfigService.instance.isForceUpdateRequiredNotifier,
              builder: (context, forceUpdate, _) {
                if (forceUpdate) {
                  return const Scaffold(
                    body: Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.system_update, size: 64, color: Colors.blue),
                            SizedBox(height: 16),
                            Text('Update Required', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                            SizedBox(height: 8),
                            Text('A critical update is required to continue using the FixKaro Partner app.', textAlign: TextAlign.center),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return child ?? const SizedBox.shrink();
              },
            );
          },
        );
      },
      home: const WorkerMainNavigation(),
    );
  }
}

