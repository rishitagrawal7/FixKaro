import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminBackupRestoreVerificationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminBackupRestoreVerificationView({super.key, required this.repository});

  @override
  State<AdminBackupRestoreVerificationView> createState() => _AdminBackupRestoreVerificationViewState();
}

class _AdminBackupRestoreVerificationViewState extends State<AdminBackupRestoreVerificationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;
  bool _isActionRunning = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchBackupRestoreDashboard();
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  Future<void> _triggerDrill(String backupId) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.triggerRestoreDrill(backupId);
      if (!mounted) return;
      if (res['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Triggered isolated restore drill for $backupId'),
            backgroundColor: Colors.green,
          ),
        );
        _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['error'] ?? 'Failed to trigger restore drill.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Drill trigger failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final backups = (_data?['backups'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final drills = (_data?['restoreDrills'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup & Restore Verification'),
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
                child: Row(
                  children: [
                    const Icon(Icons.cloud_done, color: Colors.greenAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('LAST BACKUP: ${_data?['lastBackupStatus'] ?? 'COMPLETED'}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('RTO Verified: ${_data?['rtoMinutesActual']} mins | RPO Verified: ${_data?['rpoMinutesActual']} mins', style: const TextStyle(color: Colors.white70)),
                        Text('Total Storage: ${_data?['totalStorageUsedGb']} GB', style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Automated Backup Snapshots', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: backups.length,
              itemBuilder: (context, index) {
                final bak = backups[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.backup, color: Colors.indigo),
                    title: Text('${bak['backupType']} (${bak['sizeMb']} MB)'),
                    subtitle: Text('Created: ${bak['createdAt']} | Checksum: ${bak['integrityChecksum']}'),
                    trailing: ElevatedButton(
                      onPressed: _isActionRunning ? null : () => _triggerDrill(bak['id']?.toString() ?? ''),
                      child: _isActionRunning
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Drill Restore'),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            const Text('Verified Restore Drills', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: drills.length,
              itemBuilder: (context, index) {
                final drill = drills[index];
                return Card(
                  child: ListTile(
                    title: Text(drill['drillName'] ?? ''),
                    subtitle: Text('Duration: ${drill['durationSeconds']}s | Data Integrity: ${drill['dataIntegrityPercentage']}%'),
                    trailing: Chip(label: Text(drill['status'] ?? 'SUCCESS'), backgroundColor: Colors.green.shade100),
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
