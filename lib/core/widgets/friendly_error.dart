import 'package:flutter/material.dart';

import '../services/localization_service.dart';

/// What a screen that failed to build shows in all three apps, instead of the red (or, in release,
/// blank) box. Never shows the error itself: it can carry personal data.
class FriendlyErrorView extends StatelessWidget {
  const FriendlyErrorView({super.key});

  /// Call once at app start.
  static void install() => ErrorWidget.builder = (_) => const FriendlyErrorView();

  @override
  Widget build(BuildContext context) {
    final navigator = context.findAncestorStateOfType<NavigatorState>();
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 40, color: Color(0xFFE11D48)),
                const SizedBox(height: 8),
                Text(
                  tr('error.screen_title'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('error.screen_body'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF475569), fontSize: 13),
                ),
                if (navigator != null && navigator.canPop())
                  TextButton(
                    key: const Key('friendly_error_back'),
                    onPressed: navigator.maybePop,
                    child: Text(tr('error.screen_back')),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
