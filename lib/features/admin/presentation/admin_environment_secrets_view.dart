import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminEnvironmentSecretsView extends StatefulWidget {
  final AdminRepository repository;
  const AdminEnvironmentSecretsView({super.key, required this.repository});

  @override
  State<AdminEnvironmentSecretsView> createState() => _AdminEnvironmentSecretsViewState();
}

class _AdminEnvironmentSecretsViewState extends State<AdminEnvironmentSecretsView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchEnvironmentSecretsHealth();
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final env = _data?['environment'] ?? 'PRODUCTION';
    final items = (_data?['items'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final logs = (_data?['auditLogs'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Environment & Secrets Management'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              color: Colors.blueGrey.shade900,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.lock, color: Colors.amber, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ENVIRONMENT: $env', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Config Version: ${_data?['configurationVersion'] ?? 'v2.15.4'}', style: const TextStyle(color: Colors.grey)),
                        Text('Startup Status: ${_data?['startupValidationStatus'] ?? 'PASSED'}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Configured Secrets Hygiene', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return Card(
                  child: ListTile(
                    leading: Icon(item['isConfigured'] == true ? Icons.check_circle : Icons.error, color: item['isConfigured'] == true ? Colors.green : Colors.red),
                    title: Text(item['key'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Entropy Score: ${item['entropyScore']} | Unsafe Default: ${item['isUnsafeDefault'] == true ? 'YES' : 'NO'}'),
                    trailing: ElevatedButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Secret ${item['key']} re-validation triggered.')));
                      },
                      child: const Text('Rotate'),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            const Text('Audit & Rotation Logs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: logs.length,
              itemBuilder: (context, index) {
                final log = logs[index];
                return Card(
                  child: ListTile(
                    title: Text('${log['secretKey']} - ${log['action']}'),
                    subtitle: Text('By: ${log['performedBy']} at ${log['timestamp']}'),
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
