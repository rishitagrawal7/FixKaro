import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/services/storage_service.dart';

/// Phone makers that stop background apps in their own way.
enum WorkerPhoneFamily { xiaomi, oppo, vivo, realme, samsung, other }

WorkerPhoneFamily workerPhoneFamily(String manufacturer, [String brand = '']) {
  final name = '$manufacturer $brand'.toLowerCase();
  bool has(List<String> words) => words.any(name.contains);
  // Realme phones can report Oppo as the manufacturer, so it is checked first
  if (has(['realme'])) return WorkerPhoneFamily.realme;
  if (has(['xiaomi', 'redmi', 'poco'])) return WorkerPhoneFamily.xiaomi;
  if (has(['oppo'])) return WorkerPhoneFamily.oppo;
  if (has(['vivo', 'iqoo'])) return WorkerPhoneFamily.vivo;
  if (has(['samsung'])) return WorkerPhoneFamily.samsung;
  return WorkerPhoneFamily.other;
}

/// What Android reports about limits that can delay job alerts. Autostart cannot be read.
class WorkerReliabilityStatus {
  const WorkerReliabilityStatus({
    required this.family,
    required this.batteryOptimised,
    required this.notificationsOff,
    required this.backgroundRestricted,
  });

  final WorkerPhoneFamily family;
  final bool batteryOptimised;
  final bool notificationsOff;
  final bool backgroundRestricted;

  bool get isRestricted => batteryOptimised || notificationsOff || backgroundRestricted;
}

enum WorkerSettingsPage { battery, autostart, notifications, app }

/// [page]: the asked page opened. [appSettings]: only the app's own settings page did.
enum WorkerSettingsResult { page, appSettings, failed }

/// Talks to the worker app's MainActivity (android/app/src/worker/kotlin). Anywhere without that
/// channel (web, iOS, desktop, tests) there is no status, so nothing is shown.
class WorkerReliabilityService {
  WorkerReliabilityService._();
  static final WorkerReliabilityService instance = WorkerReliabilityService._();

  static const channel = MethodChannel('in.fixkaro.worker/reliability');
  static const guideSeenKey = 'worker_reliability_guide_seen';

  final ValueNotifier<WorkerReliabilityStatus?> statusNotifier = ValueNotifier(null);

  /// The banner was closed; it comes back the next time the app starts.
  final ValueNotifier<bool> bannerDismissedNotifier = ValueNotifier(false);

  /// Only the Android app has these settings; elsewhere there is nothing to set up.
  bool get isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get guideSeen => FixKaroStorageService.instance.getString(guideSeenKey) != null;

  Future<void> markGuideSeen() => FixKaroStorageService.instance.setString(guideSeenKey, '1');

  Future<WorkerReliabilityStatus?> refresh() async {
    if (!isSupported) return null;
    try {
      final map = await channel.invokeMapMethod<String, Object?>('getStatus');
      if (map == null) return null;
      return statusNotifier.value = WorkerReliabilityStatus(
        family: workerPhoneFamily('${map['manufacturer'] ?? ''}', '${map['brand'] ?? ''}'),
        batteryOptimised: map['ignoringBatteryOptimizations'] == false,
        notificationsOff: map['notificationsEnabled'] == false,
        backgroundRestricted: map['backgroundRestricted'] == true,
      );
    } catch (e) {
      debugPrint('[Reliability] status not available: $e');
      return null;
    }
  }

  Future<WorkerSettingsResult> open(WorkerSettingsPage page) async {
    try {
      return switch (await channel.invokeMethod<String>('openSettings', {'page': page.name})) {
        'page' => WorkerSettingsResult.page,
        'app' => WorkerSettingsResult.appSettings,
        _ => WorkerSettingsResult.failed,
      };
    } catch (e) {
      debugPrint('[Reliability] could not open settings: $e');
      return WorkerSettingsResult.failed;
    }
  }

  @visibleForTesting
  void reset() {
    statusNotifier.value = null;
    bannerDismissedNotifier.value = false;
  }
}
