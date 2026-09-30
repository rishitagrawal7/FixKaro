import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminSearchPerformanceIndexView extends StatefulWidget {
  final AdminRepository repository;
  const AdminSearchPerformanceIndexView({super.key, required this.repository});

  @override
  State<AdminSearchPerformanceIndexView> createState() => _AdminSearchPerformanceIndexViewState();
}

class _AdminSearchPerformanceIndexViewState extends State<AdminSearchPerformanceIndexView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  bool _isRebuilding = false;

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
      final res = await widget.repository.fetchSearchPerformanceIndexDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('indices')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Search Performance metrics';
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

  Future<void> _triggerRebuild(String indexName) async {
    setState(() => _isRebuilding = true);
    try {
      final res = await widget.repository.triggerSearchIndexRebuild(indexName, 'admin_sys_ops');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Search index rebuild triggered.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rebuild failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isRebuilding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Search & Index Performance Center'),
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
                      _buildIndicesCard(),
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
            Icon(Icons.search, color: Colors.indigo, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Full-Text & Spatial Search Index Diagnostics',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    final metrics = _data?['metrics'] ?? {};
    final totalQueries = metrics['totalSearchQueries24h'] ?? 0;
    final avgLatency = metrics['averageQueryLatencyMs'] ?? 0;
    final zeroResultRate = metrics['zeroResultQueryRate'] ?? 0;

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: [
        _buildStatCard('Search Queries (24h)', '$totalQueries', Colors.blue),
        _buildStatCard('Avg Search Latency', '${avgLatency}ms', Colors.green),
        _buildStatCard('Zero-Result Rate', '$zeroResultRate%', Colors.orange),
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

  Widget _buildIndicesCard() {
    final indices = (_data?['indices'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Search Index Health & Maintenance', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            indices.isEmpty
                ? const Text('No search indices configured.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: indices.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = indices[idx];
                      return ListTile(
                        leading: const Icon(Icons.saved_search, color: Colors.indigo),
                        title: Text(item['indexName'] ?? ''),
                        subtitle: Text('Docs: ${item['documentCount']} | Latency: ${item['queryLatencyP95Ms']}ms'),
                        trailing: ElevatedButton.icon(
                          onPressed: _isRebuilding ? null : () => _triggerRebuild(item['indexName']),
                          icon: const Icon(Icons.sync, size: 16),
                          label: const Text('Rebuild'),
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
