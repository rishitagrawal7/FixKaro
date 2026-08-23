import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../domain/worker_task_model.dart';

class WorkerTaskDetailsScreen extends StatefulWidget {
  const WorkerTaskDetailsScreen({
    super.key,
    required this.taskId,
  });

  final String taskId;

  @override
  State<WorkerTaskDetailsScreen> createState() => _WorkerTaskDetailsScreenState();
}

class _WorkerTaskDetailsScreenState extends State<WorkerTaskDetailsScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<WorkerTask>>(
      valueListenable: _repository.tasksNotifier,
      builder: (context, tasks, _) {
        final task = _repository.getTaskById(widget.taskId);

        if (task == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Task Details')),
            body: const Center(
              child: FixKaroEmptyState(
                title: 'Task not found',
                description: 'This service task may have been reassigned or removed.',
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(task.taskNumber),
            actions: [
              IconButton(
                tooltip: 'Copy Task ID',
                icon: const Icon(Icons.copy_rounded, size: 20),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: task.taskNumber));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Task reference copied to clipboard'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 800),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 1. Status & Overview Header
                            _buildStatusHeader(context, task),
                            const SizedBox(height: 16),

                            // 2. Service Description Card
                            _buildServiceInfoCard(context, task),
                            const SizedBox(height: 16),

                            // 3. Client & Contact Information
                            _buildClientCard(context, task),
                            const SizedBox(height: 16),

                            // 4. Location & Directions
                            _buildLocationCard(context, task),
                            const SizedBox(height: 16),

                            // 5. Completion Photos (if any)
                            if (task.photoUrls.isNotEmpty) ...[
                              _buildPhotosSection(context, task),
                              const SizedBox(height: 16),
                            ],

                            // 6. Workflow Timeline & History
                            _buildTimelineSection(context, task),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Sticky Action Bottom Bar
                _buildActionBottomBar(context, task),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusHeader(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              FixKaroStatusBadge(
                label: task.status.label,
                color: task.status.color,
              ),
              Text(
                'Earnings: ₹${task.estimatedEarnings.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: FixKaroDesignSystem.successGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            task.title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  task.category,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: FixKaroTheme.softFawn,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FixKaroStatusBadge(
                label: task.priority.label,
                color: task.priority.color,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildServiceInfoCard(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Job Requirements',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            task.description,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4),
          ),
          const Divider(height: 24),
          Row(
            children: [
              const Icon(Icons.event_rounded, size: 18, color: FixKaroTheme.mutedText),
              const SizedBox(width: 8),
              Text(
                'Date: ${task.scheduledDate.day}/${task.scheduledDate.month}/${task.scheduledDate.year}',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const Spacer(),
              const Icon(Icons.access_time_rounded, size: 18, color: FixKaroTheme.mutedText),
              const SizedBox(width: 8),
              Text(
                task.timeSlot,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ],
          ),
          if (task.rejectReason != null) ...[
            const Divider(height: 24),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.cancel_outlined, color: FixKaroDesignSystem.errorRose, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Rejection Reason: ${task.rejectReason}',
                      style: const TextStyle(
                        color: FixKaroDesignSystem.errorRose,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (task.completionNotes != null) ...[
            const Divider(height: 24),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.verified_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Completion Notes: ${task.completionNotes}',
                      style: const TextStyle(
                        color: FixKaroDesignSystem.successGreen,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildClientCard(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Customer Details',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const Icon(Icons.person_pin_rounded, color: FixKaroTheme.softFawn),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              CircleAvatar(
                backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                child: Text(
                  task.clientName.isNotEmpty ? task.clientName[0] : 'C',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: FixKaroTheme.softFawn,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.clientName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    Text(
                      task.clientPhone,
                      style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                icon: const Icon(Icons.call_rounded, size: 20),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Calling customer ${task.clientName} at ${task.clientPhone}...'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Opening chat with ${task.clientName}...'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Service Location',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const Icon(Icons.map_rounded, color: FixKaroTheme.softFawn),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            task.address,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(
            '${task.city} - ${task.pincode}',
            style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy Address'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(
                      text: '${task.address}, ${task.city} - ${task.pincode}',
                    ));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Full address copied to clipboard'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.directions_rounded, size: 16),
                  label: const Text('Get Directions'),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Opening Google Maps navigation to ${task.address}...'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhotosSection(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Verified Job Photos (${task.photoUrls.length})',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 10),
          Row(
            children: task.photoUrls.map((url) {
              return Container(
                width: 72,
                height: 72,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                ),
                child: const Icon(Icons.image_rounded, color: FixKaroTheme.softFawn),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineSection(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Workflow Timeline',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 14),
          if (task.timeline.isEmpty)
            const Text(
              'No status events recorded yet.',
              style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
            )
          else
            ...task.timeline.asMap().entries.map((entry) {
              final index = entry.key;
              final event = entry.value;
              final isLast = index == task.timeline.length - 1;

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: event.status.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (!isLast)
                        Container(
                          width: 2,
                          height: 36,
                          color: FixKaroDesignSystem.cardBorder,
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                event.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                '${event.timestamp.hour.toString().padLeft(2, '0')}:${event.timestamp.minute.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                  color: FixKaroTheme.mutedText,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          if (event.description != null &&
                              event.description!.isNotEmpty)
                            Text(
                              event.description!,
                              style: const TextStyle(
                                color: FixKaroTheme.mutedText,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _buildActionBottomBar(BuildContext context, WorkerTask task) {
    if (task.status == WorkerTaskStatus.completed ||
        task.status == WorkerTaskStatus.rejected) {
      return Container(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
        decoration: const BoxDecoration(
          color: FixKaroDesignSystem.cardSurface,
          border: Border(top: BorderSide(color: FixKaroDesignSystem.cardBorder)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  task.status == WorkerTaskStatus.completed
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  color: task.status.color,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  task.status == WorkerTaskStatus.completed
                      ? 'Task Completed & Settled'
                      : 'Task Closed (Rejected)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: task.status.color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
      decoration: const BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        border: Border(top: BorderSide(color: FixKaroDesignSystem.cardBorder)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: _buildWorkflowButtons(context, task),
        ),
      ),
    );
  }

  Widget _buildWorkflowButtons(BuildContext context, WorkerTask task) {
    switch (task.status) {
      case WorkerTaskStatus.pending:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: FixKaroDesignSystem.errorRose,
                  side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () => _showRejectSheet(context, task),
                child: const Text('Decline Job'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.successGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('Accept Job'),
                onPressed: () {
                  _repository.acceptTask(task.id);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Job accepted! You can now start transit.')),
                  );
                },
              ),
            ),
          ],
        );

      case WorkerTaskStatus.accepted:
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF8B5CF6),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            icon: const Icon(Icons.navigation_rounded, size: 18),
            label: const Text('Start Transit (On the Way)'),
            onPressed: () {
              _repository.startTransit(task.id);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Status updated to On the Way! Customer notified.')),
              );
            },
          ),
        );

      case WorkerTaskStatus.onTheWay:
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEC4899),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text('Arrived at Location (Start Task)'),
            onPressed: () {
              _repository.startTask(task.id);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Task started! Work in progress.')),
              );
            },
          ),
        );

      case WorkerTaskStatus.inProgress:
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroDesignSystem.successGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            icon: const Icon(Icons.check_circle_rounded, size: 18),
            label: const Text('Complete Task & Upload Proof'),
            onPressed: () => _showCompletionSheet(context, task),
          ),
        );

      case WorkerTaskStatus.completed:
      case WorkerTaskStatus.rejected:
        return const SizedBox.shrink();
    }
  }

  void _showRejectSheet(BuildContext context, WorkerTask task) {
    final reasonController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(bottomCtx).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Decline Task ${task.taskNumber}',
              style: Theme.of(bottomCtx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Please let the dispatch team know why you cannot service this order:',
              style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                hintText: 'e.g., Heavy traffic, specialized spare parts not in stock, outside working hours',
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.errorRose,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final reason = reasonController.text.trim();
                _repository.rejectTask(
                  task.id,
                  reason.isNotEmpty ? reason : 'Declined by specialist',
                );
                Navigator.of(bottomCtx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Task ${task.taskNumber} declined.')),
                );
              },
              child: const Text('Submit Decline'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCompletionSheet(BuildContext context, WorkerTask task) {
    final notesController = TextEditingController();
    int photoCount = 1;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(bottomCtx).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.verified_rounded, color: FixKaroDesignSystem.successGreen),
                    const SizedBox(width: 8),
                    Text(
                      'Complete Job & Submit Proof',
                      style: Theme.of(bottomCtx).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Record work summary and attach inspection photos for client invoice verification.',
                  style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  decoration: const InputDecoration(
                    labelText: 'Work Resolution Notes',
                    hintText: 'Describe parts replaced, pressure testing, and final checks...',
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add_a_photo_outlined, size: 16),
                      label: Text('Attach Photo ($photoCount/3)'),
                      onPressed: () {
                        if (photoCount < 3) {
                          setSheetState(() => photoCount++);
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$photoCount photo(s) attached',
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FixKaroDesignSystem.successGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () {
                    final notes = notesController.text.trim();
                    _repository.completeTask(
                      taskId: task.id,
                      notes: notes.isNotEmpty ? notes : 'Job completed and verified by client.',
                      photoUrls: List.generate(
                        photoCount,
                        (i) => 'https://media.fixkaro.in/reviews/proof_${task.id}_$i.jpg',
                      ),
                    );
                    Navigator.of(bottomCtx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Task ${task.taskNumber} marked COMPLETED! 🎉'),
                        backgroundColor: FixKaroDesignSystem.successGreen,
                      ),
                    );
                  },
                  child: const Text('Confirm Completion'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
