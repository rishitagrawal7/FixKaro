import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminCacheQueueManagementView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCacheQueueManagementView({super.key, required this.repository});

  @override
  State<AdminCacheQueueManagementView> createState() => _AdminCacheQueueManagementViewState();
}

class _AdminCacheQueueManagementViewState extends State<AdminCacheQueueManagementView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  bool _isPurging = false;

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
      final res = await widget.repository.fetchCacheQueueManagementDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('metrics')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Cache & Queue metrics';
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

  Future<void> _purgeDlq(String queueName) async {
    setState(() => _isPurging = true);
    try {
      final res = await widget.repository.purgeDeadLetterQueue(queueName, 'admin_sys_ops');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'DLQ purged successfully.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Purge failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isPurging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cache & Queue Operations Center'),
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
                      _buildDlqCard(),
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
            Icon(Icons.memory, color: Colors.purple, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production Redis Cache & Background Queue Operations',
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
    final hitRatio = metrics['cacheHitRatio'] ?? 0;
    final memMb = metrics['cacheMemoryUsageMb'] ?? 0;
    final activeJobs = metrics['activeQueueJobs'] ?? 0;
    final dlqSize = metrics['deadLetterQueueSize'] ?? 0;

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.5,
      children: [
        _buildStatCard('Cache Hit Ratio', '$hitRatio%', Colors.green),
        _buildStatCard('Cache Memory', '${memMb}MB', Colors.purple),
        _buildStatCard('Active Jobs', '$activeJobs', Colors.blue),
        _buildStatCard('Dead Letter Queue', '$dlqSize', Colors.red),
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

  Widget _buildDlqCard() {
    final dlqJobs = (_data?['deadLetterJobs'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Dead-Letter Queue Jobs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                if (dlqJobs.isNotEmpty)
                  TextButton.icon(
                    onPressed: _isPurging ? null : () => _purgeDlq('notification-delivery'),
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                    label: const Text('Purge DLQ', style: TextStyle(color: Colors.red)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            dlqJobs.isEmpty
                ? const Text('No dead-letter jobs.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: dlqJobs.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = dlqJobs[idx];
                      return ListTile(
                        leading: const Icon(Icons.error_outline, color: Colors.red),
                        title: Text('${item['queueName']} / ${item['jobName']}'),
                        subtitle: Text('Reason: ${item['failedReason']} (Attempts: ${item['attempts']})'),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
