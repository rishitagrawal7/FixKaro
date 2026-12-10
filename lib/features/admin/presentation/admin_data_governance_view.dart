import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminDataGovernanceView extends StatefulWidget {
  const AdminDataGovernanceView({super.key});

  @override
  State<AdminDataGovernanceView> createState() => _AdminDataGovernanceViewState();
}

class _AdminDataGovernanceViewState extends State<AdminDataGovernanceView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _govOverview;

  @override
  void initState() {
    super.initState();
    _loadGovernanceData();
  }

  Future<void> _loadGovernanceData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchDataGovernanceOverview();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _govOverview = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load data governance telemetry.';
        });
      }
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
            ElevatedButton(onPressed: _loadGovernanceData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final isMasking = _govOverview?['piiMaskingEnabled'] == true;
    final logs = (_govOverview?['accessLogs'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Data Governance & Admin Compliance Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Sensitive PII access monitoring, data privacy controls & compliance audit log', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Status Tiles
        Row(
          children: [
            Expanded(child: _buildGovTile('PII PRIVACY MASKING', isMasking ? 'ACTIVE' : 'DISABLED', FixKaroDesignSystem.successGreen)),
            const SizedBox(width: 12),
            Expanded(child: _buildGovTile('24H SENSITIVE LOOKUPS', '${_govOverview?['sensitiveAccessCount24h'] ?? 0}', const Color(0xFF60A5FA))),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Sensitive Entity Access Log', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        logs.isEmpty
            ? const FixKaroEmptyState(title: 'Logs Empty', description: 'Zero sensitive data access events logged.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: logs.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final log = logs[idx];
                  final actor = log['actorName']?.toString() ?? 'Staff';
                  final entity = log['entityType']?.toString() ?? '';
                  final masked = log['maskedField']?.toString() ?? '';

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.privacy_tip_outlined, color: Color(0xFF60A5FA), size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('$actor — Access: $entity', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                              const SizedBox(height: 2),
                              Text('Field: $masked • Timestamp: ${log['timestamp']}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        FixKaroStatusBadge(label: 'AUDITED', color: FixKaroDesignSystem.successGreen),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildGovTile(String title, String val, Color color) {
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
          Text(val, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
