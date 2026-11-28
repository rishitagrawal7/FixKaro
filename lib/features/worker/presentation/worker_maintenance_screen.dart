import 'package:flutter/material.dart';
import '../../../core/services/app_config_service.dart';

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
    final title = isForceUpdate
        ? 'अपडेट आवश्यक है / Update Required'
        : 'रखरखाव जारी है / Under Maintenance';
    final defaultMsg = isForceUpdate
        ? 'जारी रखने के लिए कृपया FixKaro Partner ऐप को संस्करण $minVersion पर अपडेट करें।\nPlease update the FixKaro Partner app to version $minVersion to continue.'
        : 'FixKaro Partner पोर्टल अभी रखरखाव के अधीन है। कृपया कुछ देर बाद पुनः प्रयास करें।\nThe FixKaro Partner portal is undergoing maintenance. Please try again shortly.';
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
                    label: const Text('पुनः प्रयास करें / Retry'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
