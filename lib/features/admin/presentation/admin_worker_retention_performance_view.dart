import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminWorkerRetentionPerformanceView extends StatefulWidget {
  final AdminRepository repository;
  const AdminWorkerRetentionPerformanceView({super.key, required this.repository});

  @override
  State<AdminWorkerRetentionPerformanceView> createState() => _AdminWorkerRetentionPerformanceViewState();
}

class _AdminWorkerRetentionPerformanceViewState extends State<AdminWorkerRetentionPerformanceView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchWorkerRetentionPerformanceDashboard();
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

    final workers = (_data?['workers'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker Retention & Performance Intelligence Platform'),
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
                    const Icon(Icons.engineering, color: Colors.amber, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('WORKER POOL SIZE: ${_data?['activeWorkerPoolSize']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Avg Health Score: ${_data?['avgWorkerHealthScore']}/100', style: const TextStyle(color: Colors.white70)),
                        Text('High Attrition Risk: ${_data?['highRiskAttritionCount']}', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Worker Health & Retention Intelligence', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: workers.length,
              itemBuilder: (context, index) {
                final w = workers[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${w['healthScore']}')),
                    title: Text('${w['workerName']} (${w['category']})'),
                    subtitle: Text('Earnings: ₹${((w['monthlyEarningsPaise'] ?? 0) / 100).toStringAsFixed(0)} | Quality: ${w['completionQualityRate']}%\nRecommendation: ${w['retentionRecommendation']}'),
                    trailing: Chip(label: Text(w['retentionRiskLevel'] ?? 'LOW_RISK'), backgroundColor: Colors.green.shade100),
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
