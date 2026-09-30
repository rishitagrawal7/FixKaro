import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminDemandSupplyView extends StatefulWidget {
  const AdminDemandSupplyView({super.key});

  @override
  State<AdminDemandSupplyView> createState() => _AdminDemandSupplyViewState();
}

class _AdminDemandSupplyViewState extends State<AdminDemandSupplyView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _intelligence;
  String _selectedCity = 'ALL';
  String _selectedCategory = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final data = await _repository.fetchMarketplaceIntelligence(
      city: _selectedCity == 'ALL' ? null : _selectedCity,
      serviceCategory: _selectedCategory == 'ALL' ? null : _selectedCategory,
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _intelligence = data;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(backgroundColor: Color(0xFF0F172A), body: Center(child: CircularProgressIndicator()));

    final kpis = _intelligence?['kpis'] as Map?;
    final heatmaps = (_intelligence?['heatmaps'] as List?)?.map((e) => e as Map<String, dynamic>).toList() ?? [];
    final opportunities = (_intelligence?['actionableOpportunities'] as List?)?.map((e) => e as Map<String, dynamic>).toList() ?? [];

    final totalDemand = kpis?['totalDemandCount'] ?? 0;
    final totalWorkers = kpis?['totalAvailableWorkers'] ?? 0;
    final ratio = kpis?['overallDemandSupplyRatio'] ?? 1.0;
    final unmet = kpis?['totalUnmetDemand'] ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Demand & Supply Intelligence Center', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('Capacity gaps, peak period heatmaps, unmet demand & actionable recruitment opportunities.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Refresh Intelligence'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // KPIs
            Row(
              children: [
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$totalDemand', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Total Service Demand', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$totalWorkers', style: const TextStyle(color: Color(0xFF10B981), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Available Worker Supply', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('${ratio.toStringAsFixed(1)}:1', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Demand / Supply Ratio', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$unmet', style: TextStyle(color: unmet > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Unmet Demand Gaps', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // City & Category Filters
            Row(
              children: [
                DropdownButton<String>(
                  value: _selectedCity,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'Mumbai', 'Delhi', 'Bengaluru'].map((e) => DropdownMenuItem(value: e, child: Text('City: $e'))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedCity = val);
                      _loadData();
                    }
                  },
                ),
                const SizedBox(width: 16),
                DropdownButton<String>(
                  value: _selectedCategory,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'AC Repair', 'Electrical', 'Plumbing'].map((e) => DropdownMenuItem(value: e, child: Text('Category: $e'))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedCategory = val);
                      _loadData();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                children: [
                  const Text('Capacity Deficits & Heatmaps', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  ...heatmaps.map((hm) {
                    final city = hm['city']?.toString() ?? 'City';
                    final pin = hm['pincode']?.toString() ?? '';
                    final cat = hm['serviceCategory'] ?? hm['serviceName'] ?? 'Category';
                    final dem = hm['demandCount'] ?? 0;
                    final sup = hm['availableWorkers'] ?? 0;
                    final gap = hm['capacityGap'] ?? (dem - sup);
                    final peak = hm['peakPeriodLabel'] ?? 'Peak Hours';
                    final status = hm['status']?.toString() ?? 'DEFICIT';

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: FixKaroSectionCard(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            const Icon(Icons.map_rounded, color: Color(0xFFEF4444), size: 28),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('$city ($pin) — $cat', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                  const SizedBox(height: 4),
                                  Text('Demand: $dem jobs • Available Workers: $sup • Capacity Gap: $gap', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                                  const SizedBox(height: 2),
                                  Text('Peak Period: $peak', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 11, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: const Color(0xFFEF4444).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                              child: Text(status, style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 11)),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  const Text('Actionable Supply Expansion Opportunities', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  ...opportunities.map((opp) {
                    final title = opp['title']?.toString() ?? 'Opportunity';
                    final desc = opp['description']?.toString() ?? '';
                    final prio = opp['priority']?.toString() ?? 'HIGH';

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: FixKaroSectionCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const Icon(Icons.lightbulb_rounded, color: Color(0xFFF59E0B), size: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                  Text(desc, style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(color: const Color(0xFF3B82F6).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                              child: Text(prio, style: const TextStyle(color: Color(0xFF3B82F6), fontWeight: FontWeight.bold, fontSize: 11)),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
