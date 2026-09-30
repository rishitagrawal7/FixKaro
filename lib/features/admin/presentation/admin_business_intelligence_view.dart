import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminBusinessIntelligenceView extends StatefulWidget {
  const AdminBusinessIntelligenceView({super.key});

  @override
  State<AdminBusinessIntelligenceView> createState() => _AdminBusinessIntelligenceViewState();
}

class _AdminBusinessIntelligenceViewState extends State<AdminBusinessIntelligenceView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _biOverview;

  @override
  void initState() {
    super.initState();
    _loadBiData();
  }

  Future<void> _loadBiData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchBusinessIntelligenceOverview();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _biOverview = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load business intelligence data.';
        });
      }
    }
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
            ElevatedButton(onPressed: _loadBiData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final kpis = (_biOverview?['kpis'] as Map<String, dynamic>?) ?? {};
    final funnel = (_biOverview?['conversionFunnel'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();
    final margins = (_biOverview?['serviceMargins'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Advanced Business Intelligence Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Executive financial metrics, conversion funnel drop-offs & unit margins', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),

        // KPI Row 1
        Row(
          children: [
            Expanded(child: _buildBiTile('GROSS BOOKING VALUE (GMV)', '₹${kpis['gmvRupees'] ?? 0}', FixKaroDesignSystem.successGreen)),
            const SizedBox(width: 12),
            Expanded(child: _buildBiTile('NET REVENUE', '₹${kpis['netRevenueRupees'] ?? 0}', const Color(0xFF60A5FA))),
            const SizedBox(width: 12),
            Expanded(child: _buildBiTile('PLATFORM MARGIN', '${kpis['platformMarginPercent'] ?? 0}%', Colors.amber)),
            const SizedBox(width: 12),
            Expanded(child: _buildBiTile('REPEAT RATE', '${kpis['repeatCustomerRatePercent'] ?? 0}%', Colors.purpleAccent)),
          ],
        ),
        const SizedBox(height: 24),

        // Conversion Funnel Section
        const Text('Booking Lifecycle Conversion Funnel', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        funnel.isEmpty
            ? const FixKaroEmptyState(title: 'Funnel Empty', description: 'No booking lifecycle telemetry.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: funnel.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
                itemBuilder: (ctx, idx) {
                  final f = funnel[idx];
                  final stage = f['stage']?.toString() ?? '';
                  final count = f['count'] ?? 0;
                  final pct = f['conversionPercent'] ?? 0;

                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        Text('Step ${idx + 1}', style: const TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold, fontSize: 12)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(stage, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        Text('$count bookings', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                        const SizedBox(width: 16),
                        FixKaroStatusBadge(label: '$pct%', color: idx == 0 ? FixKaroDesignSystem.successGreen : const Color(0xFF60A5FA)),
                      ],
                    ),
                  );
                },
              ),
        const SizedBox(height: 24),

        // Profitability Table Section
        const Text('Service Profitability & Platform Contribution', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        margins.isEmpty
            ? const FixKaroEmptyState(title: 'Margins Empty', description: 'No service margin telemetry.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: margins.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
                itemBuilder: (ctx, idx) {
                  final m = margins[idx];
                  final sName = m['serviceName']?.toString() ?? '';
                  final gmv = m['gmv'] ?? 0;
                  final payout = m['payout'] ?? 0;
                  final platform = m['netPlatformRevenue'] ?? 0;

                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.analytics_rounded, color: Colors.blue, size: 20),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(sName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                              const SizedBox(height: 2),
                              Text('GMV: ₹$gmv • Technician Payout: ₹$payout', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        Text('Net Platform: ₹$platform', style: const TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold, fontSize: 13)),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildBiTile(String title, String val, Color color) {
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
