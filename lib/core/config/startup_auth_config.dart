import 'package:flutter/foundation.dart' show kReleaseMode;

// Local development bypass flag (only effective in debug/profile builds)
// ignore: constant_identifier_names
const bool _DEV_STARTUP_AUTH_PROMPT = false;

// Production builds ALWAYS require startup authentication prompt.
// Debug builds preserve the local development workflow when _DEV_STARTUP_AUTH_PROMPT is false.
// ignore: non_constant_identifier_names
bool get ENABLE_STARTUP_AUTH_PROMPT => kReleaseMode || _DEV_STARTUP_AUTH_PROMPT;

