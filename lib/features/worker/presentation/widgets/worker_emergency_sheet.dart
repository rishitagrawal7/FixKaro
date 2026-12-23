import 'package:flutter/material.dart';

import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/services/localization_service.dart';
import '../../../../core/widgets/emergency_actions.dart';
import '../../services/worker_connectivity_service.dart';

/// The worker's SOS: call 112, call FixKaro support, or share location with someone they trust.
/// It sends no alert and claims none: the server-side SOS reaches nobody yet (TEST_GAP_AUDIT D1).
Future<void> showWorkerEmergencySheet(BuildContext context, {String? bookingRef}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FixKaroDesignSystem.cardSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetCtx) => WorkerEmergencySheet(bookingRef: bookingRef),
    );

class WorkerEmergencySheet extends StatelessWidget {
  const WorkerEmergencySheet({super.key, this.bookingRef, this.launcher, this.locate, this.share, this.supportPhone});

  final String? bookingRef;
  final EmergencyLauncher? launcher;
  final Future<String?> Function()? locate;
  final Future<void> Function(String text)? share;
  final String? supportPhone;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.warning_amber_rounded, color: FixKaroDesignSystem.errorRose, size: 44),
              const SizedBox(height: 10),
              Text(
                tr('sos.title'),
                key: const Key('worker_sos_title'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<bool>(
                valueListenable: WorkerConnectivityService.instance.isOnlineNotifier,
                builder: (context, online, _) => EmergencyActions(
                  bookingRef: bookingRef,
                  launcher: launcher,
                  locate: locate,
                  share: share,
                  supportPhone: supportPhone,
                  isOffline: !online,
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('worker_sos_cancel')),
              ),
            ],
          ),
        ),
      );
}
