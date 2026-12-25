/// FeatureFlagService — Remote Feature Flags / App Controls
///
/// Fetches all feature flags from the server at startup (GET /api/v1/config/flags).
/// Provides synchronous `isEnabled(key)` gating that returns the server value,
/// falling back to `defaultValue` if the flag is absent (safe-default pattern).
///
/// NEVER hardcodes flag values — the backend is always the source of truth.
/// Caches the last-known flags in memory; clients must call `refresh()` at startup.
library;

import 'dart:developer' as dev;
import 'package:flutter/foundation.dart';
import '../network/api_client.dart';
import '../network/api_config.dart';

class FeatureFlag {
  final String key;
  final bool enabled;
  final String category;
  final String label;
  final Map<String, dynamic>? metadata;

  const FeatureFlag({
    required this.key,
    required this.enabled,
    required this.category,
    required this.label,
    this.metadata,
  });

  factory FeatureFlag.fromJson(Map<String, dynamic> json) => FeatureFlag(
        key: json['key'] as String,
        enabled: json['enabled'] as bool? ?? true,
        category: json['category'] as String? ?? 'FEATURE',
        label: json['label'] as String? ?? json['key'] as String,
        metadata: json['metadata'] as Map<String, dynamic>?,
      );
}

class FeatureFlagService extends ChangeNotifier {
  FeatureFlagService._();
  static final FeatureFlagService instance = FeatureFlagService._();

  final Map<String, FeatureFlag> _flags = {};
  bool _initialized = false;
  bool _loading = false;

  bool get initialized => _initialized;
  bool get loading => _loading;

  /// Fetches flags from backend. Call at app startup (before runApp or in init).
  /// Safe to call multiple times — debounces concurrent calls.
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final response = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/config/flags');
      if (response is List) {
        _flags.clear();
        for (final raw in response) {
          final flag = FeatureFlag.fromJson(raw as Map<String, dynamic>);
          _flags[flag.key] = flag;
        }
        _initialized = true;
        notifyListeners();
        dev.log('[FeatureFlagService] Loaded ${_flags.length} flags from server.');
      }
    } catch (e) {
      // Non-fatal: app continues with defaults if server is unreachable
      dev.log('[FeatureFlagService] Failed to load flags: $e');
    } finally {
      _loading = false;
    }
  }

  /// Returns the server-authoritative value for [key].
  /// Falls back to [defaultValue] when the flag is not yet loaded or absent.
  /// This is intentionally synchronous — callers do not await it.
  bool isEnabled(String key, {bool defaultValue = true}) {
    if (!_initialized) return defaultValue;
    return _flags[key]?.enabled ?? defaultValue;
  }

  /// Returns the full flag object, or null if not present.
  FeatureFlag? getFlag(String key) => _flags[key];

  /// Tests set flags as the server would send them.
  @visibleForTesting
  void setForTesting(Map<String, bool> flags) {
    _initialized = flags.isNotEmpty;
    _flags
      ..clear()
      ..addAll({for (final e in flags.entries) e.key: FeatureFlag.fromJson({'key': e.key, 'enabled': e.value})});
  }

  /// Snapshot of all currently loaded flags (for Admin UI display).
  List<FeatureFlag> get allFlags => _flags.values.toList();

  /// Returns the maintenance message if maintenance_mode is enabled.
  String? get maintenanceMessage {
    final flag = _flags['maintenance_mode'];
    if (flag == null || !flag.enabled) return null;
    return flag.metadata?['maintenanceMessage'] as String? ??
        'FixKaro is under scheduled maintenance. We will be back soon!';
  }

  /// Returns the restoration message if set.
  String? get restorationMessage {
    final flag = _flags['maintenance_mode'];
    if (flag == null || !flag.enabled) return null;
    return flag.metadata?['restorationMessage'] as String?;
  }

  // ── Convenience getters for commonly gated features ──────────────────

  bool get newBookingsEnabled => isEnabled('new_bookings_enabled');
  bool get onlinePaymentsEnabled => isEnabled('online_payments_enabled');

  /// Whether the app may show an online payment choice: only when the server says it is on.
  /// Flags that have not loaded mean cash only.
  bool get offerOnlinePayment =>
      isEnabled('online_payments_enabled', defaultValue: false) && !emergencyPaymentsDisabled;
  bool get couponsEnabled => isEnabled('coupons_enabled');
  bool get reviewsEnabled => isEnabled('reviews_enabled');
  bool get chatEnabled => isEnabled('chat_enabled');
  bool get referralsEnabled => isEnabled('referrals_enabled');
  bool get reschedulingEnabled => isEnabled('rescheduling_enabled');
  bool get promotionalSectionsEnabled => isEnabled('promotional_sections_enabled');
  bool get newServiceCategoriesVisible => isEnabled('new_service_categories_visible');

  // ── Emergency kill-switch checks (always default=false for safety) ───
  bool get maintenanceModeActive => isEnabled('maintenance_mode', defaultValue: false);
  bool get emergencyBookingsDisabled => isEnabled('emergency_disable_bookings', defaultValue: false);
  bool get emergencyPaymentsDisabled => isEnabled('emergency_disable_payments', defaultValue: false);
  bool get emergencyCouponsDisabled => isEnabled('emergency_disable_coupons', defaultValue: false);
  bool get emergencyChatDisabled => isEnabled('emergency_disable_chat', defaultValue: false);
}
