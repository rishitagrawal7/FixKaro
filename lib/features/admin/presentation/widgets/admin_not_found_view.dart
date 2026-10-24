import 'package:flutter/material.dart';
import '../../../../core/design_system/admin_editorial_theme.dart';

class AdminNotFoundView extends StatelessWidget {
  const AdminNotFoundView({
    super.key,
    this.moduleName,
    this.onBackToDashboard,
  });

  final String? moduleName;
  final VoidCallback? onBackToDashboard;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: AdminEditorialTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AdminEditorialTheme.cardBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AdminEditorialTheme.errorRose.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: AdminEditorialTheme.errorRose,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              '404 — Module Not Found',
              style: TextStyle(
                color: AdminEditorialTheme.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              moduleName != null
                  ? 'The module "$moduleName" is postponed or disabled under the current launch configuration.'
                  : 'The requested route or module does not exist or has been disabled.',
              style: const TextStyle(
                color: AdminEditorialTheme.textSecondary,
                fontSize: 14,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AdminEditorialTheme.accentGold,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.dashboard_rounded, size: 18),
              label: const Text(
                'Return to Operations Dashboard',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              onPressed: onBackToDashboard,
            ),
          ],
        ),
      ),
    );
  }
}
