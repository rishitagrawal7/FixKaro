import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminBusinessForecastingView extends StatefulWidget {
  const AdminBusinessForecastingView({super.key});

  @override
  State<AdminBusinessForecastingView> createState() => _AdminBusinessForecastingViewState();
}

class _AdminBusinessForecastingViewState extends State<AdminBusinessForecastingView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _forecastingData;
  Map<String, dynamic>? _simulationResult;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchForecastingOverview();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _forecastingData = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load business forecasting models.';
        });
      }
    }
  }

  Future<void> _runSimulation(String scenario, num growthPct) async {
    final res = await _repository.simulateForecastingScenario(
      scenarioType: scenario,
      demandGrowthPercent: growthPct,
    );
    if (mounted && res != null) {
      setState(() {
        _simulationResult = res;
      });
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
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final summary = (_forecastingData?['summary'] as Map<String, dynamic>?) ?? {};
    final historyVsForecast = (_forecastingData?['historicalVsForecast'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();
    final capacityGaps = (_forecastingData?['capacityGapDetection'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Business Forecasting & Planning Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            SizedBox(height: 4),
            Text('Predictive demand & revenue modeling, workforce capacity gap detection & scenario planning', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
          ],
        ),
        const SizedBox(height: 24),

        // Forecast Summary Cards
        Row(
          children: [
            Expanded(child: _buildTile('PROJECTED BOOKINGS', '${summary['nextMonthForecastBookings'] ?? 0}', const Color(0xFF60A5FA))),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('PROJECTED REVENUE', '₹${summary['nextMonthForecastRevenueRupees'] ?? 0}', FixKaroDesignSystem.successGreen)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('EXPECTED GROWTH', '${summary['expectedGrowthRatePercent'] ?? 0}%', Colors.amber)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('MODEL CONFIDENCE', '${summary['confidenceIndicator'] ?? "HIGH"}', Colors.purpleAccent)),
          ],
        ),
        const SizedBox(height: 24),

        // Scenario Simulation Actions
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(10)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Planning Scenarios Simulation', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Row(
                children: [
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                    onPressed: () => _runSimulation('EXPECTED_DEMAND', 8.5),
                    child: const Text('Expected Demand (+8.5%)'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                    onPressed: () => _runSimulation('HIGH_DEMAND', 20.0),
                    child: const Text('High Demand Surge (+20%)'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, foregroundColor: Colors.black),
                    onPressed: () => _runSimulation('LOW_DEMAND', -5.0),
                    child: const Text('Low Demand (-5%)'),
                  ),
                ],
              ),
              if (_simulationResult != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Text('Scenario: ${_simulationResult!['scenarioType']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      Text('Simulated Bookings: ${_simulationResult!['simulatedBookings']}', style: const TextStyle(color: Color(0xFF60A5FA))),
                      Text('Simulated Revenue: ₹${_simulationResult!['simulatedRevenueRupees']}', style: const TextStyle(color: FixKaroDesignSystem.successGreen)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Historical vs Forecast Table
        const Text('Historical vs Forecast Comparison', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: historyVsForecast.length,
          separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
          itemBuilder: (ctx, idx) {
            final row = historyVsForecast[idx];
            final period = row['period']?.toString() ?? '';
            final actB = row['actualBookings'] != null ? '${row['actualBookings']}' : 'N/A';
            final fcB = '${row['forecastBookings']}';
            final actR = row['actualRevenueRupees'] != null ? '₹${row['actualRevenueRupees']}' : 'N/A';
            final fcR = '₹${row['forecastRevenueRupees']}';

            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFF111827), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF1F2937))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(period, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  Text('Actual Bookings: $actB | Forecast: $fcB', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                  Text('Actual Rev: $actR | Forecast: $fcR', style: const TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 12)),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 24),

        // Capacity Gap Detection
        const Text('Capacity Deficit Risk Indicators', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: capacityGaps.length,
          separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
          itemBuilder: (ctx, idx) {
            final gap = capacityGaps[idx];
            final city = gap['city']?.toString() ?? '';
            final cat = gap['serviceCategory']?.toString() ?? '';
            final def = gap['capacityDeficit'] ?? 0;
            final risk = gap['riskLevel']?.toString() ?? '';

            Color riskColor = def < 0 ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen;

            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFF111827), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF1F2937))),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: riskColor, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$city — $cat', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                        Text('Forecast Demand: ${gap['forecastDemand']} | Available Workers: ${gap['availableWorkers']}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                      ],
                    ),
                  ),
                  FixKaroStatusBadge(label: risk, color: riskColor),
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
