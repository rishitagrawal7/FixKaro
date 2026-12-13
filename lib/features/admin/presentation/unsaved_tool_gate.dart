import 'package:flutter/material.dart';

import '../../../core/config/admin_feature_flags.dart';

/// Whether the admin tools that keep their data only in the server's memory are switched on.
bool unsavedToolsEnabled() => AdminFeatureFlags.instance.isModuleEnabled('admin_module_unsaved_tools');

/// Shows [child] only when those tools are on; otherwise says why the tool is not there.
class UnsavedToolGate extends StatelessWidget {
  const UnsavedToolGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (unsavedToolsEnabled()) return child;
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Switched off: this tool does not save its data yet.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
