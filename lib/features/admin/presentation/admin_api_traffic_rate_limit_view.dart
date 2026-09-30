import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminApiTrafficRateLimitView extends StatefulWidget {
  final AdminRepository repository;
  const AdminApiTrafficRateLimitView({super.key, required this.repository});

  @override
  State<AdminApiTrafficRateLimitView> createState() => _AdminApiTrafficRateLimitViewState();
}

class _AdminApiTrafficRateLimitViewState extends State<AdminApiTrafficRateLimitView> {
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
      final res = await widget.repository.fetchApiTrafficRateLimitDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('totalRequestsLast24h')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load API traffic metrics';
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
        title: const Text('API Traffic & Rate-Limit Center'),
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
                      _buildTopEndpointsCard(),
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
            Icon(Icons.traffic, color: Colors.indigo, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'API Traffic Control & Rate-Limit Management',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    final totalReq = _data?['totalRequestsLast24h'] ?? 0;
    final throttled = _data?['throttledRequestsLast24h'] ?? 0;
    final blockedIps = _data?['blockedIpsCount'] ?? 0;
    final uniqueClients = _data?['uniqueClientsLast24h'] ?? 0;

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.5,
      children: [
        _buildStatCard('Requests (24h)', '$totalReq', Colors.blue),
        _buildStatCard('Throttled', '$throttled', Colors.orange),
        _buildStatCard('Blocked IPs', '$blockedIps', Colors.red),
        _buildStatCard('Unique Clients', '$uniqueClients', Colors.teal),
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

  Widget _buildTopEndpointsCard() {
    final endpoints = (_data?['topEndpoints'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Top API Endpoints Traffic', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            endpoints.isEmpty
                ? const Text('No endpoint data available')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: endpoints.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = endpoints[idx];
                      return ListTile(
                        leading: const Icon(Icons.api, color: Colors.indigo),
                        title: Text(item['endpoint'] ?? ''),
                        subtitle: Text('Avg Latency: ${item['avgLatencyMs']}ms'),
                        trailing: Text('${item['requestCount']} reqs', style: const TextStyle(fontWeight: FontWeight.bold)),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
