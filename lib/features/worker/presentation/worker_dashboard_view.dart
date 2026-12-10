import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../data/worker_repository.dart';
import '../domain/worker_profile_model.dart';
import '../domain/worker_task_model.dart';
import '../services/worker_offline_sync_service.dart';
import '../services/worker_language_voice_service.dart';
import 'worker_inventory_screen.dart';
import 'worker_kyc_screen.dart';
import 'worker_reliability_score_screen.dart';
import 'worker_route_planner_screen.dart';
import 'worker_service_areas_screen.dart';
import 'worker_service_guides_screen.dart';
import 'worker_shift_tracker_screen.dart';
import 'worker_task_details_screen.dart';
import 'worker_tools_screen.dart';
import '../../../core/services/app_config_service.dart';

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
            final completedToday = todaysJobs
                .where((t) => t.status == WorkerTaskStatus.completed)
                .length;
            final WorkerTask? nextOrActiveJob = activeTasks.isNotEmpty
                ? activeTasks.first
                : (pendingTasks.isNotEmpty
                    ? pendingTasks.first
                    : todaysJobs
                        .where((t) =>
                            t.status != WorkerTaskStatus.completed &&
                            t.status != WorkerTaskStatus.rejected)
                        .firstOrNull);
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
                      const SizedBox(height: 14),

                      if (pendingTasks.isNotEmpty) ...[
                        _buildPendingAlertsBanner(
                          context,
                          pendingTasks.length,
                          () => onNavigateToTab(1),
                        ),
                        const SizedBox(height: 14),
                      ],

                      if (completion < 100) ...[
                        _buildProfileCompletionCard(context, profile),
                        const SizedBox(height: 14),
                      ],

                      _buildMetricsGrid(
                        context,
                        profile: profile,
                        todaysJobCount: todaysJobs.length,
                        pendingCount: pendingTasks.length,
                        activeCount: activeTasks.length,
                      ),
                      const SizedBox(height: 8),
                      _buildSyncAndUpdatedRow(context, profile),
                      _buildTodayProgressBar(context, completedToday, todaysJobs.length),
                      const SizedBox(height: 14),

                      // Dynamic partner announcements / banners from AppConfigService
                      ValueListenableBuilder<Map<String, dynamic>?>(
                        valueListenable: AppConfigService.instance.configNotifier,
                        builder: (context, _, _) {
                          final banners = AppConfigService.instance.banners;
                          if (banners.isEmpty) return const SizedBox.shrink();
                          final b = banners.first;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: FixKaroSectionCard(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              child: Row(
                                children: [
                                  const Icon(Icons.campaign_rounded, color: FixKaroTheme.softFawn, size: 22),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(b['title']?.toString() ?? 'Partner Notice', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                        if ((b['subtitle']?.toString() ?? '').isNotEmpty)
                                          Text(b['subtitle'].toString(), style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 6),

                      if (profile.cashLimit > 0 && profile.cashInHand >= profile.cashLimit * 0.7) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: (profile.cashInHand >= profile.cashLimit
                                    ? FixKaroDesignSystem.errorRose
                                    : FixKaroDesignSystem.warningAmber)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: profile.cashInHand >= profile.cashLimit
                                  ? FixKaroDesignSystem.errorRose
                                  : FixKaroDesignSystem.warningAmber,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                color: profile.cashInHand >= profile.cashLimit
                                    ? FixKaroDesignSystem.errorRose
                                    : FixKaroDesignSystem.warningAmber,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Cash ₹${profile.cashInHand.toStringAsFixed(0)} / ₹${profile.cashLimit.toStringAsFixed(0)} — '
                                  '${WorkerLanguageVoiceService.instance.t(profile.cashInHand >= profile.cashLimit ? 'cash_limit_blocked' : 'cash_limit_warning')}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      if (nextOrActiveJob != null) ...[
                        _buildNextJobHeroCard(context, nextOrActiveJob),
                        const SizedBox(height: 16),
                      ],

                      _buildSectionHeader(
                        context,
                        title: "Today's Schedule (${todaysJobs.length})",
                        badgeColor: FixKaroTheme.softFawn,
                        actionText: 'All Jobs',
                        onActionTap: () => onNavigateToTab(1),
                      ),
                      const SizedBox(height: 10),
                      if (todaysJobs.isEmpty)
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Icon(
                                profile.isOnline
                                    ? Icons.radar_rounded
                                    : Icons.pause_circle_outline_rounded,
                                size: 48,
                                color: profile.isOnline
                                    ? FixKaroDesignSystem.successGreen
                                    : FixKaroTheme.mutedText,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                profile.isOnline
                                    ? "You're Online & Active"
                                    : "You're Currently Offline",
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                profile.isOnline
                                    ? "No new jobs right now. We'll notify you automatically when a matching customer request appears in your service areas."
                                    : "Toggle online at the top of your screen to start receiving job matches in your service areas.",
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: FixKaroTheme.mutedText,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.refresh_rounded, size: 16),
                                    label: const Text('Refresh Opportunities'),
                                    onPressed: () {
                                      repository.refreshTasksFromBackend();
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Refreshed job dispatches.'),
                                          duration: Duration(seconds: 1),
                                        ),
                                      );
                                    },
                                  ),
                                  ElevatedButton.icon(
                                    icon: const Icon(Icons.map_outlined, size: 16),
                                    label: const Text('Service Areas'),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => const WorkerServiceAreasScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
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

                      const SizedBox(height: 24),
                      // Operational Quick Actions
                      Text(
                        'Partner Field Operations',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildQuickActionCard(
                              context,
                              title: 'Shift & Attendance',
                              icon: Icons.access_time_filled_rounded,
                              color: const Color(0xFF3B82F6),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const WorkerShiftTrackerScreen(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildQuickActionCard(
                              context,
                              title: 'Route Planner',
                              icon: Icons.alt_route_rounded,
                              color: const Color(0xFF0284C7),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const WorkerRoutePlannerScreen(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildQuickActionCard(
                              context,
                              title: 'Inventory Stock',
                              icon: Icons.inventory_2_rounded,
                              color: FixKaroDesignSystem.warningAmber,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const WorkerInventoryScreen(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildQuickActionCard(
                              context,
                              title: 'Tools Checklist',
                              icon: Icons.construction_rounded,
                              color: const Color(0xFF8B5CF6),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const WorkerToolsScreen(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildQuickActionCard(
                              context,
                              title: 'Service SOP Guides',
                              icon: Icons.menu_book_rounded,
                              color: const Color(0xFF0D9488),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const WorkerServiceGuidesScreen(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildQuickActionCard(
                              context,
                              title: 'Reliability Score',
                              icon: Icons.shield_rounded,
                              color: FixKaroDesignSystem.successGreen,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const WorkerReliabilityScoreScreen(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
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
                    Expanded(
                      child: Text(
                        '${profile.rating} Rating (${profile.totalJobsCompleted} jobs)',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(
                scale: 0.85,
                child: Switch(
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

  Widget _buildProfileCompletionCard(BuildContext context, WorkerProfile profile) {
    final percent = profile.profileCompletionPercent;
    final List<({String label, IconData icon, VoidCallback onTap})> missingItems = [];

    if (profile.selectedServices.isEmpty) {
      missingItems.add((
        label: 'Select Services',
        icon: Icons.handyman_outlined,
        onTap: () => onNavigateToTab(2),
      ));
    }
    if (profile.currentCity.isEmpty || profile.address.isEmpty) {
      missingItems.add((
        label: 'Add Address & City',
        icon: Icons.home_outlined,
        onTap: () => onNavigateToTab(2),
      ));
    }
    missingItems.add((
      label: 'Service Areas',
      icon: Icons.map_outlined,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const WorkerServiceAreasScreen()),
      ),
    ));
    missingItems.add((
      label: 'Complete KYC',
      icon: Icons.badge_outlined,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const WorkerKycScreen()),
      ),
    ));

    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Profile Completion',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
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
          const SizedBox(height: 8),
          const Text(
            'Complete pending items to increase job match eligibility:',
            style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: missingItems.take(3).map((item) {
              return ActionChip(
                avatar: Icon(item.icon, size: 14, color: FixKaroTheme.softFawn),
                label: Text(item.label, style: const TextStyle(fontSize: 11)),
                onPressed: item.onTap,
                side: BorderSide(color: FixKaroTheme.softFawn.withValues(alpha: 0.3)),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingAlertsBanner(BuildContext context, int pendingCount, VoidCallback onTap) {
    if (pendingCount == 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.notification_important_rounded, color: FixKaroDesignSystem.warningAmber, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$pendingCount new dispatch request${pendingCount > 1 ? "s" : ""} waiting for your response.',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.carbonBlack),
            ),
          ),
          TextButton(
            onPressed: onTap,
            child: const Text('Review', style: TextStyle(fontWeight: FontWeight.bold, color: FixKaroDesignSystem.warningAmber)),
          ),
        ],
      ),
    );
  }

  Widget _buildTodayProgressBar(BuildContext context, int completed, int total) {
    final progress = total > 0 ? (completed / total) : 0.0;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FixKaroDesignSystem.cardBorder.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.task_alt_rounded, size: 16, color: FixKaroTheme.softFawn),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        "Today's Progress",
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '$completed of $total completed (${(progress * 100).toInt()}%)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroTheme.mutedText),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total > 0 ? progress : 0.0,
              minHeight: 6,
              backgroundColor: FixKaroDesignSystem.cardBorder.withValues(alpha: 0.4),
              color: progress >= 1.0 && total > 0 ? FixKaroDesignSystem.successGreen : FixKaroTheme.softFawn,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNextJobHeroCard(BuildContext context, WorkerTask task) {
    final statusColor = task.status.color;
    final isWorking = task.status == WorkerTaskStatus.inProgress;
    final isOnTheWay = task.status == WorkerTaskStatus.onTheWay;
    final isPending = task.status == WorkerTaskStatus.pending;
    final String ctaLabel;
    final IconData ctaIcon;
    if (isWorking) {
      ctaLabel = 'Resume Service & Checklist';
      ctaIcon = Icons.construction_rounded;
    } else if (isOnTheWay) {
      ctaLabel = 'I Have Arrived (Enter OTP)';
      ctaIcon = Icons.pin_drop_rounded;
    } else if (isPending) {
      ctaLabel = 'Review & Accept Dispatch';
      ctaIcon = Icons.assignment_turned_in_rounded;
    } else {
      ctaLabel = 'Start Transit (Navigate)';
      ctaIcon = Icons.navigation_rounded;
    }

    return Container(
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, size: 16, color: statusColor),
                const SizedBox(width: 6),
                Text(
                  isWorking
                      ? 'ACTIVE JOB IN PROGRESS'
                      : (isOnTheWay
                          ? 'EN ROUTE TO CUSTOMER'
                          : (isPending ? 'NEW DISPATCH REQUEST' : 'NEXT SCHEDULED SERVICE')),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: statusColor,
                  ),
                ),
                const Spacer(),
                Text(
                  '₹${task.estimatedEarnings.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: FixKaroDesignSystem.successGreen,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        task.title,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      task.timeSlot,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroTheme.mutedText),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.person_outline_rounded, size: 14, color: FixKaroTheme.mutedText),
                    const SizedBox(width: 4),
                    Text(
                      task.clientName,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 12),
                    const Icon(Icons.location_on_outlined, size: 14, color: FixKaroTheme.mutedText),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${task.address}, ${task.city}',
                        style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: statusColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: Icon(ctaIcon, size: 18),
                    label: Text(ctaLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WorkerTaskDetailsScreen(taskId: task.id),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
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
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 640 ? 3 : 2;
        return GridView.count(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: constraints.maxWidth > 640 ? 1.5 : 1.18,
          children: [
            _buildStatCard(
              context,
              title: l10n?.todaysEarnings ?? "Today's Earnings",
              value: '₹${profile.todayEarnings.toStringAsFixed(0)}',
              subtitle: l10n?.todaysEarnings ?? "Today's job earnings",
              icon: Icons.currency_rupee_rounded,
              color: FixKaroDesignSystem.successGreen,
            ),
            _buildStatCard(
              context,
              title: l10n?.todaysJobs ?? "Today's Jobs",
              value: '$todaysJobCount',
              subtitle: '$pendingCount pending',
              icon: Icons.work_outline_rounded,
              color: FixKaroTheme.softFawn,
            ),
            _buildStatCard(
              context,
              title: l10n?.activeNow ?? 'Active Now',
              value: '$activeCount',
              subtitle: 'In progress today',
              icon: Icons.run_circle_outlined,
              color: const Color(0xFF3B82F6),
            ),
            _buildStatCard(
              context,
              title: l10n?.cashInHand ?? 'Cash in Hand',
              value: '₹${profile.cashInHand.toStringAsFixed(0)}',
              subtitle: '${l10n?.cashLimit ?? 'Limit'} ₹${profile.cashLimit.toStringAsFixed(0)}',
              icon: Icons.payments_outlined,
              color: profile.cashInHand >= profile.cashLimit
                  ? FixKaroDesignSystem.errorRose
                  : Colors.amber.shade800,
            ),
          ],
        );
      },
    );
  }

  Widget _buildSyncAndUpdatedRow(BuildContext context, WorkerProfile profile) {
    final l10n = AppLocalizations.of(context);
    final lastUpdated = profile.lastCacheUpdatedAt;
    String updatedLabel = l10n?.lastUpdatedJustNow ?? 'Last updated: just now';
    if (lastUpdated != null) {
      final diffMin = DateTime.now().difference(lastUpdated).inMinutes;
      if (diffMin > 0) {
        updatedLabel = 'Last updated: $diffMin min ago';
      }
    }
    return ValueListenableBuilder<List<WorkerQueuedAction>>(
      valueListenable: WorkerOfflineSyncService.instance.queueNotifier,
      builder: (context, _, _) {
        final pendingSync = WorkerOfflineSyncService.instance.pendingCount;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              updatedLabel,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroTheme.mutedText),
            ),
            if (pendingSync > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.orange.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${l10n?.pendingSync ?? 'Pending sync'}: $pendingSync',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.orange.shade900),
                ),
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
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: FixKaroTheme.mutedText,
                        fontWeight: FontWeight.w500,
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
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

  Widget _buildQuickActionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: FixKaroDesignSystem.cardSurface,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
          border: Border.all(color: FixKaroDesignSystem.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: FixKaroTheme.mutedText),
          ],
        ),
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
        Expanded(
          child: Row(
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
              Flexible(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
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
    return _UrgentTaskCard(task: task, repository: repository);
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
}


// ---------------------------------------------------------------------------
// Stateful urgent task card with acceptance countdown timer
// ---------------------------------------------------------------------------
class _UrgentTaskCard extends StatefulWidget {
  const _UrgentTaskCard({required this.task, required this.repository});
  final WorkerTask task;
  final WorkerRepository repository;

  @override
  State<_UrgentTaskCard> createState() => _UrgentTaskCardState();
}

class _UrgentTaskCardState extends State<_UrgentTaskCard> {
  Timer? _timer;
  Duration _remaining = Duration.zero;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    final expiresAt = widget.task.acceptanceExpiresAt;
    if (expiresAt == null) return; // no expiry — no countdown

    final now = DateTime.now().toUtc();
    final diff = expiresAt.toUtc().difference(now);

    if (diff.isNegative) {
      _expired = true;
      return;
    }

    _remaining = diff;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = widget.task.acceptanceExpiresAt!.toUtc().difference(DateTime.now().toUtc());
      if (!mounted) return;
      if (remaining.isNegative) {
        setState(() {
          _remaining = Duration.zero;
          _expired = true;
        });
        _timer?.cancel();
      } else {
        setState(() => _remaining = remaining);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatRemaining() {
    final m = _remaining.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final repository = widget.repository;
    final hasCountdown = task.acceptanceExpiresAt != null;
    final borderColor = _expired
        ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.6)
        : FixKaroDesignSystem.warningAmber.withValues(alpha: 0.5);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: borderColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        onTap: _expired
            ? null
            : () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => WorkerTaskDetailsScreen(taskId: task.id),
                  ),
                ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: badge + task number + earnings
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

              // Countdown row (only when expiry is set)
              if (hasCountdown) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      _expired ? Icons.timer_off_outlined : Icons.timer_outlined,
                      size: 14,
                      color: _expired
                          ? FixKaroDesignSystem.errorRose
                          : (_remaining.inSeconds <= 30
                              ? FixKaroDesignSystem.errorRose
                              : FixKaroDesignSystem.warningAmber),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _expired
                          ? 'Acceptance window expired'
                          : 'Accept within ${_formatRemaining()}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _expired
                            ? FixKaroDesignSystem.errorRose
                            : (_remaining.inSeconds <= 30
                                ? FixKaroDesignSystem.errorRose
                                : FixKaroDesignSystem.warningAmber),
                      ),
                    ),
                  ],
                ),
              ],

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

              if (_expired)
                // Expired state: single muted label, no action buttons
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Job re-dispatched — acceptance window closed',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: FixKaroDesignSystem.errorRose,
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: FixKaroDesignSystem.errorRose,
                          side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onPressed: () {
                          showDialog<void>(
                            context: context,
                            builder: (dialogCtx) => AlertDialog(
                              title: Text('Reject ${task.taskNumber}?'),
                              content: const Text('Are you sure you want to decline this job?'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(dialogCtx).pop(),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () {
                                    repository.rejectTask(task.id, 'Declined by worker');
                                    Navigator.of(dialogCtx).pop();
                                  },
                                  child: const Text('Reject', style: TextStyle(color: FixKaroDesignSystem.errorRose)),
                                ),
                              ],
                            ),
                          );
                        },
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
                        onPressed: () async {
                          final ok = await repository.acceptTask(task.id);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Accepted task ${task.taskNumber}!'
                                    : (repository.lastAcceptError ?? 'This job was taken by another worker.'),
                              ),
                              backgroundColor: ok ? null : FixKaroDesignSystem.errorRose,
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
}
