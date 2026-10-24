import 'package:flutter/material.dart';
import 'admin_disputes_incidents_view.dart';
import 'admin_sla_escalation_view.dart';

/// Consolidated Operations Hub for Issues & Escalations.
/// Unifies Disputes & Incidents Management and SLA Escalation tracking into a tabbed console.
class AdminIssuesEscalationsView extends StatefulWidget {
  const AdminIssuesEscalationsView({super.key});

  @override
  State<AdminIssuesEscalationsView> createState() => _AdminIssuesEscalationsViewState();
}

class _AdminIssuesEscalationsViewState extends State<AdminIssuesEscalationsView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<String> _tabs = [
    'Disputes & Incidents',
    'SLA Escalations',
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
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.report_problem_rounded,
                        color: Color(0xFFEF4444),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Issues & Escalations',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Dispute resolution, safety incidents, and real-time SLA breach escalations',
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
                // Tabs Bar
                TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  indicatorColor: const Color(0xFFEF4444),
                  indicatorWeight: 3,
                  labelColor: Colors.white,
                  unselectedLabelColor: const Color(0xFF94A3B8),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                  tabs: const [
                    Tab(
                      child: Row(
                        children: [
                          Icon(Icons.gavel_rounded, size: 16),
                          SizedBox(width: 8),
                          Text('Disputes & Incidents'),
                        ],
                      ),
                    ),
                    Tab(
                      child: Row(
                        children: [
                          Icon(Icons.timer_outlined, size: 16),
                          SizedBox(width: 8),
                          Text('SLA Escalations'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Hub Tab Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                AdminDisputesIncidentsView(),
                AdminSlaEscalationView(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
