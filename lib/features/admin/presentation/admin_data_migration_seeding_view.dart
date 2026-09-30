import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDataMigrationSeedingView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDataMigrationSeedingView({super.key, required this.repository});

  @override
  State<AdminDataMigrationSeedingView> createState() => _AdminDataMigrationSeedingViewState();
}

class _AdminDataMigrationSeedingViewState extends State<AdminDataMigrationSeedingView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  bool _isActionRunning = false;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await widget.repository.fetchDataMigrationSeedingDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('totalBatches')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Data Migration dashboard';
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

  Future<void> _runDryRun() async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.runDryRunValidation('seed_reference_data_v3');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Dry-run validation completed successfully.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadDashboard();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dry run failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  void _showAuditHistoryDialog() {
    final batches = (_data?['recentBatches'] as List?) ?? [];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.history, color: Colors.blue),
            SizedBox(width: 8),
            Text('Migration & Seeding Audit History'),
          ],
        ),
        content: SizedBox(
          width: 500,
          child: batches.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('No audit history records found for recent data migration batches.'),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: batches.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (context, idx) {
                    final b = batches[idx];
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        b['status'] == 'COMPLETED' ? Icons.check_circle : Icons.error_outline,
                        color: b['status'] == 'COMPLETED' ? Colors.green : Colors.orange,
                      ),
                      title: Text('${b['batchName']} (${b['status']})'),
                      subtitle: Text('Records: ${b['recordsCount']} | Run Date: ${b['timestamp'] ?? 'Recent'}'),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Migration & Seeding Center'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadDashboard,
          ),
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
                      ElevatedButton(onPressed: _loadDashboard, child: const Text('Retry')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: ListView(
                    padding: const EdgeInsets.all(16.0),
                    children: [
                      _buildHeaderCard(),
                      const SizedBox(height: 16),
                      _buildMetricsGrid(),
                      const SizedBox(height: 16),
                      _buildActionsCard(),
                      const SizedBox(height: 16),
                      _buildRecentBatchesCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildHeaderCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.transform, color: Colors.blue, size: 28),
                SizedBox(width: 12),
                Text(
                  'Production Data Migration & Reference Seeding',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Production-safe seed management, reference data versioning, dry-run validation, duplicate detection, and migration audit history.',
              style: TextStyle(color: Colors.grey[700]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    final total = _data?['totalBatches'] ?? 0;
    final completed = _data?['completedBatches'] ?? 0;
    final pending = _data?['pendingBatches'] ?? 0;
    final failed = _data?['failedBatches'] ?? 0;
    final totalMigrated = _data?['totalRecordsMigrated'] ?? 0;

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: [
        _buildStatCard('Total Batches', '$total', Colors.blue),
        _buildStatCard('Completed', '$completed', Colors.green),
        _buildStatCard('Pending / Failed', '$pending / $failed', Colors.orange),
        _buildStatCard('Migrated Records', '$totalMigrated', Colors.purple),
        _buildStatCard('Dry Run Duplicates', '${_data?['dryRunResults']?['duplicatesFound'] ?? 0}', Colors.amber),
        _buildStatCard('Rollback Snapshots', '${_data?['rollbackMetadata']?['snapshotCount'] ?? 0}', Colors.teal),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsCard() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            ElevatedButton.icon(
              onPressed: _isActionRunning ? null : _runDryRun,
              icon: _isActionRunning
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check_circle_outline),
              label: const Text('Run Dry-Run Validation'),

            ),
            const SizedBox(width: 16),
            OutlinedButton.icon(
              onPressed: _showAuditHistoryDialog,
              icon: const Icon(Icons.history),
              label: const Text('Audit History'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentBatchesCard() {
    final batches = (_data?['recentBatches'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Recent Migration Batches', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            batches.isEmpty
                ? const Text('No recent batches found.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: batches.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, index) {
                      final item = batches[index];
                      final isCompleted = item['status'] == 'COMPLETED';
                      return ListTile(
                        leading: Icon(
                          isCompleted ? Icons.check_circle : Icons.warning_amber,
                          color: isCompleted ? Colors.green : Colors.orange,
                        ),
                        title: Text(item['name'] ?? ''),
                        subtitle: Text('Records: ${item['recordCount']} | Status: ${item['status']}'),
                        trailing: Text(item['completedAt'] != null ? 'Completed' : 'Pending'),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
