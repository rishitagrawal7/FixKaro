import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminDisasterRecoveryView extends StatefulWidget {
  const AdminDisasterRecoveryView({super.key});

  @override
  State<AdminDisasterRecoveryView> createState() => _AdminDisasterRecoveryViewState();
}

class _AdminDisasterRecoveryViewState extends State<AdminDisasterRecoveryView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _drDashboard;
  List<Map<String, dynamic>> _drHistory = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.fetchDrDashboard(),
        _repository.fetchDrHistory(),
      ]);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _drDashboard = results[0] as Map<String, dynamic>?;
        _drHistory = (results[1] as List<Map<String, dynamic>>?) ?? [];
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load disaster recovery telemetry.';
        });
      }
    }
  }

  Future<void> _verifyBackup(String backupId) async {
    final success = await _repository.verifyDrBackup(backupId);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup integrity verification passed.')),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final readiness = (_drDashboard?['recoveryReadiness'] as Map<String, dynamic>?) ?? {};
    final latest = (_drDashboard?['latestBackup'] as Map<String, dynamic>?) ?? {};

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Backup & Disaster Recovery Control Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            SizedBox(height: 4),
            Text('Automated snapshot telemetry, restore readiness verification & operational recovery points', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
          ],
        ),
        const SizedBox(height: 24),

        // KPI Summary Cards
        Row(
          children: [
            Expanded(child: _buildTile('READINESS STATUS', '${readiness['restoreReadiness'] ?? "READY"}', FixKaroDesignSystem.successGreen)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('RPO (TARGET)', '${readiness['rpoMinutes'] ?? 0}m', const Color(0xFF60A5FA))),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('RTO (TARGET)', '${readiness['rtoMinutes'] ?? 0}m', Colors.amber)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('LATEST BACKUP SIZE', '${latest['sizeMb'] ?? 0} MB', Colors.purpleAccent)),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Backup Snapshots History', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        _drHistory.isEmpty
            ? const FixKaroEmptyState(title: 'No Backups', description: 'No backup records found.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _drHistory.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final bkp = _drHistory[idx];
                  final id = bkp['id']?.toString() ?? '';
                  final type = bkp['type']?.toString() ?? '';
                  final status = bkp['status']?.toString() ?? 'SUCCESS';
                  final vStatus = bkp['verificationStatus']?.toString() ?? 'PENDING';
                  final size = bkp['sizeMb'] ?? 0;

                  Color statusColor = status == 'SUCCESS' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.backup_rounded, color: statusColor, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(id, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: status, color: statusColor),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: vStatus, color: const Color(0xFF60A5FA)),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text('Type: $type • Size: ${size}MB', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E293B), foregroundColor: Colors.white),
                          onPressed: () => _verifyBackup(id),
                          child: const Text('Verify Integrity'),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildTile(String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(val, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
