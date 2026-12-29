import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import 'admin_platform_controls_tab.dart';
import 'admin_platform_settings_view.dart';
import 'admin_refund_policy_view.dart';
import 'admin_governance_view.dart';

/// Settings Hub â€” tabbed view for platform config and refund policy.
/// OPS role must NOT reach this hub at all (blocked in admin_shell.dart).
/// Tabs: Controls Â· Platform Config Â· Refund & Cancellation Policy
class AdminSettingsHubView extends StatefulWidget {
  const AdminSettingsHubView({super.key});

  @override
  State<AdminSettingsHubView> createState() => _AdminSettingsHubViewState();
}

class _AdminSettingsHubViewState extends State<AdminSettingsHubView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<String> _tabs = [
    'Controls',
    'Platform Config',
    'Refund & Cancellation Policy',
    'Governance & Security',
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
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.tune_rounded,
                        color: Color(0xFFF59E0B),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Settings Hub',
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
                AdminSectionTabs(TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: const Color(0xFFF59E0B),
                  unselectedLabelColor: const Color(0xFF94A3B8),
                  indicatorColor: const Color(0xFFF59E0B),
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
                )),
              ],
            ),
          ),
          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(),
              children: const [
                AdminPlatformControlsTab(),
                AdminPlatformSettingsView(),
                AdminRefundPolicyView(),
                AdminGovernanceView(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

