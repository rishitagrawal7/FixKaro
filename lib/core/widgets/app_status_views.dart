import 'package:flutter/material.dart';

import '../design_system/fixkaro_design_system.dart';
import '../services/app_config_service.dart';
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
    required this.onCheckAgain,
    this.body,
    this.updateUrl,
    this.openLink = openUpdateLink,
  });

  /// Defaults to the link in remote config.
  final Uri? updateUrl;
  final VoidCallback onCheckAgain;
  final String? body;
  final Future<bool> Function(Uri url) openLink;

  @override
  State<AppUpdateRequiredView> createState() => _AppUpdateRequiredViewState();
}

class _AppUpdateRequiredViewState extends State<AppUpdateRequiredView> {
  bool _opening = false;

  Future<void> _update(Uri url) async {
    if (_opening) return;
    setState(() => _opening = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    bool opened = false;
    try {
      opened = await widget.openLink(url);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
    if (!opened) {
      messenger?.showSnackBar(SnackBar(content: Text(tr('app.store_unavailable'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.updateUrl ?? AppConfigService.instance.updateUrl;
    return _StatusScaffold(
      icon: Icons.system_update,
      iconColor: Colors.blue,
      title: tr('app.update_title'),
      body: widget.body ?? tr('app.update_body'),
      actions: [
        if (url != null)
          ElevatedButton.icon(
            key: const Key('app_status_update_now'),
            onPressed: _opening ? null : () => _update(url),
            icon: const Icon(Icons.system_update_alt_rounded),
            label: Text(tr('app.update_now')),
          )
        else
          Text(tr('app.update_no_link'), textAlign: TextAlign.center),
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

/// Puts a dismissible "new version" strip above [child] while an optional update exists.
class UpdateAvailableHost extends StatelessWidget {
  const UpdateAvailableHost({super.key, required this.child, this.openLink = openUpdateLink});

  final Widget child;
  final Future<bool> Function(Uri url) openLink;

  @override
  Widget build(BuildContext context) {
    final config = AppConfigService.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: config.isUpdateAvailableNotifier,
      builder: (context, available, _) {
        final url = config.updateUrl;
        return Column(
          children: [
            if (available)
              Material(
                key: const Key('update_banner'),
                color: Colors.blue.shade50,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            url != null ? tr('app.update_available') : tr('app.update_no_link'),
                            style: const TextStyle(fontSize: 12, color: Colors.black87),
                          ),
                        ),
                        if (url != null)
                          TextButton(
                            key: const Key('update_banner_update'),
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.maybeOf(context);
                              if (!await openLink(url)) {
                                messenger?.showSnackBar(SnackBar(content: Text(tr('app.store_unavailable'))));
                              }
                            },
                            child: Text(tr('app.update_now')),
                          ),
                        TextButton(
                          key: const Key('update_banner_later'),
                          onPressed: config.dismissUpdateBanner,
                          child: Text(tr('app.update_later')),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              const SizedBox.shrink(),
            Expanded(child: MediaQuery.removePadding(context: context, removeTop: available, child: child)),
          ],
        );
      },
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
