import 'package:flutter/material.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../domain/worker_task_model.dart';

class WorkerMaskedCallWidget extends StatelessWidget {
  const WorkerMaskedCallWidget({
    super.key,
    required this.task,
    required this.onCallPressed,
  });

  final WorkerTask task;
  final VoidCallback onCallPressed;

  bool get isNumberVisible =>
      task.status == WorkerTaskStatus.onTheWay ||
      task.status == WorkerTaskStatus.inProgress;

  String get displayPhone {
    if (isNumberVisible && task.clientPhone.isNotEmpty) {
      return task.clientPhone;
    }
    if (task.clientPhone.length >= 4) {
      final last4 = task.clientPhone.substring(task.clientPhone.length - 4);
      return '******$last4';
    }
    return 'Masked via FixKaro';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.clientName,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              Text(
                displayPhone,
                style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: isNumberVisible ? 'Call Customer' : 'Call via FixKaro',
          icon: const Icon(Icons.call_rounded, size: 20),
          onPressed: onCallPressed,
        ),
      ],
    );
  }
}
