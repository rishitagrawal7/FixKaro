import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminWorkerSupplyAcquisitionView extends StatefulWidget {
  final AdminRepository repository;
  const AdminWorkerSupplyAcquisitionView({super.key, required this.repository});

  @override
  State<AdminWorkerSupplyAcquisitionView> createState() => _AdminWorkerSupplyAcquisitionViewState();
}

class _AdminWorkerSupplyAcquisitionViewState extends State<AdminWorkerSupplyAcquisitionView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final dashboard = await widget.repository.fetchWorkerSupplyAcquisitionDashboard();
    if (mounted) {
      setState(() {
        _data = dashboard;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final gaps = (_data?['gaps'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker Supply Acquisition & Marketplace Expansion'),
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
                    const Icon(Icons.group_add, color: Colors.amber, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('WORKER SUPPLY GAP: ${_data?['totalWorkerSupplyGap']} Workers', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Blended WAC: ₹${((_data?['blendedWacPaise'] ?? 0) / 100).toStringAsFixed(0)}', style: const TextStyle(color: Colors.white70)),
                        Text('Active Campaigns: ${_data?['activeRecruitmentCampaignsCount']}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('City & Category Supply Gap Analysis', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: gaps.length,
              itemBuilder: (context, index) {
                final gap = gaps[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.work_history, color: Colors.indigo),
                    title: Text('${gap['city']} - ${gap['category']}'),
                    subtitle: Text('Required: ${gap['requiredWorkersCount']} | Active: ${gap['activeWorkersCount']} | Gap: ${gap['supplyGapCount']}\nChannel: ${gap['acquisitionChannel']} | WAC: ₹${((gap['wacPaise'] ?? 0) / 100).toStringAsFixed(0)}'),
                    trailing: Chip(label: Text(gap['recruitmentStatus'] ?? 'URGENT_HIRING'), backgroundColor: Colors.amber.shade100),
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
