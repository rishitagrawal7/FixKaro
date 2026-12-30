import '../utils/redact_pii.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'localization_service.dart';

/// Release builds write nothing through debugPrint: it goes to the phone's system log, which other
/// apps with log access and anyone with a USB cable can read (tokens, phone numbers, server errors).
void configureReleaseLogging({bool isRelease = kReleaseMode}) {
  if (isRelease) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }
}

/// Runs the app's start-up. If it throws, or has not reached its first frame within [timeout]
/// (a stuck plugin or a very slow phone), the user sees a clear screen with Retry instead of a blank
/// one. [start] calls runApp itself; when a slow start finishes later, its app replaces this screen.
Future<void> runGuardedStartup(
  Future<void> Function() start, {
  Duration timeout = const Duration(seconds: 20),
  String appName = 'FixKaro',
}) async {
  // Retry while a slow first start is still running waits for it: never two starts (two FCM set-ups)
  final running = _running;
  if (running != null) return running;
  final run = _runOnce(start, timeout: timeout, appName: appName);
  _running = run;
  try {
    await run;
  } finally {
    _running = null;
  }
}

Future<void>? _running;

Future<void> _runOnce(
  Future<void> Function() start, {
  required Duration timeout,
  required String appName,
}) async {
  var finished = false;
  void showProblem(Object error) {
    runApp(StartupErrorApp(
      appName: appName,
      error: error,
      onRetry: () => runGuardedStartup(start, timeout: timeout, appName: appName),
    ));
  }

  final watchdog = Timer(timeout, () {
    if (!finished) showProblem(TimeoutException('Start-up took longer than ${timeout.inSeconds} s'));
  });
  try {
    await start();
  } catch (e) {
    showProblem(e);
  } finally {
    finished = true;
    watchdog.cancel();
  }
}

/// What went wrong at start-up, in words a founder can act on. Never includes keys or tokens:
/// only the error type and the first line of its message.
String describeStartupError(Object error) {
  final text = redactPii(error.toString().split('\n').first);
  final short = text.length > 160 ? '${text.substring(0, 160)}…' : text;
  if (text.contains('FirebaseException') || text.contains('[core/') || text.contains('google-services')) {
    return 'Firebase is not set up for this build (check google-services.json and firebase_options.dart). $short';
  }
  return short;
}

class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key, required this.appName, required this.error, required this.onRetry});

  final String appName;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: appName,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded, size: 56, color: Color(0xFFE11D48)),
                  const SizedBox(height: 16),
                  Text(
                    tr('startup.failed_title', {'app': appName}),
                    key: const Key('startup_error_title'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(tr('startup.failed_body'), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  // For the FixKaro team: what to fix in the build
                  SelectableText(
                    describeStartupError(error),
                    key: const Key('startup_error_detail'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    key: const Key('startup_retry'),
                    onPressed: onRetry,
                    child: Text(tr('retry')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
