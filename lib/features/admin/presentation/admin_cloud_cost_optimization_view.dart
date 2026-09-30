import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminCloudCostOptimizationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCloudCostOptimizationView({super.key, required this.repository});

  @override
  State<AdminCloudCostOptimizationView> createState() => _AdminCloudCostOptimizationViewState();
}

class _AdminCloudCostOptimizationViewState extends State<AdminCloudCostOptimizationView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  bool _isActionRunning = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await widget.repository.fetchCloudCostOptimizationDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('recommendations')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Cloud Cost metrics';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _dismissRecommendation(String recId) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.dismissCostOptimizationRecommendation(recId, 'admin_finops');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Recommendation dismissed.'),
          backgroundColor: Colors.blue,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dismiss failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cloud Cost & Resource Advisory'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.all(16.0),
                    children: [
                      _buildHeaderCard(),
                      const SizedBox(height: 16),
                      _buildMetricsGrid(),
                      const SizedBox(height: 16),
                      _buildRecommendationsCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildHeaderCard() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.attach_money, color: Colors.green, size: 28),
                SizedBox(width: 12),
                Text(
                  'Cloud Infrastructure FinOps & Cost Advisory',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _data?['note'] ?? 'All recommendations are advisory-only. No resources are automatically modified or shut down.',
              style: TextStyle(color: Colors.grey[700], fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    final metrics = _data?['metrics'] ?? {};
    final currentCost = metrics['currentMonthEstimatedCostUsd'] ?? 0;
    final projected = metrics['projectedMonthEndCostUsd'] ?? 0;
    final savings = metrics['potentialMonthlySavingsUsd'] ?? 0;

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: [
        _buildStatCard('Current Month Cost', '\$$currentCost', Colors.blue),
        _buildStatCard('Projected Month-End', '\$$projected', Colors.indigo),
        _buildStatCard('Potential Savings', '\$$savings/mo', Colors.green),
      ],
    );
  }

  Widget _buildStatCard(String label, String val, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(val, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildRecommendationsCard() {
    final recs = (_data?['recommendations'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Advisory Optimization Recommendations', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            recs.isEmpty
                ? const Text('No active recommendations.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: recs.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = recs[idx];
                      return ListTile(
                        leading: const Icon(Icons.lightbulb_outline, color: Colors.amber),
                        title: Text(item['description'] ?? ''),
                        subtitle: Text('Resource: ${item['resourceId']} | Service: ${item['serviceType']}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('+\$${item['estimatedMonthlySavingsUsd']}/mo', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: _isActionRunning ? null : () => _dismissRecommendation(item['id']),
                            ),
                          ],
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
