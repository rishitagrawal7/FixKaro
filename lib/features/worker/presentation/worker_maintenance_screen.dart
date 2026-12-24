import 'package:flutter/material.dart';
import '../../../core/services/app_config_service.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/services/store_launcher.dart';
import '../../../l10n/app_localizations.dart';

class WorkerMaintenanceScreen extends StatelessWidget {
  const WorkerMaintenanceScreen({
    super.key,
    this.isForceUpdate = false,
    this.maintenanceMessage,
    this.minVersion = '1.0.0',
    this.onRetry,
    this.updateUrl,
    this.openLink = openUpdateLink,
  });

  final bool isForceUpdate;
  final String? maintenanceMessage;
  final String minVersion;
  final VoidCallback? onRetry;
  /// Defaults to the link in remote config.
  final Uri? updateUrl;
  final Future<bool> Function(Uri url) openLink;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final url = updateUrl ?? AppConfigService.instance.updateUrl;
    final title = isForceUpdate
        ? (l10n?.updateRequiredTitle ?? 'Update Required')
        : (l10n?.maintenanceTitle ?? 'Under Maintenance');
    final defaultMsg = isForceUpdate
        ? '${l10n?.updateRequiredSubtitle ?? 'Please update the FixKaro Partner app to continue.'} (v$minVersion)'
        : (l10n?.maintenanceSubtitle ??
            'The FixKaro Partner portal is undergoing maintenance. Please try again shortly.');
    final body = (maintenanceMessage != null && maintenanceMessage!.trim().isNotEmpty)
        ? maintenanceMessage!
        : defaultMsg;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isForceUpdate ? Icons.system_update_alt_rounded : Icons.build_circle_rounded,
                  size: 72,
                  color: isForceUpdate ? Colors.blue : Colors.orange,
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: Colors.black54),
                ),
                const SizedBox(height: 24),
                if (isForceUpdate && url == null) ...[
                  Text(tr('app.update_no_link'), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                ],
                if (isForceUpdate && url != null) ...[
                  ElevatedButton.icon(
                    key: const Key('worker_update_now'),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final opened = await openLink(url);
                      if (!opened) {
                        messenger.showSnackBar(SnackBar(content: Text(tr('app.store_unavailable'))));
                      }
                    },
                    icon: const Icon(Icons.system_update_alt_rounded),
                    label: Text(tr('app.update_now')),
                  ),
                  const SizedBox(height: 8),
                ],
                ElevatedButton.icon(
                    key: const Key('worker_check_again'),
                    onPressed: onRetry ??
                        () {
                          AppConfigService.instance.initialize(
                            clientType: AppClientType.workerApp,
                          );
                        },
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(isForceUpdate ? tr('app.check_again') : (l10n?.retry ?? 'Retry')),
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
