import 'package:flutter/material.dart';

import 'core/services/localization_service.dart';
import 'core/theme/fixkaro_theme.dart';
import 'features/home/presentation/home_screen.dart';

class FixKaroApp extends StatelessWidget {
  const FixKaroApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, language, _) {
        return MaterialApp(
          key: ValueKey(language),
          debugShowCheckedModeBanner: false,
          title: FixKaroLocalization.tr('app_name'),
          theme: FixKaroTheme.lightTheme,
          home: const HomeScreen(),
        );
      },
    );
  }
}
