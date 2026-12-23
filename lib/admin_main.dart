import 'package:flutter/material.dart';
import 'core/design_system/admin_editorial_theme.dart';
import 'core/services/startup_guard.dart';
import 'core/services/storage_service.dart';
import 'features/admin/data/admin_repository.dart';
import 'features/admin/presentation/admin_shell.dart';

Future<void> main() async {
  configureReleaseLogging();
  WidgetsFlutterBinding.ensureInitialized();

  // Global Flutter error handler — never show blank page
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  await _bootAndRun();
}

Future<void> _bootAndRun() async {
  try {
    await FixKaroStorageService.instance.init();
    await AdminRepository.instance.restoreSession();
    runApp(const AdminRootApp());
  } catch (e, st) {
    debugPrint('admin_main: startup error: $e\n$st');
    runApp(_AdminErrorApp(error: e.toString(), retry: _bootAndRun));
  }
}

class AdminRootApp extends StatelessWidget {
  const AdminRootApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FixKaro Operations Console',
      theme: AdminEditorialTheme.darkTheme,
      home: const AdminShell(),
    );
  }
}

class _AdminErrorApp extends StatelessWidget {
  const _AdminErrorApp({required this.error, required this.retry});
  final String error;
  final Future<void> Function() retry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FixKaro Operations Console',
      theme: AdminEditorialTheme.darkTheme,
      home: Scaffold(
        backgroundColor: const Color(0xFF08080A),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, color: Colors.redAccent, size: 48),
                const SizedBox(height: 16),
                const Text(
                  'Failed to start admin console',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  error,
                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () => retry(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
