import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminMarketplaceCapacitySimulationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminMarketplaceCapacitySimulationView({super.key, required this.repository});

  @override
  State<AdminMarketplaceCapacitySimulationView> createState() => _AdminMarketplaceCapacitySimulationViewState();
}

class _AdminMarketplaceCapacitySimulationViewState extends State<AdminMarketplaceCapacitySimulationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchMarketplaceCapacitySimulationDashboard();
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final scenarios = (_data?['scenarios'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Marketplace Capacity & Launch Simulation Platform'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              color: Colors.blueGrey.shade900,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.model_training, color: Colors.cyanAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SIMULATIONS COUNT: ${_data?['simulationsCount']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Utilization Forecast: ${_data?['overallCapacityUtilizationForecastPercentage']}%', style: const TextStyle(color: Colors.white70)),
                        Text('Read-Only Data Isolation: ${_data?['readOnlyGuardConfirmed'] == true ? 'CONFIRMED' : 'ACTIVE'}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Capacity & Growth Projection Simulations', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: scenarios.length,
              itemBuilder: (context, index) {
                final sc = scenarios[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.show_chart, color: Colors.indigo),
                    title: Text(sc['scenarioName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('City: ${sc['targetCity']} | Vol Growth: +${sc['simulatedBookingVolumeGrowthPercentage']}%\nProj Revenue: ₹${((sc['projectedRevenueGrowthPaise'] ?? 0) / 100).toStringAsFixed(0)} | SLA: ${sc['projectedSlaFulfillmentPercentage']}%'),
                    trailing: Chip(label: Text(sc['status'] ?? 'SIMULATED_READONLY'), backgroundColor: Colors.blue.shade100),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
