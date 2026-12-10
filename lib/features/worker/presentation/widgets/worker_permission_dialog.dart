import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/services/localization_service.dart';

enum WorkerPermissionKind {
  locationDenied,
  locationDeniedForever,
  gpsDisabled,
  cameraDenied,
  notificationDenied,
}

class WorkerPermissionDialog extends StatelessWidget {
  const WorkerPermissionDialog({
    super.key,
    required this.kind,
    this.onRetry,
  });

  final WorkerPermissionKind kind;
  final VoidCallback? onRetry;

  String get _title {
    switch (kind) {
      case WorkerPermissionKind.locationDenied:
      case WorkerPermissionKind.locationDeniedForever:
        return tr('worker.permission_dialog.location_title');
      case WorkerPermissionKind.gpsDisabled:
        return tr('worker.permission_dialog.gps_title');
      case WorkerPermissionKind.cameraDenied:
        return tr('worker.permission_dialog.camera_title');
      case WorkerPermissionKind.notificationDenied:
        return tr('worker.permission_dialog.notification_title');
    }
  }

  String get _body {
    switch (kind) {
      case WorkerPermissionKind.locationDenied:
      case WorkerPermissionKind.locationDeniedForever:
        return tr('worker.permission_dialog.location_body');
      case WorkerPermissionKind.gpsDisabled:
        return tr('worker.permission_dialog.gps_body');
      case WorkerPermissionKind.cameraDenied:
        return tr('worker.permission_dialog.camera_body');
      case WorkerPermissionKind.notificationDenied:
        return tr('worker.permission_dialog.notification_body');
    }
  }

  Future<void> _openSettings() async {
    if (kind == WorkerPermissionKind.gpsDisabled) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.security_rounded, color: FixKaroDesignSystem.warningAmber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_body, style: const TextStyle(fontSize: 13)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('worker.permission_dialog.close')),
        ),
        if (onRetry != null && kind == WorkerPermissionKind.locationDenied)
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              onRetry?.call();
            },
            child: Text(tr('worker.permission_dialog.retry')),
          ),
        ElevatedButton.icon(
          icon: const Icon(Icons.settings_rounded, size: 18),
          label: Text(tr('worker.permission_dialog.open_settings')),
          onPressed: () async {
            await _openSettings();
            if (context.mounted) Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}
