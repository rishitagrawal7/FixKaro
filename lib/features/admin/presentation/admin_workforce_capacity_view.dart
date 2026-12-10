import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminWorkforceCapacityView extends StatefulWidget {
  const AdminWorkforceCapacityView({super.key});

  @override
  State<AdminWorkforceCapacityView> createState() => _AdminWorkforceCapacityViewState();
}

class _AdminWorkforceCapacityViewState extends State<AdminWorkforceCapacityView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _capacityOverview;

  @override
  void initState() {
    super.initState();
    _loadCapacityData();
  }

  Future<void> _loadCapacityData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchWorkforceCapacityOverview();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _capacityOverview = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load workforce capacity telemetry.';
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
            ElevatedButton(onPressed: _loadCapacityData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final summary = (_capacityOverview?['capacitySummary'] as Map<String, dynamic>?) ?? {};
    final forecast = (_capacityOverview?['demandForecast'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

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
                Text('Workforce Capacity Planning Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Real-time technician utilization, demand forecasting & capacity gap alerts', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Capacity Summary KPIs
        Row(
          children: [
            Expanded(child: _buildCapTile('TOTAL TECHNICIANS', '${summary['totalWorkers'] ?? 0}', Colors.white)),
            const SizedBox(width: 12),
            Expanded(child: _buildCapTile('AVAILABLE FOR JOB', '${summary['availableForJob'] ?? 0}', FixKaroDesignSystem.successGreen)),
            const SizedBox(width: 12),
            Expanded(child: _buildCapTile('BUSY ON JOB', '${summary['busyOnJob'] ?? 0}', const Color(0xFF60A5FA))),
            const SizedBox(width: 12),
            Expanded(child: _buildCapTile('CAPACITY UTILIZATION', '${summary['overallUtilizationPercent'] ?? 0}%', Colors.amber)),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Service Demand vs Technician Capacity Forecast', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        forecast.isEmpty
            ? const FixKaroEmptyState(title: 'Forecast Empty', description: 'No capacity forecast telemetry available.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: forecast.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final f = forecast[idx];
                  final cat = f['category']?.toString() ?? '';
                  final upcoming = f['upcomingBookings'] ?? 0;
                  final avail = f['availableTechnicians'] ?? 0;
                  final alert = f['alertLevel']?.toString() ?? 'HEALTHY';

                  Color alertColor = FixKaroDesignSystem.successGreen;
                  if (alert.contains('SHORTAGE')) alertColor = FixKaroDesignSystem.errorRose;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.people_outline_rounded, color: Colors.blue, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(cat, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 2),
                              Text('Upcoming Demand: $upcoming bookings • Available Technicians: $avail', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        FixKaroStatusBadge(label: alert, color: alertColor),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildCapTile(String title, String val, Color color) {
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
