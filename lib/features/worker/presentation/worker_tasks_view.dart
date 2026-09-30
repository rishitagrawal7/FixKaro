import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../domain/worker_task_model.dart';
import 'worker_task_details_screen.dart';

class WorkerTasksView extends StatefulWidget {
  const WorkerTasksView({super.key});

  @override
  State<WorkerTasksView> createState() => _WorkerTasksViewState();
}

class _WorkerTasksViewState extends State<WorkerTasksView> {
  final TextEditingController _searchController = TextEditingController();
  WorkerTaskStatus? _selectedStatusFilter;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WorkerRepository.instance.refreshTasksFromBackend();
  }


  @override
  void dispose() {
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
          final matchesStatus = _selectedStatusFilter == null ||
              task.status == _selectedStatusFilter;

          final matchesQuery = query.isEmpty ||
              task.title.toLowerCase().contains(query) ||
              task.taskNumber.toLowerCase().contains(query) ||
              task.clientName.toLowerCase().contains(query) ||
              task.address.toLowerCase().contains(query) ||
              task.category.toLowerCase().contains(query);

          return matchesStatus && matchesQuery;
        }).toList();

        return Column(
          children: [
            // Top Search & Filter Bar
            Container(
              color: FixKaroDesignSystem.cardSurface,
              padding: const EdgeInsets.fromLTRB(
                FixKaroDesignSystem.spacingMd,
                FixKaroDesignSystem.spacingSm,
                FixKaroDesignSystem.spacingMd,
                FixKaroDesignSystem.spacingSm,
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Search tasks by ID, client, location...',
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
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Filter Chips Carousel
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip(
                          label: 'All (${allTasks.length})',
                          isSelected: _selectedStatusFilter == null,
                          onSelected: () =>
                              setState(() => _selectedStatusFilter = null),
                        ),
                        const SizedBox(width: 8),
                        ...WorkerTaskStatus.values.map(
                          (status) {
                            final count =
                                allTasks.where((t) => t.status == status).length;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _buildFilterChip(
                                label: '${status.label} ($count)',
                                isSelected: _selectedStatusFilter == status,
                                color: status.color,
                                onSelected: () => setState(
                                  () => _selectedStatusFilter =
                                      _selectedStatusFilter == status ? null : status,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Task List View with Pull-to-Refresh
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await repository.refreshTasksFromBackend();
                },
                child: filteredTasks.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: MediaQuery.of(context).size.height * 0.45,
                            child: Center(
                              child: FixKaroEmptyState(
                                title: 'No jobs available yet',
                                description: _searchQuery.isNotEmpty ||
                                        _selectedStatusFilter != null
                                    ? 'No service orders match your active search or filter.'
                                    : 'Check back later or go online to receive new work.',
                                action: _searchQuery.isNotEmpty ||
                                        _selectedStatusFilter != null
                                    ? OutlinedButton(
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() {
                                            _searchQuery = '';
                                            _selectedStatusFilter = null;
                                          });
                                        },
                                        child: const Text('Reset Filters'),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                        itemCount: filteredTasks.length,
                        itemBuilder: (context, index) {
                          final task = filteredTasks[index];
                          return _buildTaskCard(context, task);
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onSelected,
    Color? color,
  }) {
    final activeColor = color ?? FixKaroTheme.softFawn;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: activeColor.withValues(alpha: 0.2),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? activeColor : FixKaroTheme.mutedText,
      ),
      side: BorderSide(
        color: isSelected ? activeColor : FixKaroDesignSystem.cardBorder,
      ),
      onSelected: (_) => onSelected(),
    );
  }

  Widget _buildTaskCard(BuildContext context, WorkerTask task) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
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
              // Card Top Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      FixKaroStatusBadge(
                        label: task.status.label,
                        color: task.status.color,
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
              const SizedBox(height: 10),

              // Title & Category
              Text(
                task.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                task.category,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: FixKaroTheme.softFawn,
                ),
              ),
              const SizedBox(height: 8),

              // Client & Location Row
              Row(
                children: [
                  const Icon(Icons.person_outline, size: 15, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 4),
                  Text(
                    task.clientName,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 16),
                  const Icon(Icons.access_time_rounded, size: 15, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 4),
                  Text(
                    task.timeSlot,
                    style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 15, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${task.address}, ${task.city} - ${task.pincode}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Footer CTA
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (task.priority == TaskPriority.high)
                    Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, size: 14, color: task.priority.color),
                        const SizedBox(width: 4),
                        Text(
                          'Urgent Service',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: task.priority.color,
                          ),
                        ),
                      ],
                    )
                  else
                    const SizedBox.shrink(),
                  Row(
                    children: [
                      Text(
                        'View Details',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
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
