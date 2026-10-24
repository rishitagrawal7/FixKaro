/// Feature flag for postponed/advanced admin modules.
/// Toggled at compile time via `--dart-define=ADVANCED_MODULES=true`.
/// Defaults to false for lean launch-ready console.
const bool kAdvancedModules = bool.fromEnvironment(
  'ADVANCED_MODULES',
  defaultValue: false,
);
