import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';

class WorkerConflictWarningDialog extends StatelessWidget {
  const WorkerConflictWarningDialog({
    super.key,
    required this.targetBookingId,
    required this.conflictMessage,
    required this.conflicts,
    required this.onProceedAccept,
    required this.onDecline,
  });

  final String targetBookingId;
  final String conflictMessage;
  final List<Map<String, dynamic>> conflicts;
  final VoidCallback onProceedAccept;
  final VoidCallback onDecline;

  static Future<bool?> show(
    BuildContext context, {
    required String targetBookingId,
    required String conflictMessage,
    required List<Map<String, dynamic>> conflicts,
    required VoidCallback onProceedAccept,
    required VoidCallback onDecline,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => WorkerConflictWarningDialog(
        targetBookingId: targetBookingId,
        conflictMessage: conflictMessage,
        conflicts: conflicts,
        onProceedAccept: onProceedAccept,
        onDecline: onDecline,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: FixKaroDesignSystem.warningAmber, size: 26),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Schedule Conflict Detected',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              conflictMessage,
              style: const TextStyle(fontSize: 13, color: FixKaroTheme.carbonBlack),
            ),
            const SizedBox(height: 14),
            ...conflicts.map((c) {
              final title = c['existingJobTitle'] ?? 'Committed Job';
              final time = c['existingTime'] ?? '';
              final locality = c['locality'] ?? '';
              final travelMin = c['estimatedTravelMinutes'] ?? 0;
              final msg = c['message'] ?? '';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$title ($time - $locality)',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      msg.isNotEmpty ? msg : 'Estimated travel buffer: $travelMin minutes.',
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
            const Text(
              'Accepting this job may lead to late arrival penalties if travel time exceeds the remaining gap.',
              style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            onDecline();
          },
          child: const Text('Decline Job', style: TextStyle(color: FixKaroDesignSystem.errorRose)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: FixKaroDesignSystem.warningAmber,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            Navigator.of(context).pop();
            onProceedAccept();
          },
          child: const Text('Accept Anyway'),
        ),
      ],
    );
  }
}
