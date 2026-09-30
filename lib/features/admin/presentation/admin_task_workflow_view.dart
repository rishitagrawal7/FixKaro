import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminTaskWorkflowView extends StatefulWidget {
  const AdminTaskWorkflowView({super.key});

  @override
  State<AdminTaskWorkflowView> createState() => _AdminTaskWorkflowViewState();
}

class _AdminTaskWorkflowViewState extends State<AdminTaskWorkflowView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _taskData;

  @override
  void initState() {
    super.initState();
    _loadTaskData();
  }

  Future<void> _loadTaskData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchAdminTasks();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _taskData = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load admin task telemetry.';
        });
      }
    }
  }

  Future<void> _updateTaskStatus(String id, String status) async {
    final success = await _repository.updateAdminTask(id, status: status);
    if (success) {
      _loadTaskData();
    }
  }

  Future<void> _openCreateTaskModal() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedPriority = 'HIGH';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create Admin Task'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Task Title', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedPriority,
                decoration: const InputDecoration(labelText: 'Priority', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'LOW', child: Text('LOW')),
                  DropdownMenuItem(value: 'MEDIUM', child: Text('MEDIUM')),
                  DropdownMenuItem(value: 'HIGH', child: Text('HIGH')),
                  DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL')),
                ],
                onChanged: (val) => setModalState(() => selectedPriority = val!),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              onPressed: () async {
                if (titleCtrl.text.isEmpty) return;
                final ok = await _repository.createAdminTask(
                  title: titleCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  priority: selectedPriority,
                );
                if (ctx.mounted && ok) {
                  Navigator.of(ctx).pop();
                  _loadTaskData();
                }
              },
              child: const Text('Create Task'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadTaskData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final summary = (_taskData?['summary'] as Map<String, dynamic>?) ?? {};
    final tasks = (_taskData?['tasks'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Admin Task & Workflow Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Unified internal work-management, task timelines & entity-linked operational dispatch', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.add_task_rounded, size: 18),
              label: const Text('New Admin Task'),
              onPressed: _openCreateTaskModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Summary Cards
        Row(
          children: [
            Expanded(child: _buildTile('OPEN TASKS', '${summary['open'] ?? 0}', const Color(0xFF60A5FA))),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('OVERDUE', '${summary['overdue'] ?? 0}', FixKaroDesignSystem.errorRose)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('DUE TODAY', '${summary['dueToday'] ?? 0}', Colors.amber)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('HIGH PRIORITY', '${summary['highPriority'] ?? 0}', Colors.purpleAccent)),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Internal Operations Tasks', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        tasks.isEmpty
            ? const FixKaroEmptyState(title: 'Tasks Empty', description: 'No admin tasks created.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: tasks.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final t = tasks[idx];
                  final title = t['title']?.toString() ?? '';
                  final desc = t['description']?.toString() ?? '';
                  final priority = t['priority']?.toString() ?? 'MEDIUM';
                  final status = t['status']?.toString() ?? 'TODO';
                  final isOver = t['isOverdue'] == true;

                  Color prioColor = Colors.amber;
                  if (priority == 'HIGH' || priority == 'CRITICAL') prioColor = FixKaroDesignSystem.errorRose;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: isOver ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.5) : const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_box_outline_blank_rounded, color: prioColor, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: priority, color: prioColor),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: status, color: const Color(0xFF60A5FA)),
                                  if (isOver) ...[
                                    const SizedBox(width: 8),
                                    const FixKaroStatusBadge(label: 'OVERDUE', color: FixKaroDesignSystem.errorRose),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(desc, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        if (status != 'DONE')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                            onPressed: () => _updateTaskStatus(t['id']?.toString() ?? '', 'DONE'),
                            child: const Text('Complete'),
                          ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildTile(String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(val, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
