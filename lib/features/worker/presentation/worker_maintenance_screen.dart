import 'package:flutter/material.dart';
import '../../../core/services/app_config_service.dart';
import '../../../l10n/app_localizations.dart';

class WorkerMaintenanceScreen extends StatelessWidget {
  const WorkerMaintenanceScreen({
    super.key,
    this.isForceUpdate = false,
    this.maintenanceMessage,
    this.minVersion = '1.0.0',
    this.onRetry,
  });

  final bool isForceUpdate;
  final String? maintenanceMessage;
  final String minVersion;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
                if (!isForceUpdate)
                  ElevatedButton.icon(
                    onPressed: onRetry ??
                        () {
                          AppConfigService.instance.initialize(
                            clientType: AppClientType.workerApp,
                          );
                        },
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(l10n?.retry ?? 'Retry'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
