import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../data/worker_repository.dart';
import '../domain/worker_task_model.dart';
import '../services/worker_language_voice_service.dart';
import 'worker_task_details_screen.dart';
import '../../../core/services/localization_service.dart';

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
                    if (kDebugMode) ...[
                      ActionChip(
                        avatar: const Icon(Icons.gps_fixed_rounded, size: 14, color: Color(0xFF6366F1)),
                        label: Text(tr('worker.tasks.new_gps_test_job'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF4F46E5))),
                        backgroundColor: const Color(0xFFEEF2FF),
                        onPressed: () async {
                          final task = await repository.createGpsTestBooking();
                          if (!context.mounted) return;
                          if (task != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(tr('worker.tasks.test_job_tasknumber_assigned', {'taskNumber': task.taskNumber})),
                                backgroundColor: FixKaroDesignSystem.successGreen,
                              ),
                            );
                          } else {
                            final err = repository.lastGpsTestBookingError ?? 'Ensure backend is running.';
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(tr('worker.tasks.failed_to_create_test', {'err': err})),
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
                  Tab(text: tr('worker.tasks.available_availabletasks', {'availableTasks': availableTasks.length})),
                  Tab(text: tr('worker.tasks.upcoming_upcomingtasks', {'upcomingTasks': upcomingTasks.length})),
                  Tab(text: tr('worker.tasks.active_activetasks', {'activeTasks': activeTasks.length})),
                  Tab(text: tr('worker.tasks.completed_completedtasks', {'completedTasks': completedTasks.length})),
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
                    emptyTitle: tr('worker.tasks.no_available_jobs_in'),
                    emptySubtitle:
                        tr('worker.tasks.keep_your_status_online'),
                  ),
                  _buildTaskList(
                    context,
                    tasks: upcomingTasks,
                    category: TaskTabCategory.upcoming,
                    emptyTitle: tr('worker.tasks.no_scheduled_jobs'),
                    emptySubtitle:
                        tr('worker.tasks.upcoming_bookings_accepted_for'),
                  ),
                  _buildTaskList(
                    context,
                    tasks: activeTasks,
                    category: TaskTabCategory.active,
                    emptyTitle: tr('worker.tasks.no_active_service_in'),
                    emptySubtitle:
                        tr('worker.tasks.accept_a_job_from'),
                  ),
                  _buildTaskList(
                    context,
                    tasks: completedTasks,
                    category: TaskTabCategory.completed,
                    emptyTitle: tr('worker.tasks.no_completed_jobs_yet'),
                    emptySubtitle:
                        tr('worker.tasks.past_fulfilled_orders_with'),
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
      final empty = Center(
        child: SingleChildScrollView(child: Padding(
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
                label: Text(tr('worker.tasks.refresh_jobs')),
                onPressed: () {
                  WorkerRepository.instance.refreshTasksFromBackend();
                },
              ),
            ],
          ),
        )),
      );
      // "No jobs" only when the server said so
      return ValueListenableBuilder<({bool loading, bool failed, bool historyFailed})>(
        valueListenable: WorkerRepository.instance.tasksLoadNotifier,
        builder: (context, load, child) => load.loading
            ? const Center(child: CircularProgressIndicator())
            : load.failed || (category == TaskTabCategory.completed && load.historyFailed)
                ? LoadFailedView(onRetry: WorkerRepository.instance.refreshTasksFromBackend)
                : child!,
        child: empty,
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
        ctaLabel = tr('worker.tasks.review_accept_job');
        ctaIcon = Icons.check_circle_rounded;
        ctaColor = FixKaroDesignSystem.successGreen;
        isCtaPrimary = true;
        break;
      case WorkerTaskStatus.accepted:
        ctaLabel = tr('worker.tasks.start_navigation');
        ctaIcon = Icons.navigation_rounded;
        ctaColor = const Color(0xFF8B5CF6);
        isCtaPrimary = true;
        break;
      case WorkerTaskStatus.onTheWay:
        ctaLabel = tr('worker.tasks.i_have_arrived_verify');
        ctaIcon = Icons.location_on_rounded;
        ctaColor = const Color(0xFFEC4899);
        isCtaPrimary = true;
        break;
      case WorkerTaskStatus.inProgress:
        ctaLabel = tr('worker.dashboard.resume_service_checklist');
        ctaIcon = Icons.handyman_rounded;
        ctaColor = FixKaroDesignSystem.warningAmber;
        isCtaPrimary = true;
        break;
      case WorkerTaskStatus.completed:
        ctaLabel = tr('worker.tasks.view_receipt_details');
        ctaIcon = Icons.receipt_long_rounded;
        ctaColor = FixKaroDesignSystem.successGreen;
        isCtaPrimary = false;
        break;
      case WorkerTaskStatus.rejected:
        ctaLabel = tr('worker.tasks.view_cancellation_details');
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
                      Text(
                        tr('worker.common.estimatedearnings', {'estimatedEarnings': task.estimatedEarnings.toStringAsFixed(0)}),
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
                          tr('worker.tasks.expressbonuspaise', {'expressBonusPaise': (task.expressBonusPaise! / 100).toStringAsFixed(0)}),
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
                  [
                    if (task.distanceKm != null) tr('worker.tasks.distance_km', {'km': task.distanceKm!.toStringAsFixed(1)}),
                    if (task.etaMinutes != null) tr('worker.tasks.eta_minutes', {'minutes': task.etaMinutes}),
                  ].join(' · '),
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
                          ? tr('worker.tasks.full_address_after_accept', {'place': '${task.city}${task.pincode.isNotEmpty ? ' - ${task.pincode}' : ''}'})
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
