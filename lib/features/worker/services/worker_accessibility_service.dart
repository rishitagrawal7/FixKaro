import 'package:flutter/foundation.dart';
import '../../../core/services/storage_service.dart';

class WorkerAccessibilityService {
  WorkerAccessibilityService._internal() {
    _loadSettings();
  }

  static final WorkerAccessibilityService instance =
      WorkerAccessibilityService._internal();

  static const String _keyHighReadability = 'worker_pref_high_readability';
  static const String _keyLargeTouchTargets = 'worker_pref_large_touch_targets';
  static const String _keyHapticFeedback = 'worker_pref_haptic_feedback';
  static const String _keySimplifiedLayout = 'worker_pref_simplified_layout';

  final FixKaroStorageService _storage = FixKaroStorageService.instance;

  final ValueNotifier<bool> highReadabilityNotifier =
      ValueNotifier<bool>(false);

  final ValueNotifier<bool> largeTouchTargetsNotifier =
      ValueNotifier<bool>(false);

  final ValueNotifier<bool> hapticFeedbackNotifier =
      ValueNotifier<bool>(true);

  final ValueNotifier<bool> simplifiedLayoutNotifier =
      ValueNotifier<bool>(false);

  void _loadSettings() {
    highReadabilityNotifier.value =
        _storage.getString(_keyHighReadability) == 'true';
    largeTouchTargetsNotifier.value =
        _storage.getString(_keyLargeTouchTargets) == 'true';
    hapticFeedbackNotifier.value =
        _storage.getString(_keyHapticFeedback) != 'false';
    simplifiedLayoutNotifier.value =
        _storage.getString(_keySimplifiedLayout) == 'true';
  }

  Future<void> setHighReadability(bool enabled) async {
    highReadabilityNotifier.value = enabled;
    await _storage.setString(_keyHighReadability, enabled ? 'true' : 'false');
  }

  Future<void> setLargeTouchTargets(bool enabled) async {
    largeTouchTargetsNotifier.value = enabled;
    await _storage.setString(_keyLargeTouchTargets, enabled ? 'true' : 'false');
  }

  Future<void> setHapticFeedback(bool enabled) async {
    hapticFeedbackNotifier.value = enabled;
    await _storage.setString(_keyHapticFeedback, enabled ? 'true' : 'false');
  }

  Future<void> setSimplifiedLayout(bool enabled) async {
    simplifiedLayoutNotifier.value = enabled;
    await _storage.setString(_keySimplifiedLayout, enabled ? 'true' : 'false');
  }

  // Visual helper getters
  double get minTouchHeight => largeTouchTargetsNotifier.value ? 56.0 : 44.0;
  double get buttonPaddingVertical => largeTouchTargetsNotifier.value ? 16.0 : 12.0;
  double get bodyTextScale => highReadabilityNotifier.value ? 1.15 : 1.0;
  double get titleTextScale => highReadabilityNotifier.value ? 1.2 : 1.0;
  bool get hasHighContrast => highReadabilityNotifier.value;
}
