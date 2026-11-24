import 'package:flutter/material.dart';
import 'admin_workers_view.dart';
import 'admin_kyc_review_view.dart';
import 'admin_worker_training_view.dart';
import 'admin_attendance_view.dart';
import 'admin_worker_earnings_incentive_view.dart';
import 'admin_workers_360_view.dart';
import '../data/admin_repository.dart';

/// Workers Hub â€” tabbed consolidation of workforce modules.
/// Tabs: Profiles Â· KYC Review Â· Training Â· Shifts & Attendance Â· Incentives
class AdminWorkersHubView extends StatefulWidget {
  const AdminWorkersHubView({super.key});

  @override
  State<AdminWorkersHubView> createState() => _AdminWorkersHubViewState();
}

class _AdminWorkersHubViewState extends State<AdminWorkersHubView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<String> _tabs = [
    'Profiles',
    'KYC Review',
    'Training',
    'Shifts & Attendance',
    'Incentives',
    'Worker 360',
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
          // Hub header
          Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              border: Border(
                bottom: BorderSide(color: Color(0xFF334155), width: 1),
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
                        color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.engineering_rounded,
                        color: Color(0xFF0EA5E9),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Workers Hub',
                      style: TextStyle(
                        color: Color(0xFFF1F5F9),
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: const Color(0xFF0EA5E9),
                  unselectedLabelColor: const Color(0xFF94A3B8),
                  indicatorColor: const Color(0xFF0EA5E9),
                  indicatorWeight: 2,
                  labelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: _tabs.map((t) => Tab(text: t)).toList(),
                ),
              ],
            ),
          ),
          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                const AdminWorkersView(),
                const AdminKycReviewView(),
                const AdminWorkerTrainingView(),
                const AdminAttendanceView(),
                AdminWorkerEarningsIncentiveView(
                  repository: AdminRepository.instance,
                ),
                const AdminWorkers360View(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

