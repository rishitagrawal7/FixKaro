import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminLoadStressTestingView extends StatefulWidget {
  final AdminRepository repository;
  const AdminLoadStressTestingView({super.key, required this.repository});

  @override
  State<AdminLoadStressTestingView> createState() => _AdminLoadStressTestingViewState();
}

class _AdminLoadStressTestingViewState extends State<AdminLoadStressTestingView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;
  bool _isActionRunning = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchLoadTestingDashboard();
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  Future<void> _runTest(String scenarioId) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.runLoadTestScenario(scenarioId);
      if (!mounted) return;
      if (res['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Executing load simulation for $scenarioId'),
            backgroundColor: Colors.green,
          ),
        );
        _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['error'] ?? 'Failed to execute load test scenario.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Load test failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final scenarios = (_data?['scenarios'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final runs = (_data?['recentRuns'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Production Readiness Load & Stress Testing'),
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
                    const Icon(Icons.speed, color: Colors.amber, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SYSTEM CAPACITY: ${_data?['systemCapacityRps']} RPS', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Peak Concurrency Verified: ${_data?['peakSimulatedConcurrency']} CCU', style: const TextStyle(color: Colors.white70)),
                        Text('Last SLO Evaluation: ${_data?['lastTestStatus'] ?? 'PASSED'}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Configurable Load Profiles', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: scenarios.length,
              itemBuilder: (context, index) {
                final sc = scenarios[index];
                return Card(
                  child: ListTile(
                    title: Text(sc['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Profile: ${sc['targetProfile']} | Users: ${sc['simulatedUsersCount']} | Duration: ${sc['durationSeconds']}s'),
                    trailing: ElevatedButton(
                      onPressed: _isActionRunning ? null : () => _runTest(sc['id']?.toString() ?? sc['name']?.toString() ?? ''),
                      child: _isActionRunning
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Run Test'),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            const Text('Recent Simulation Run Results', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: runs.length,
              itemBuilder: (context, index) {
                final run = runs[index];
                return Card(
                  child: ListTile(
                    title: Text(run['scenarioName'] ?? ''),
                    subtitle: Text('RPS: ${run['rpsThroughput']} | P95: ${run['p95LatencyMs']}ms | Error Rate: ${run['errorRatePercentage']}%'),
                    trailing: Chip(label: Text(run['status'] ?? 'PASSED'), backgroundColor: Colors.green.shade100),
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
