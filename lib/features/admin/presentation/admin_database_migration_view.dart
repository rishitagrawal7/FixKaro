import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDatabaseMigrationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDatabaseMigrationView({super.key, required this.repository});

  @override
  State<AdminDatabaseMigrationView> createState() => _AdminDatabaseMigrationViewState();
}

class _AdminDatabaseMigrationViewState extends State<AdminDatabaseMigrationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchDatabaseMigrationHealth();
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

    final status = _data?['status'] ?? 'HEALTHY';
    final migrations = (_data?['migrations'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Database Migration & Reliability'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('DATABASE STATUS: $status', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.greenAccent)),
                    Text('Schema Version: ${_data?['schemaVersion'] ?? ''}', style: const TextStyle(color: Colors.white)),
                    Text('Connection Pool: ${_data?['activeConnectionPoolSize']}/${_data?['maxConnectionPoolSize']} active | Latency: ${_data?['queryLatencyMsP95']}ms', style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Applied Schema Migrations', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: migrations.length,
              itemBuilder: (context, index) {
                final mig = migrations[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.storage, color: Colors.blue),
                    title: Text(mig['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Applied: ${mig['appliedAt']} | Checksum: ${mig['checksum']}'),
                    trailing: Chip(
                      label: Text(mig['status'] ?? 'SUCCESS'),
                      backgroundColor: Colors.green.shade100,
                    ),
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
