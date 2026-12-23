import 'package:flutter/material.dart';

import '../services/localization_service.dart';

/// "Could not load" with Retry, for a screen whose data did not arrive (offline or server error).
/// Shown instead of an empty list or made-up figures. Pull to refresh works too.
class LoadFailedView extends StatelessWidget {
  const LoadFailedView({super.key, required this.onRetry, this.titleKey = 'common.load_failed'});

  final Future<void> Function() onRetry;
  final String titleKey;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRetry,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 48),
          const Icon(Icons.cloud_off_rounded, size: 48),
          const SizedBox(height: 12),
          Text(tr(titleKey), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(tr('common.check_internet'), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Center(
            child: ElevatedButton.icon(
              key: const Key('load_failed_retry'),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(tr('retry')),
            ),
          ),
        ],
      ),
    );
  }
}
