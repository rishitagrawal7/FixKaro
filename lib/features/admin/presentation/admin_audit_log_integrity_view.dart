import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminAuditLogIntegrityView extends StatefulWidget {
  final AdminRepository repository;
  const AdminAuditLogIntegrityView({super.key, required this.repository});

  @override
  State<AdminAuditLogIntegrityView> createState() => _AdminAuditLogIntegrityViewState();
}

class _AdminAuditLogIntegrityViewState extends State<AdminAuditLogIntegrityView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  bool _isVerifying = false;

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
      final res = await widget.repository.fetchAuditLogIntegrityDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('recentPrivilegedLogs')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Audit Log Integrity metrics';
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

  Future<void> _verifyChain() async {
    setState(() => _isVerifying = true);
    try {
      final res = await widget.repository.verifyAuditLogIntegrityChain('admin_sec_ops');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Audit log chain verified intact.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Verification failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Audit Log Integrity Center'),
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
                      _buildLogsCard(),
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
            Icon(Icons.gavel, color: Colors.blueGrey, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Tamper-Evident Immutable Audit Log Integrity Vault',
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
    final totalEntries = metrics['totalAuditEntries'] ?? 0;
    final verifiedChain = metrics['verifiedChainCount'] ?? 0;
    final tamperAlerts = metrics['tamperAlertsCount'] ?? 0;

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: [
        _buildStatCard('Total Audit Entries', '$totalEntries', Colors.blue),
        _buildStatCard('Verified Chain', '$verifiedChain', Colors.green),
        _buildStatCard('Tamper Alerts', '$tamperAlerts', Colors.red),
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
              onPressed: _isVerifying ? null : _verifyChain,
              icon: _isVerifying
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.verified_user),
              label: const Text('Verify Cryptographic Chain'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogsCard() {
    final logs = (_data?['recentPrivilegedLogs'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Privileged Actions Audit Trail', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            logs.isEmpty
                ? const Text('No privileged logs found.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: logs.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = logs[idx];
                      return ListTile(
                        leading: const Icon(Icons.verified, color: Colors.green),
                        title: Text('${item['action']} (${item['entity']})'),
                        subtitle: Text('User: ${item['userId']} | Hash: ${item['integrityHash']?.substring(0, 16)}...'),
                        trailing: const Icon(Icons.lock, size: 16, color: Colors.grey),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
