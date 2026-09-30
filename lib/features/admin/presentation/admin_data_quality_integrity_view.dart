import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDataQualityIntegrityView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDataQualityIntegrityView({super.key, required this.repository});

  @override
  State<AdminDataQualityIntegrityView> createState() => _AdminDataQualityIntegrityViewState();
}

class _AdminDataQualityIntegrityViewState extends State<AdminDataQualityIntegrityView> {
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
      final res = await widget.repository.fetchDataQualityIntegrityDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('totalIssuesFound')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Data Quality dashboard';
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

  Future<void> _runValidation() async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.runDataIntegrityValidation('admin_sys_ops');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Integrity validation scan completed.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Scan failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Quality & Integrity Center'),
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
                      _buildOpenIssuesCard(),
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
            Icon(Icons.verified, color: Colors.teal, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Data Quality & Structural Integrity Diagnostic Center',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    final score = _data?['integrityHealthScore'] ?? 95;
    final critical = _data?['criticalIssues'] ?? 0;
    final warning = _data?['warningIssues'] ?? 0;
    final total = _data?['totalIssuesFound'] ?? 0;

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.5,
      children: [
        _buildStatCard('Integrity Score', '$score/100', score > 90 ? Colors.green : Colors.orange),
        _buildStatCard('Critical Anomalies', '$critical', Colors.red),
        _buildStatCard('Warnings', '$warning', Colors.amber),
        _buildStatCard('Total Issues', '$total', Colors.blue),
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
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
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
              onPressed: _isActionRunning ? null : _runValidation,
              icon: _isActionRunning
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.search),
              label: const Text('Run Full Integrity Scan'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOpenIssuesCard() {
    final issues = (_data?['openIssues'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Detected Data Quality Issues', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            issues.isEmpty
                ? const Text('No open issues detected.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: issues.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = issues[idx];
                      final isCritical = item['severity'] == 'CRITICAL';
                      return ListTile(
                        leading: Icon(
                          isCritical ? Icons.error : Icons.warning,
                          color: isCritical ? Colors.red : Colors.orange,
                        ),
                        title: Text(item['description'] ?? ''),
                        subtitle: Text('Table: ${item['table']} | Type: ${item['type']}'),
                        trailing: Chip(
                          label: Text(item['severity'] ?? ''),
                          backgroundColor: isCritical ? Colors.red[100] : Colors.amber[100],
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
