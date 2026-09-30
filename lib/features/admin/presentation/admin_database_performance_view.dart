import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDatabasePerformanceView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDatabasePerformanceView({super.key, required this.repository});

  @override
  State<AdminDatabasePerformanceView> createState() => _AdminDatabasePerformanceViewState();
}

class _AdminDatabasePerformanceViewState extends State<AdminDatabasePerformanceView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;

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
      final res = await widget.repository.fetchDatabasePerformanceDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('avgQueryLatencyMs')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Database Performance metrics';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Database Performance Center'),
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
                      _buildTableGrowthCard(),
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
            Icon(Icons.storage, color: Colors.blueAccent, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production Database Performance & Storage Monitoring',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    final avgLatency = _data?['avgQueryLatencyMs'] ?? 0;
    final p95Latency = _data?['p95QueryLatencyMs'] ?? 0;
    final poolUtil = _data?['connectionPoolUtilizationPct'] ?? 0;
    final activeConn = _data?['activeConnections'] ?? 0;
    final maxConn = _data?['maxConnections'] ?? 0;
    final storageUsed = _data?['storageUsedGb'] ?? 0;

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: [
        _buildStatCard('Avg Query Latency', '${avgLatency}ms', Colors.green),
        _buildStatCard('P95 Query Latency', '${p95Latency}ms', Colors.orange),
        _buildStatCard('Pool Utilization', '$poolUtil%', Colors.blue),
        _buildStatCard('Active Connections', '$activeConn / $maxConn', Colors.indigo),
        _buildStatCard('Storage Used', '${storageUsed}GB', Colors.purple),
        _buildStatCard('Slow Queries (24h)', '${_data?['slowQueriesLast24h'] ?? 0}', Colors.red),
      ],
    );
  }

  Widget _buildStatCard(String title, String val, Color col) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(val, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: col)),
            const SizedBox(height: 4),
            Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildTableGrowthCard() {
    final tables = (_data?['tableGrowthRate'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Table Growth & Size Diagnostics', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            tables.isEmpty
                ? const Text('No table data available')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: tables.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = tables[idx];
                      return ListTile(
                        leading: const Icon(Icons.table_chart, color: Colors.blue),
                        title: Text(item['table'] ?? ''),
                        subtitle: Text('Est. Rows: ${item['estimatedRowCount']}'),
                        trailing: Text('+${item['rowsAdded24h']} rows/24h', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
