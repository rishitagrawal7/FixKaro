import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminPostgresRedisActivationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminPostgresRedisActivationView({super.key, required this.repository});

  @override
  State<AdminPostgresRedisActivationView> createState() => _AdminPostgresRedisActivationViewState();
}

class _AdminPostgresRedisActivationViewState extends State<AdminPostgresRedisActivationView> {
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
      final res = await widget.repository.fetchPostgresRedisActivationDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('postgresMetrics')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load PostgreSQL & Redis metrics';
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

  Future<void> _runDiagnostics() async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.runInfrastructureDiagnostics('admin_infra_lead');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Infrastructure diagnostics passed.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Diagnostics failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PostgreSQL & Redis Activation'),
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
                      _buildPostgresCard(),
                      const SizedBox(height: 16),
                      _buildRedisCard(),
                      const SizedBox(height: 16),
                      _buildActionsCard(),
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
            Icon(Icons.storage, color: Colors.indigo, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production PostgreSQL (SSL) & Redis (TLS) Primary Cluster',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostgresCard() {
    final pg = _data?['postgresMetrics'] ?? {};
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.table_rows, color: Colors.blue),
                SizedBox(width: 8),
                Text('PostgreSQL Engine Metrics', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            Text('Version: ${pg['version']}'),
            Text('SSL Mode: ${pg['sslMode']} (Enforced)'),
            Text('Pool Max/Min: ${pg['connectionPoolMax']} / ${pg['connectionPoolMin']}'),
            Text('Active Connections: ${pg['activeConnections']}'),
          ],
        ),
      ),
    );
  }

  Widget _buildRedisCard() {
    final redis = _data?['redisMetrics'] ?? {};
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.memory, color: Colors.red),
                SizedBox(width: 8),
                Text('Redis ElastiCache Cluster', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            Text('Version: ${redis['redisVersion']}'),
            Text('TLS Enforced: ${redis['tlsEnabled']} | Auth Required: ${redis['authRequired']}'),
            Text('Memory Policy: ${redis['maxMemoryPolicy']}'),
            Text('Used Memory: ${redis['usedMemoryHuman']}'),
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
              onPressed: _isActionRunning ? null : _runDiagnostics,
              icon: _isActionRunning
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.network_check),
              label: const Text('Run Infrastructure Diagnostics'),
            ),
          ],
        ),
      ),
    );
  }
}
