/// Compile-time fallback override for postponed/advanced admin modules.
/// Toggled at compile time via `--dart-define=ADVANCED_MODULES=true`.
/// The worker tax document screen shows figures that are not real tax records (no TDS is actually
/// deducted), so it is not offered until a CA has agreed what it should say.
const bool kWorkerTaxDocuments = bool.fromEnvironment('WORKER_TAX_DOCUMENTS');

const bool kAdvancedModules = bool.fromEnvironment(
  'ADVANCED_MODULES',
  defaultValue: false,
);

/// Runtime feature-flag controller for non-critical admin modules (Steps 42-87 & B14-B17).
/// Every non-critical module defaults to `false` (OFF) until explicitly enabled
/// via runtime flags (e.g., `/api/v1/config/flags` or `configure(...)`).
class AdminFeatureFlags {
  AdminFeatureFlags._internal();

  static final AdminFeatureFlags instance = AdminFeatureFlags._internal();

  /// Non-critical module flag keys — all default OFF (`false`).
  static const Map<String, bool> defaultNonCriticalFlags = {
    'admin_module_unsaved_tools': false,
    'admin_module_loyalty': false,
    'admin_module_referrals_growth': false,
    'admin_module_inventory': false,
    'admin_module_warranty': false,
    'admin_module_ai_copilot': false,
    'admin_module_enterprise_b2b': false,
    'admin_module_subscriptions': false,
    'admin_module_bi_forecasting': false,
    'admin_module_data_pipeline': false,
    'admin_module_developer_portal': false,
    'admin_module_infra_ops': false,
    'admin_module_golive_runbooks': false,
    'admin_module_growth_automation': false,
    'admin_module_b16_advanced': false,
    'admin_module_b17_extended': false,
    'admin_module_ops_advanced': false,
  };

  final Map<String, bool> _runtimeFlags = Map<String, bool>.from(defaultNonCriticalFlags);

  void setRuntimeFlags(Map<String, bool> flags) {
    _runtimeFlags
      ..clear()
      ..addAll(defaultNonCriticalFlags)
      ..addAll(flags);
  }

  void setFlag(String key, bool enabled) {
    _runtimeFlags[key] = enabled;
  }

  void resetToDefaults() {
    _runtimeFlags
      ..clear()
      ..addAll(defaultNonCriticalFlags);
  }

  bool isModuleEnabled(String flagKey) {
    if (kAdvancedModules) return true;
    return _runtimeFlags[flagKey] ?? false;
  }

  Map<String, bool> get snapshot => Map<String, bool>.unmodifiable(_runtimeFlags);
}
