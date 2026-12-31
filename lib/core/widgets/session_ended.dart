import 'package:flutter/material.dart';

import '../network/api_client.dart';
import '../services/localization_service.dart';

/// The one way out of an ended session (expired, signed out elsewhere, blocked or deleted), for all
/// three apps: every screen above the first is closed, so nothing of that account stays on show,
/// the sign-in page opens when [signInRoute] is given, and one message says why.
class SessionEnded {
  SessionEnded._();

  static bool _showing = false;
  static VoidCallback? _listener;

  /// Call once at app start: both API clients report an ended session through [ApiClient.sessionExpired].
  static void watch(GlobalKey<NavigatorState> navigator, {String? signInRoute}) {
    if (_listener != null) ApiClient.sessionExpired.removeListener(_listener!);
    _listener = () => show(navigator.currentState, code: ApiClient.sessionEndCode, signInRoute: signInRoute);
    ApiClient.sessionExpired.addListener(_listener!);
  }

  static Future<void> show(NavigatorState? navigator, {String? code, String? signInRoute}) async {
    if (navigator == null || !navigator.mounted || _showing) return;
    _showing = true;
    try {
      navigator.popUntil((route) => route.isFirst);
      if (signInRoute != null) navigator.pushNamed(signInRoute);
      await navigator.push(DialogRoute<void>(
        context: navigator.context,
        builder: (context) => AlertDialog(
          key: const Key('session_ended_dialog'),
          content: Text(tr(code == 'ACCOUNT_DISABLED' ? 'err_account_blocked' : 'err_signed_out')),
          actions: [
            TextButton(
              key: const Key('session_ended_ok'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(tr('session.ok')),
            ),
          ],
        ),
      ));
    } finally {
      _showing = false;
    }
  }
}
