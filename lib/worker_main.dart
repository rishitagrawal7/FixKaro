import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'features/worker/presentation/worker_main_navigation.dart';
import 'core/theme/fixkaro_theme.dart';

import 'core/services/storage_service.dart';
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
      home: const WorkerMainNavigation(),
    );
  }
}
