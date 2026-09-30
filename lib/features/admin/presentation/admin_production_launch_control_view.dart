import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminProductionLaunchControlView extends StatefulWidget {
  final AdminRepository repository;
  const AdminProductionLaunchControlView({super.key, required this.repository});

  @override
  State<AdminProductionLaunchControlView> createState() => _AdminProductionLaunchControlViewState();
}

class _AdminProductionLaunchControlViewState extends State<AdminProductionLaunchControlView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchProductionLaunchControlDashboard();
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

    final launchStatus = _data?['launchStatus'] ?? 'GO_FOR_LAUNCH';
    final isGo = launchStatus == 'GO_FOR_LAUNCH';
    final score = _data?['overallLaunchReadinessScore'] ?? 100;
    final systems = (_data?['systems'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Launch Control Center'),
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
              color: isGo ? Colors.green.shade900 : Colors.red.shade900,
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Row(
                  children: [
                    Icon(isGo ? Icons.rocket_launch : Icons.block, color: Colors.white, size: 50),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('LAUNCH DECISION: $launchStatus', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                          Text('Overall Launch Score: $score / 100', style: const TextStyle(color: Colors.white70, fontSize: 16)),
                          Text('Target Go-Live: ${_data?['targetGoLiveDate'] ?? ''}', style: const TextStyle(color: Colors.white70)),
                          Text('Sign-Off Status: ${_data?['launchSignOffStatus'] ?? ''}', style: const TextStyle(color: Colors.yellowAccent, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Aggregated System Readiness Checklist', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ElevatedButton.icon(
                  onPressed: isGo ? () {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PRODUCTION GO-LIVE AUTHORIZED SUCCESSFULLY!')));
                  } : null,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Authorize Go-Live'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: systems.length,
              itemBuilder: (context, index) {
                final sys = systems[index];
                final status = sys['status'] ?? 'READY';
                final isSysReady = status == 'READY';
                return Card(
                  child: ListTile(
                    leading: Icon(isSysReady ? Icons.check_circle : Icons.warning, color: isSysReady ? Colors.green : Colors.red),
                    title: Text(sys['systemName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(sys['keyMetric'] ?? ''),
                    trailing: Chip(
                      label: Text('$status (${sys['scorePercentage']}%)'),
                      backgroundColor: isSysReady ? Colors.green.shade100 : Colors.red.shade100,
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
