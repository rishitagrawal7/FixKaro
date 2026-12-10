import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminLaunchCityCommandView extends StatefulWidget {
  final AdminRepository repository;
  const AdminLaunchCityCommandView({super.key, required this.repository});

  @override
  State<AdminLaunchCityCommandView> createState() => _AdminLaunchCityCommandViewState();
}

class _AdminLaunchCityCommandViewState extends State<AdminLaunchCityCommandView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchLaunchCityCommandDashboard();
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

    final cities = (_data?['cities'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Launch City Command Center'),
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
                    const Icon(Icons.location_city, color: Colors.amber, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('LAUNCHED CITIES: ${_data?['totalCitiesLaunched']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Cities In Pipeline: ${_data?['citiesInPipelineCount']}', style: const TextStyle(color: Colors.white70)),
                        Text('Supply Readiness: ${_data?['overallSupplyReadinessPercentage']}%', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('City Launch Readiness & Operational Control', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: cities.length,
              itemBuilder: (context, index) {
                final c = cities[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.map, color: Colors.indigo),
                    title: Text(c['cityName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Pincodes: ${c['pincodeCoverageCount']} | Workers: ${c['activeWorkerSupplyCount']}\nSLA Readiness: ${c['slaReadinessPercentage']}%'),
                    trailing: ElevatedButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('City Launch Authorized for ${c['cityName']}')));
                      },
                      child: const Text('Authorize Launch'),
                    ),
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
