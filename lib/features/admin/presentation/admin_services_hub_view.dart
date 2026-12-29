import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import 'admin_services_catalog_view.dart';
import 'admin_pricing_unit_economics_view.dart';

/// Services Hub — tabbed view for catalog and pricing.
/// OPS role: read-only (no create/edit/delete buttons inside child views).
/// Tabs: Service Catalog · Pricing & Unit Economics
class AdminServicesHubView extends StatefulWidget {
  /// When true, child views should hide mutation controls (OPS role).
  final bool isReadOnly;

  const AdminServicesHubView({super.key, this.isReadOnly = false});

  @override
  State<AdminServicesHubView> createState() => _AdminServicesHubViewState();
}

class _AdminServicesHubViewState extends State<AdminServicesHubView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<String> _tabs = [
    'Service Catalog',
    'Pricing & Unit Economics',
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
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.category_rounded,
                        color: Color(0xFF10B981),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Services Hub',
                          style: TextStyle(
                            color: Color(0xFFF1F5F9),
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (widget.isReadOnly)
                          const Text(
                            'Read-only access',
                            style: TextStyle(
                              color: Color(0xFFF59E0B),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AdminSectionTabs(TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: const Color(0xFF10B981),
                  unselectedLabelColor: const Color(0xFF94A3B8),
                  indicatorColor: const Color(0xFF10B981),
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
                AdminServicesCatalogView(),
                AdminPricingUnitEconomicsView(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
