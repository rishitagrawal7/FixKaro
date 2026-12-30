import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import 'admin_approval_engine_view.dart';
import 'admin_task_workflow_view.dart';
import 'admin_operations_queue_view.dart';
import 'unsaved_tool_gate.dart';

/// Consolidated Operations Hub for Tasks & Approvals.
/// Unifies Approval Engine, Task Workflows, and Operations Queue into a tabbed console.
class AdminTasksApprovalsView extends StatefulWidget {
  const AdminTasksApprovalsView({super.key});

  @override
  State<AdminTasksApprovalsView> createState() => _AdminTasksApprovalsViewState();
}

class _AdminTasksApprovalsViewState extends State<AdminTasksApprovalsView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<String> _tabs = [
    'Approval Engine',
    'Task Workflows',
    'Operations Queue',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hub Header
          Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              border: Border(
                bottom: BorderSide(
                  color: Color(0xFF334155),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (MediaQuery.sizeOf(context).height >= 740) ...[
                Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.fact_check_rounded,
                        color: Color(0xFF3B82F6),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tasks & Approvals',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Multi-level approvals, task execution pipelines, and unassigned operations queues',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ],
                // Tabs Bar
                AdminSectionTabs(TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  indicatorColor: const Color(0xFF2563EB),
                  indicatorWeight: 3,
                  labelColor: Colors.white,
                  unselectedLabelColor: const Color(0xFF94A3B8),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                  tabs: const [
                    Tab(
                      child: Row(
                        children: [
                          Icon(Icons.rule_folder_rounded, size: 16),
                          SizedBox(width: 8),
                          Text('Approval Engine'),
                        ],
                      ),
                    ),
                    Tab(
                      child: Row(
                        children: [
                          Icon(Icons.playlist_play_rounded, size: 16),
                          SizedBox(width: 8),
                          Text('Task Workflows'),
                        ],
                      ),
                    ),
                    Tab(
                      child: Row(
                        children: [
                          Icon(Icons.queue_rounded, size: 16),
                          SizedBox(width: 8),
                          Text('Operations Queue'),
                        ],
                      ),
                    ),
                  ],
                )),
              ],
            ),
          ),

          // Hub Tab Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                AdminApprovalEngineView(),
                UnsavedToolGate(child: AdminTaskWorkflowView()),
                AdminOperationsQueueView(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
