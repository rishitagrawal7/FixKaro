import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminFileSecurityScanningView extends StatefulWidget {
  final AdminRepository repository;
  const AdminFileSecurityScanningView({super.key, required this.repository});

  @override
  State<AdminFileSecurityScanningView> createState() => _AdminFileSecurityScanningViewState();
}

class _AdminFileSecurityScanningViewState extends State<AdminFileSecurityScanningView> {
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
      final res = await widget.repository.fetchFileSecurityScanningDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('recentFiles')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load File Security metrics';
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

  Future<void> _quarantine(String fileId) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.quarantineFile(fileId, 'Manual quarantine triggered from Admin UI', 'admin_sec_ops');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'File quarantined and access blocked.'),
          backgroundColor: Colors.orange,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Quarantine failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('File Security & Malware Center'),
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
                      _buildQuarantinedFilesCard(),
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
            Icon(Icons.security, color: Colors.redAccent, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production Upload Security & Malware Isolation Vault',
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
    final totalScanned = metrics['totalFilesScanned24h'] ?? 0;
    final cleanCount = metrics['cleanFilesCount'] ?? 0;
    final quarantinedCount = metrics['quarantinedFilesCount'] ?? 0;

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: [
        _buildStatCard('Files Scanned (24h)', '$totalScanned', Colors.blue),
        _buildStatCard('Clean Files', '$cleanCount', Colors.green),
        _buildStatCard('Quarantined', '$quarantinedCount', Colors.red),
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

  Widget _buildQuarantinedFilesCard() {
    final files = (_data?['quarantinedFiles'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Quarantined Files (Access Blocked)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.red)),
            const SizedBox(height: 12),
            files.isEmpty
                ? const Text('No quarantined files present.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: files.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = files[idx];
                      return ListTile(
                        leading: const Icon(Icons.block, color: Colors.red),
                        title: Text(item['filename'] ?? ''),
                        subtitle: Text('Threat: ${item['threatName'] ?? 'Unknown'} | Reason: ${item['quarantinedReason']}'),
                        trailing: OutlinedButton(
                          onPressed: _isActionRunning ? null : () => _quarantine(item['id']),
                          child: const Text('Re-isolate'),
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
