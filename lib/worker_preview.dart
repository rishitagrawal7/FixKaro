import 'package:flutter/material.dart';

import 'core/l10n/strings_worker.dart';
import 'core/services/localization_service.dart';
import 'core/theme/fixkaro_theme.dart';
import 'features/worker/presentation/worker_main_navigation.dart';

void main() {
  FixKaroLocalization.addStrings(workerStrings);
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WorkerPreviewApp());
}

class WorkerPreviewApp extends StatelessWidget {
  const WorkerPreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, language, _) {
        return MaterialApp(
          key: ValueKey(language),
          debugShowCheckedModeBanner: false,
          title: 'FixKaro Worker Preview',
          theme: FixKaroTheme.lightTheme,
          home: const WorkerMainNavigation(),
        );
      },
    );
  }
}
