import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminProductionServerDeploymentView extends StatefulWidget {
  final AdminRepository repository;
  const AdminProductionServerDeploymentView({super.key, required this.repository});

  @override
  State<AdminProductionServerDeploymentView> createState() => _AdminProductionServerDeploymentViewState();
}

class _AdminProductionServerDeploymentViewState extends State<AdminProductionServerDeploymentView> {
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
      final res = await widget.repository.fetchProductionServerDeploymentDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('status')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Production Server Deployment metrics';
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

  Future<void> _validateReadiness() async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.validateStartupReadiness();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['readinessState'] == 'READY_FOR_TRAFFIC'
              ? 'Server startup readiness check PASSED. Ready for traffic.'
              : 'Readiness check failed.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Readiness check failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Production Server Deployment Center'),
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
                      _buildActionsCard(),
                      const SizedBox(height: 16),
                      _buildEnvAuditCard(),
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
        child: Row(
          children: const [
            Icon(Icons.dns, color: Colors.blueAccent, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production Server Process & Environment Control',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    final status = _data?['status'] ?? {};
    final env = status['environment'] ?? 'production';
    final nodeVer = status['nodeVersion'] ?? '';
    final cpu = status['cpuUsagePct'] ?? 0;
    final mem = status['memoryUsageMb'] ?? 0;
    final health = status['healthStatus'] ?? 'HEALTHY';

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: [
        _buildStatCard('Environment', '$env', Colors.green),
        _buildStatCard('Node Version', '$nodeVer', Colors.blue),
        _buildStatCard('Health Status', '$health', Colors.teal),
        _buildStatCard('CPU Utilization', '$cpu%', Colors.indigo),
        _buildStatCard('Heap Memory', '${mem}MB', Colors.purple),
        _buildStatCard('Readiness', '${status['readinessStatus'] ?? 'READY'}', Colors.green),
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

  Widget _buildActionsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            ElevatedButton.icon(
              onPressed: _isActionRunning ? null : _validateReadiness,
              icon: _isActionRunning
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.playlist_add_check),
              label: const Text('Validate Startup Readiness'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnvAuditCard() {
    final envs = (_data?['envAudits'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Environment Variables Audit & Masking', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            envs.isEmpty
                ? const Text('No environment variable audits available.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: envs.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = envs[idx];
                      return ListTile(
                        leading: Icon(
                          item['isSecret'] == true ? Icons.lock : Icons.code,
                          color: item['isSecret'] == true ? Colors.amber : Colors.blue,
                        ),
                        title: Text(item['key'] ?? ''),
                        subtitle: Text('Source: ${item['source']}'),
                        trailing: Text(item['maskedValue'] ?? 'Set', style: const TextStyle(fontFamily: 'monospace')),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
