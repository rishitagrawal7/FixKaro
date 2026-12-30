import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_status_views.dart';

/// The one offline rule for all three apps: the same banner above every screen. Actions that need
/// the server are not switched off one by one: the API clients fail them with an error, so none can
/// look as if it succeeded.
class OfflineHost extends StatelessWidget {
  const OfflineHost({super.key, required this.isOnline, required this.child});

  final ValueListenable<bool> isOnline;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: isOnline,
      builder: (context, online, _) => Column(
        children: [
          if (!online) const AppOfflineBanner() else const SizedBox.shrink(),
          Expanded(child: MediaQuery.removePadding(context: context, removeTop: !online, child: child)),
        ],
      ),
    );
  }
}

/// The phone's own connection, for an app with nothing to sync when it comes back (admin).
ValueListenable<bool> deviceOnline() {
  final online = ValueNotifier<bool>(true);
  void update(List<ConnectivityResult> results) => online.value = results.any((r) => r != ConnectivityResult.none);
  try {
    Connectivity().checkConnectivity().then(update, onError: (_) {});
    Connectivity().onConnectivityChanged.listen(update, onError: (_) {});
  } catch (_) {
    // No plugin (tests): treated as online
  }
  return online;
}
