import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerDemandHeatmapScreen extends StatefulWidget {
  const WorkerDemandHeatmapScreen({super.key});

  @override
  State<WorkerDemandHeatmapScreen> createState() => _WorkerDemandHeatmapScreenState();
}

class _WorkerDemandHeatmapScreenState extends State<WorkerDemandHeatmapScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _heatmapData;
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _loadHeatmap();
  }

  Future<void> _loadHeatmap() async {
    setState(() => _isLoading = true);
    try {
      final data = await _repository.fetchDemandHeatmap();
      if (mounted) {
        setState(() {
          _heatmapData = data;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hotspots = (_heatmapData?['hotspots'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
    final totalOpportunities = _heatmapData?['totalActiveOpportunities'] ?? 0;
    final peakZone = _heatmapData?['peakOpportunityZone'] ?? 'City Central';
    final city = _heatmapData?['city'] ?? 'Operating Region';

    final filteredHotspots = hotspots.where((h) {
      if (_selectedCategory == 'All') return true;
      return (h['primaryCategory'] as String? ?? '').contains(_selectedCategory);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Demand Heatmap & Hotspots'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadHeatmap,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadHeatmap,
              color: FixKaroDesignSystem.successGreen,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Live Summary Hero Card
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: FixKaroDesignSystem.warningAmber,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.local_fire_department_rounded, size: 14, color: Colors.black),
                                        SizedBox(width: 4),
                                        Text('LIVE DEMAND', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black)),
                                      ],
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(city, style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                '$totalOpportunities Active Opportunities',
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Peak surge zone: $peakZone',
                                style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Service Category Chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildCategoryChip('All'),
                              const SizedBox(width: 8),
                              _buildCategoryChip('Appliance'),
                              const SizedBox(width: 8),
                              _buildCategoryChip('Electrical'),
                              const SizedBox(width: 8),
                              _buildCategoryChip('Plumbing'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Hotspots List
                        if (filteredHotspots.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: FixKaroEmptyState(
                              title: 'No high-demand hotspots found',
                              description: 'Demand is evenly distributed across your service areas right now. Check back during peak hours.',
                            ),
                          )
                        else
                          ...filteredHotspots.map(_buildHotspotCard),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildCategoryChip(String title) {
    final isSelected = _selectedCategory == title;
    return ChoiceChip(
      label: Text(title),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedCategory = title),
      selectedColor: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
      labelStyle: TextStyle(
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
      ),
    );
  }

  Widget _buildHotspotCard(Map<String, dynamic> item) {
    final zoneName = item['zoneName'] as String? ?? 'Cluster Zone';
    final category = item['primaryCategory'] as String? ?? 'General Services';
    final demandLevel = item['demandLevel'] as String? ?? 'MODERATE';
    final opportunityScore = item['opportunityScore'] as num? ?? 75;
    final multiplier = (item['demandMultiplier'] as num? ?? 1.0).toDouble();
    final activeBookings = item['activeBookingsCount'] as num? ?? 0;
    final earningRange = item['expectedHourlyEarningsRupees'] as String? ?? '₹500 - ₹900';
    final timeSlots = (item['recommendedTimeSlots'] as List<dynamic>?)?.cast<String>() ?? [];

    Color badgeColor;
    if (demandLevel == 'VERY_HIGH') {
      badgeColor = FixKaroDesignSystem.errorRose;
    } else if (demandLevel == 'HIGH') {
      badgeColor = FixKaroDesignSystem.warningAmber;
    } else {
      badgeColor = const Color(0xFF2563EB);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    zoneName,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    demandLevel.replaceAll('_', ' '),
                    style: TextStyle(color: badgeColor, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(category, style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Opportunity Score', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                    const SizedBox(height: 2),
                    Text('$opportunityScore / 100', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Surge Multiplier', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                    const SizedBox(height: 2),
                    Text('${multiplier.toStringAsFixed(2)}x', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Active Orders', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                    const SizedBox(height: 2),
                    Text('$activeBookings jobs', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.softSand,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.currency_rupee_rounded, size: 16, color: FixKaroDesignSystem.successGreen),
                  const SizedBox(width: 6),
                  Text('Est. Earnings: $earningRange/hr', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  if (timeSlots.isNotEmpty) ...[
                    const Icon(Icons.schedule_rounded, size: 14, color: FixKaroTheme.mutedText),
                    const SizedBox(width: 4),
                    Text(timeSlots.first, style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                  ]
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
