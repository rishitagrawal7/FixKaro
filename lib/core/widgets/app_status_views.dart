import 'package:flutter/material.dart';

import '../design_system/fixkaro_design_system.dart';
import '../services/localization_service.dart';
import '../services/store_launcher.dart';

/// Full-screen "maintenance" notice with a way to try again, so nobody is stuck.
class AppMaintenanceView extends StatelessWidget {
  const AppMaintenanceView({super.key, required this.onCheckAgain, this.message});

  final VoidCallback onCheckAgain;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = (message != null && message!.trim().isNotEmpty) ? message! : tr('app.maintenance_body');
    return _StatusScaffold(
      icon: Icons.build_circle,
      iconColor: Colors.orange,
      title: tr('app.maintenance_title'),
      body: text,
      actions: [
        ElevatedButton.icon(
          key: const Key('app_status_check_again'),
          onPressed: onCheckAgain,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(tr('app.check_again')),
        ),
      ],
    );
  }
}

/// Full-screen "update required" notice. Update now opens the store; Check again
/// re-reads the app settings (for when the update was just installed or the rule was lifted).
class AppUpdateRequiredView extends StatefulWidget {
  const AppUpdateRequiredView({
    super.key,
    required this.storePackageId,
    required this.onCheckAgain,
    this.body,
    this.openStore = openStoreListing,
  });

  final String storePackageId;
  final VoidCallback onCheckAgain;
  final String? body;
  final Future<bool> Function(String packageId) openStore;

  @override
  State<AppUpdateRequiredView> createState() => _AppUpdateRequiredViewState();
}

class _AppUpdateRequiredViewState extends State<AppUpdateRequiredView> {
  bool _opening = false;

  Future<void> _update() async {
    if (_opening) return;
    setState(() => _opening = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    bool opened = false;
    try {
      opened = await widget.openStore(widget.storePackageId);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
    if (!opened) {
      messenger?.showSnackBar(SnackBar(content: Text(tr('app.store_unavailable'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _StatusScaffold(
      icon: Icons.system_update,
      iconColor: Colors.blue,
      title: tr('app.update_title'),
      body: widget.body ?? tr('app.update_body'),
      actions: [
        ElevatedButton.icon(
          key: const Key('app_status_update_now'),
          onPressed: _opening ? null : _update,
          icon: const Icon(Icons.system_update_alt_rounded),
          label: Text(tr('app.update_now')),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          key: const Key('app_status_check_again'),
          onPressed: widget.onCheckAgain,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(tr('app.check_again')),
        ),
      ],
    );
  }
}

/// Thin red strip shown while the phone is offline.
class AppOfflineBanner extends StatelessWidget {
  const AppOfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FixKaroDesignSystem.errorRose,
      child: SafeArea(
        bottom: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 16),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  tr('app.offline_banner'),
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusScaffold extends StatelessWidget {
  const _StatusScaffold({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.body,
    required this.actions,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 64, color: iconColor),
                const SizedBox(height: 16),
                Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(body, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
