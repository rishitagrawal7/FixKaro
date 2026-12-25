import 'package:flutter/material.dart';

import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/services/localization_service.dart';
import '../../services/worker_reliability_service.dart';
import '../worker_reliability_screen.dart';

/// Shown while Android reports a limit that can delay job alerts.
class WorkerReliabilityBanner extends StatelessWidget {
  const WorkerReliabilityBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final service = WorkerReliabilityService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([service.statusNotifier, service.bannerDismissedNotifier]),
      builder: (context, _) {
        final status = service.statusNotifier.value;
        if (status == null || !status.isRestricted || service.bannerDismissedNotifier.value) {
          return const SizedBox.shrink();
        }
        return Container(
          key: const Key('worker_reliability_banner'),
          width: double.infinity,
          padding: const EdgeInsets.only(left: 12),
          color: FixKaroDesignSystem.warningAmber,
          child: Row(
            children: [
              const Icon(Icons.notifications_paused_rounded, color: Colors.black87, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    tr(status.notificationsOff
                        ? 'worker.reliability.banner_notifications_off'
                        : 'worker.reliability.banner_restricted'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87),
                  ),
                ),
              ),
              TextButton(
                key: const Key('worker_reliability_banner_fix'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WorkerReliabilityScreen()),
                ),
                child: Text(tr('worker.main_navigation.fix')),
              ),
              IconButton(
                key: const Key('worker_reliability_banner_close'),
                tooltip: tr('worker.permission_dialog.close'),
                icon: const Icon(Icons.close_rounded, color: Colors.black87, size: 18),
                onPressed: () => service.bannerDismissedNotifier.value = true,
              ),
            ],
          ),
        );
      },
    );
  }
}
