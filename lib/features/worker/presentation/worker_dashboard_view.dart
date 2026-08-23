import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../domain/worker_profile_model.dart';
import '../domain/worker_task_model.dart';
import 'worker_task_details_screen.dart';

class WorkerDashboardView extends StatelessWidget {
  const WorkerDashboardView({
    super.key,
    required this.onNavigateToTab,
  });

  final ValueChanged<int> onNavigateToTab;

  @override
  Widget build(BuildContext context) {
    final repository = WorkerRepository.instance;

    return ValueListenableBuilder<WorkerProfile>(
      valueListenable: repository.profileNotifier,
      builder: (context, profile, _) {
        return ValueListenableBuilder<List<WorkerTask>>(
          valueListenable: repository.tasksNotifier,
          builder: (context, tasks, _) {
            final todaysJobs = repository.todaysJobs;
            final pendingTasks = todaysJobs
                .where((t) => t.status == WorkerTaskStatus.pending)
                .toList();
            final activeTasks = todaysJobs
                .where((t) =>
                    t.status == WorkerTaskStatus.accepted ||
                    t.status == WorkerTaskStatus.onTheWay ||
                    t.status == WorkerTaskStatus.inProgress)
                .toList();
            final completion = profile.profileCompletionPercent;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeaderCard(context, profile, repository),
                      const SizedBox(height: 16),

                      if (completion < 100) ...[
                        _buildProfileCompletionCard(context, completion),
                        const SizedBox(height: 16),
                      ],

                      _buildMetricsGrid(
                        context,
                        profile: profile,
                        todaysJobCount: todaysJobs.length,
                        pendingCount: pendingTasks.length,
                        activeCount: activeTasks.length,
                      ),
                      const SizedBox(height: 20),

                      _buildSectionHeader(
                        context,
                        title: "Today's Jobs (${todaysJobs.length})",
                        badgeColor: FixKaroTheme.softFawn,
                        actionText: 'All Jobs',
                        onActionTap: () => onNavigateToTab(1),
                      ),
                      const SizedBox(height: 10),
                      if (todaysJobs.isEmpty)
                        const FixKaroEmptyState(
                          title: 'No jobs for today',
                          description:
                              'You have no assigned jobs today. Go online to receive new work.',
                        )
                      else ...[

                        if (pendingTasks.isNotEmpty) ...[
                          Text(
                            'New Requests',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 8),
                          ...pendingTasks.take(2).map(
                                (task) =>
                                    _buildUrgentTaskCard(context, task, repository),
                              ),
                          const SizedBox(height: 12),
                        ],
                        if (activeTasks.isNotEmpty) ...[
                          Text(
                            'In Progress',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 8),
                          ...activeTasks.map(
                                (task) =>
                                    _buildActiveTaskCard(context, task, repository),
                              ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeaderCard(
    BuildContext context,
    WorkerProfile profile,
    WorkerRepository repository,
  ) {
    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
            child: Text(
              profile.name.isNotEmpty ? profile.name[0] : 'S',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: FixKaroTheme.softFawn,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        profile.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        profile.workerCode,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.softFawn,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 16),
                    const SizedBox(width: 4),
                    Text(
                      '${profile.rating} Rating (${profile.totalJobsCompleted} jobs)',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Switch(
                value: profile.isOnline,
                activeThumbColor: FixKaroDesignSystem.successGreen,
                onChanged: (val) {
                  repository.toggleAvailability(val);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(val
                          ? 'You are now ONLINE and ready for dispatches.'
                          : 'You are now OFFLINE. New jobs will be paused.'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
              Text(
                profile.isOnline ? 'Online (Ready)' : 'Offline',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: profile.isOnline
                      ? FixKaroDesignSystem.successGreen
                      : FixKaroTheme.mutedText,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCompletionCard(BuildContext context, int percent) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Profile Completion',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              Text(
                '$percent%',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: FixKaroTheme.softFawn,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: percent / 100,
              minHeight: 6,
              backgroundColor: FixKaroDesignSystem.cardBorder,
              color: FixKaroTheme.softFawn,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Complete your profile to get more job matches.',
            style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricsGrid(
    BuildContext context, {
    required WorkerProfile profile,
    required int todaysJobCount,
    required int pendingCount,
    required int activeCount,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 640 ? 3 : 2;
        return GridView.count(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: constraints.maxWidth > 640 ? 1.5 : 1.35,
          children: [
            _buildStatCard(
              context,
              title: "Today's Earnings",
              value: '₹${profile.todayEarnings.toStringAsFixed(0)}',
              subtitle: 'Placeholder — payouts in Phase 2',
              icon: Icons.currency_rupee_rounded,
              color: FixKaroDesignSystem.successGreen,
            ),
            _buildStatCard(
              context,
              title: "Today's Jobs",
              value: '$todaysJobCount',
              subtitle: '$pendingCount pending',
              icon: Icons.work_outline_rounded,
              color: FixKaroTheme.softFawn,
            ),
            _buildStatCard(
              context,
              title: 'Active Now',
              value: '$activeCount',
              subtitle: 'In progress today',
              icon: Icons.run_circle_outlined,
              color: const Color(0xFF3B82F6),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: FixKaroTheme.mutedText,
                      fontWeight: FontWeight.w500,
                    ),
              ),
              Icon(icon, size: 18, color: color),
            ],
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
          ),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11,
              color: FixKaroTheme.mutedText,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required String title,
    required Color badgeColor,
    required String actionText,
    required VoidCallback onActionTap,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ],
        ),
        TextButton(
          onPressed: onActionTap,
          child: Text(actionText),
        ),
      ],
    );
  }

  Widget _buildUrgentTaskCard(
    BuildContext context,
    WorkerTask task,
    WorkerRepository repository,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => WorkerTaskDetailsScreen(taskId: task.id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      FixKaroStatusBadge(
                        label: task.priority.label,
                        color: task.priority.color,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        task.taskNumber,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '₹${task.estimatedEarnings.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: FixKaroDesignSystem.successGreen,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                task.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                task.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: FixKaroTheme.mutedText,
                    ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 15, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${task.address}, ${task.city}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroDesignSystem.errorRose,
                        side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onPressed: () => _showRejectDialog(context, task, repository),
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.successGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onPressed: () {
                        repository.acceptTask(task.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Accepted task ${task.taskNumber}!'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      child: const Text('Accept Job'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTaskCard(
    BuildContext context,
    WorkerTask task,
    WorkerRepository repository,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: task.status.color.withValues(alpha: 0.4)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => WorkerTaskDetailsScreen(taskId: task.id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                    'Time: ${task.timeSlot}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: FixKaroTheme.mutedText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                task.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.person_outline, size: 15, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 4),
                  Text(
                    task.clientName,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 14),
                  const Icon(Icons.location_on_outlined, size: 15, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      task.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => WorkerTaskDetailsScreen(taskId: task.id),
                      ),
                    );
                  },
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: const Text('Open Workflow & Actions'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRejectDialog(
    BuildContext context,
    WorkerTask task,
    WorkerRepository repository,
  ) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Reject Task Assignment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Provide reason for declining ${task.taskNumber}:'),
            const SizedBox(height: 10),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                hintText: 'e.g., Distance too far, schedule conflict, tools unavailable',
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final reason = reasonController.text.trim();
              repository.rejectTask(
                task.id,
                reason.isNotEmpty ? reason : 'Declined by specialist',
              );
              Navigator.of(dialogCtx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Task ${task.taskNumber} declined.')),
              );
            },
            child: const Text('Confirm Reject'),
          ),
        ],
      ),
    );
  }
}
