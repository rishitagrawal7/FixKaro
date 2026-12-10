import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';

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

  String get _titleEn {
    switch (kind) {
      case WorkerPermissionKind.locationDenied:
      case WorkerPermissionKind.locationDeniedForever:
        return 'Location Permission Required';
      case WorkerPermissionKind.gpsDisabled:
        return 'GPS / Location is Off';
      case WorkerPermissionKind.cameraDenied:
        return 'Camera Permission Required';
      case WorkerPermissionKind.notificationDenied:
        return 'Notifications Disabled';
    }
  }

  String get _titleHi {
    switch (kind) {
      case WorkerPermissionKind.locationDenied:
      case WorkerPermissionKind.locationDeniedForever:
        return 'लोकेशन अनुमति ज़रूरी है';
      case WorkerPermissionKind.gpsDisabled:
        return 'GPS / लोकेशन बंद है';
      case WorkerPermissionKind.cameraDenied:
        return 'कैमरा अनुमति ज़रूरी है';
      case WorkerPermissionKind.notificationDenied:
        return 'नोटिफिकेशन बंद हैं';
    }
  }

  String get _bodyEn {
    switch (kind) {
      case WorkerPermissionKind.locationDenied:
      case WorkerPermissionKind.locationDeniedForever:
        return 'FixKaro needs location access to verify arrival at the customer address and assign nearby jobs.';
      case WorkerPermissionKind.gpsDisabled:
        return 'Please turn on device GPS so arrival check and navigation work accurately.';
      case WorkerPermissionKind.cameraDenied:
        return 'Camera access is needed to capture before/after job photos and KYC documents.';
      case WorkerPermissionKind.notificationDenied:
        return 'Enable notifications so you do not miss new job offers or cancellations.';
    }
  }

  String get _bodyHi {
    switch (kind) {
      case WorkerPermissionKind.locationDenied:
      case WorkerPermissionKind.locationDeniedForever:
        return 'ग्राहक के पते पर पहुँचने की पुष्टि और पास के काम पाने के लिए लोकेशन की अनुमति आवश्यक है।';
      case WorkerPermissionKind.gpsDisabled:
        return 'कृपया फ़ोन का GPS चालू करें ताकि लोकेशन और नेविगेशन सही काम करें।';
      case WorkerPermissionKind.cameraDenied:
        return 'काम से पहले/बाद की फोटो और KYC दस्तावेज़ अपलोड करने के लिए कैमरा अनुमति आवश्यक है।';
      case WorkerPermissionKind.notificationDenied:
        return 'नए काम के अलर्ट और रद्दीकरण की सूचना पाने के लिए नोटिफिकेशन चालू करें।';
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
              '$_titleEn\n$_titleHi',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_bodyEn, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          Text(
            _bodyHi,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close / बंद करें'),
        ),
        if (onRetry != null && kind == WorkerPermissionKind.locationDenied)
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              onRetry?.call();
            },
            child: const Text('Retry / पुनः प्रयास'),
          ),
        ElevatedButton.icon(
          icon: const Icon(Icons.settings_rounded, size: 18),
          label: const Text('Open Settings / सेटिंग्स'),
          onPressed: () async {
            await _openSettings();
            if (context.mounted) Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}
