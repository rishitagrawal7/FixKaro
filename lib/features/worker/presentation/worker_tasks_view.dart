import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../domain/worker_task_model.dart';
import '../services/worker_language_voice_service.dart';
import 'worker_demand_heatmap_screen.dart';
import 'worker_peak_pay_screen.dart';
import 'worker_task_details_screen.dart';

enum TaskTabCategory { available, upcoming, active, completed }

class WorkerTasksView extends StatefulWidget {
  const WorkerTasksView({super.key});

  @override
  State<WorkerTasksView> createState() => _WorkerTasksViewState();
}

class _WorkerTasksViewState extends State<WorkerTasksView> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WorkerRepository.instance.refreshTasksFromBackend();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = WorkerRepository.instance;

    return ValueListenableBuilder<List<WorkerTask>>(
      valueListenable: repository.tasksNotifier,
      builder: (context, allTasks, _) {
        final query = _searchQuery.trim().toLowerCase();

        final filteredTasks = allTasks.where((task) {
          if (query.isEmpty) return true;
          return task.title.toLowerCase().contains(query) ||
              task.taskNumber.toLowerCase().contains(query) ||
              task.clientName.toLowerCase().contains(query) ||
              task.address.toLowerCase().contains(query) ||
              task.city.toLowerCase().contains(query) ||
              task.category.toLowerCase().contains(query);
        }).toList();

        final availableTasks = filteredTasks.where((t) => t.status == WorkerTaskStatus.pending).toList();
        final upcomingTasks = filteredTasks.where((t) => t.status == WorkerTaskStatus.accepted).toList();
        final activeTasks = filteredTasks
            .where((t) => t.status == WorkerTaskStatus.onTheWay || t.status == WorkerTaskStatus.inProgress)
            .toList();
        final completedTasks = filteredTasks
            .where((t) =>
                t.status == WorkerTaskStatus.completed ||
                t.status == WorkerTaskStatus.rejected)
            .toList();

        return Column(
          children: [
            // Top Search Bar
            Container(
              color: FixKaroDesignSystem.cardSurface,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  hintText: WorkerLanguageVoiceService.instance.t('search_jobs_hint'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: FixKaroDesignSystem.softSand,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                  ),
                ),
              ),
            ),

            // Live Surge & Hotspots Action Strip
            Container(
              color: FixKaroDesignSystem.cardSurface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.local_fire_department_rounded, size: 14, color: FixKaroDesignSystem.errorRose),
                      label: const Text('Demand Heatmap', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkerDemandHeatmapScreen())),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.bolt_rounded, size: 14, color: FixKaroDesignSystem.warningAmber),
                      label: const Text('Peak Pay Surge', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkerPeakPayScreen())),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.gps_fixed_rounded, size: 14, color: Color(0xFF6366F1)),
                        label: const Text('New GPS Test Job', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF4F46E5))),
                        backgroundColor: const Color(0xFFEEF2FF),
                        onPressed: () async {
                          final task = await repository.createGpsTestBooking();
                          if (!context.mounted) return;
                          if (task != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Test Job ${task.taskNumber} assigned!'),
                                backgroundColor: FixKaroDesignSystem.successGreen,
                              ),
                            );
                          } else {
                            final err = repository.lastGpsTestBookingError ?? 'Ensure backend is running.';
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to create test job: $err'),
                                duration: const Duration(seconds: 4),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Tab Bar
            Container(
              color: FixKaroDesignSystem.cardSurface,
              child: TabBar(
                controller: _tabController,
                isScrollable: false,
                indicatorColor: FixKaroDesignSystem.successGreen,
                labelColor: FixKaroDesignSystem.successGreen,
                unselectedLabelColor: FixKaroTheme.mutedText,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                tabs: [
                  Tab(text: 'Available (${availableTasks.length})'),
                  Tab(text: 'Upcoming (${upcomingTasks.length})'),
                  Tab(text: 'Active (${activeTasks.length})'),
                  Tab(text: 'Completed (${completedTasks.length})'),
                ],
              ),
            ),

            // Tab Content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildTaskList(
                    context,
                    tasks: availableTasks,
                    category: TaskTabCategory.available,
                    emptyTitle: 'No Available Jobs in Area',
                    emptySubtitle:
                        'Keep your status Online. New dispatch orders in your serviceable PIN codes will appear here immediately.',
                  ),
                  _buildTaskList(
                    context,
                    tasks: upcomingTasks,
                    category: TaskTabCategory.upcoming,
                    emptyTitle: 'No Scheduled Jobs',
                    emptySubtitle:
                        'Upcoming bookings accepted for later today or tomorrow will be listed here.',
                  ),
                  _buildTaskList(
                    context,
                    tasks: activeTasks,
                    category: TaskTabCategory.active,
                    emptyTitle: 'No Active Service in Progress',
                    emptySubtitle:
                        'Accept a job from Available to begin travelling or start on-site repair work.',
                  ),
                  _buildTaskList(
                    context,
                    tasks: completedTasks,
                    category: TaskTabCategory.completed,
                    emptyTitle: 'No Completed Jobs Yet',
                    emptySubtitle:
                        'Past fulfilled orders with receipts, customer ratings, and earnings statements will appear here.',
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTaskList(
    BuildContext context, {
    required List<WorkerTask> tasks,
    required TaskTabCategory category,
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    if (tasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                category == TaskTabCategory.available
                    ? Icons.radar_rounded
                    : (category == TaskTabCategory.active ? Icons.handyman_outlined : Icons.work_history_outlined),
                size: 52,
                color: FixKaroTheme.mutedText.withValues(alpha: 0.4),
              ),
              const SizedBox(height: 16),
              Text(
                emptyTitle,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                emptySubtitle,
                style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13, height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.successGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh Jobs'),
                onPressed: () {
                  WorkerRepository.instance.refreshTasksFromBackend();
                },
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => WorkerRepository.instance.refreshTasksFromBackend(),
      color: FixKaroDesignSystem.successGreen,
      child: ListView.builder(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
        itemCount: tasks.length,
        itemBuilder: (context, index) {
          final task = tasks[index];
          return _buildJobCard(context, task, category);
        },
      ),
    );
  }

  Widget _buildJobCard(BuildContext context, WorkerTask task, TaskTabCategory category) {
    // ONE clear, obvious next CTA per state
    final String ctaLabel;
    final IconData ctaIcon;
    final Color ctaColor;
    final bool isCtaPrimary;

    switch (task.status) {
      case WorkerTaskStatus.pending:
        ctaLabel = 'Review & Accept Job';
        ctaIcon = Icons.check_circle_rounded;
        ctaColor = FixKaroDesignSystem.successGreen;
        isCtaPrimary = true;
        break;
      case WorkerTaskStatus.accepted:
        ctaLabel = 'Start Navigation';
        ctaIcon = Icons.navigation_rounded;
        ctaColor = const Color(0xFF8B5CF6);
        isCtaPrimary = true;
        break;
      case WorkerTaskStatus.onTheWay:
        ctaLabel = 'I Have Arrived (Verify OTP)';
        ctaIcon = Icons.location_on_rounded;
        ctaColor = const Color(0xFFEC4899);
        isCtaPrimary = true;
        break;
      case WorkerTaskStatus.inProgress:
        ctaLabel = 'Resume Service & Checklist';
        ctaIcon = Icons.handyman_rounded;
        ctaColor = FixKaroDesignSystem.warningAmber;
        isCtaPrimary = true;
        break;
      case WorkerTaskStatus.completed:
        ctaLabel = 'View Receipt & Details';
        ctaIcon = Icons.receipt_long_rounded;
        ctaColor = FixKaroDesignSystem.successGreen;
        isCtaPrimary = false;
        break;
      case WorkerTaskStatus.rejected:
        ctaLabel = 'View Cancellation Details';
        ctaIcon = Icons.info_outline_rounded;
        ctaColor = FixKaroTheme.mutedText;
        isCtaPrimary = false;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(
          color: (task.status == WorkerTaskStatus.inProgress || task.status == WorkerTaskStatus.onTheWay)
              ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.6)
              : FixKaroDesignSystem.cardBorder,
          width: (task.status == WorkerTaskStatus.inProgress || task.status == WorkerTaskStatus.onTheWay) ? 1.5 : 1,
        ),
        boxShadow: (task.status == WorkerTaskStatus.inProgress || task.status == WorkerTaskStatus.onTheWay)
            ? [
                BoxShadow(
                  color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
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
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Status badge, Task ID, Preference star, Earning
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FixKaroStatusBadge(label: task.status.label, color: task.status.color),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            task.taskNumber,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ValueListenableBuilder<Set<String>>(
                        valueListenable: WorkerRepository.instance.preferredJobIdsNotifier,
                        builder: (context, preferredIds, _) {
                          final isPreferred = preferredIds.contains(task.id);
                          return IconButton(
                            iconSize: 20,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            tooltip: isPreferred ? 'Preferred Job (Priority Dispatch)' : 'Mark Preferred Job',
                            icon: Icon(
                              isPreferred ? Icons.star_rounded : Icons.star_outline_rounded,
                              color: isPreferred ? FixKaroDesignSystem.warningAmber : FixKaroTheme.mutedText,
                            ),
                            onPressed: () async {
                              final updated = !isPreferred;
                              final ok = await WorkerRepository.instance.setJobPreference(
                                task.id,
                                updated,
                              );
                              if (context.mounted && ok) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      updated
                                          ? 'Task ${task.taskNumber} marked as preferred! Priority dispatch signaled.'
                                          : 'Preference removed for ${task.taskNumber}.',
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                          );
                        },
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '₹${task.estimatedEarnings.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: FixKaroDesignSystem.successGreen,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (task.isExpress) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade700,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        AppLocalizations.of(context)?.expressLabel ?? 'EXPRESS',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (task.expressBonusPaise != null && task.expressBonusPaise! > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          '+₹${(task.expressBonusPaise! / 100).toStringAsFixed(0)}',
                          style: TextStyle(
                            color: Colors.orange.shade800,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    task.category,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroTheme.softFawn),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.access_time_rounded, size: 14, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      task.timeSlot,
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (task.distanceKm != null || task.etaMinutes != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${task.distanceKm != null ? '${task.distanceKm!.toStringAsFixed(1)} km' : ''}'
                  '${task.distanceKm != null && task.etaMinutes != null ? ' · ' : ''}'
                  '${task.etaMinutes != null ? '~${task.etaMinutes} min' : ''}',
                  style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
              ],
              const SizedBox(height: 8),

              // Location & Distance
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 15, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      task.status == WorkerTaskStatus.pending
                          ? '${task.city}${task.pincode.isNotEmpty ? ' - ${task.pincode}' : ''} (Full address after accept)'
                          : '${task.address}, ${task.city}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.softSand,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_city_rounded, size: 12, color: FixKaroTheme.mutedText),
                        const SizedBox(width: 3),
                        Text(
                          task.city,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ONE obvious next CTA
              SizedBox(
                width: double.infinity,
                child: isCtaPrimary
                    ? ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ctaColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                          ),
                          elevation: 0,
                        ),
                        icon: Icon(ctaIcon, size: 18),
                        label: Text(
                          ctaLabel,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => WorkerTaskDetailsScreen(taskId: task.id),
                            ),
                          );
                        },
                      )
                    : OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: ctaColor,
                          side: BorderSide(color: ctaColor.withValues(alpha: 0.4)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                          ),
                        ),
                        icon: Icon(ctaIcon, size: 16),
                        label: Text(
                          ctaLabel,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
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
      ),
    );
  }
}
