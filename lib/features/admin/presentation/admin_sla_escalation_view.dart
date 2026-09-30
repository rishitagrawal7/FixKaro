import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminSlaEscalationView extends StatefulWidget {
  const AdminSlaEscalationView({super.key});

  @override
  State<AdminSlaEscalationView> createState() => _AdminSlaEscalationViewState();
}

class _AdminSlaEscalationViewState extends State<AdminSlaEscalationView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _slaDashboard;

  @override
  void initState() {
    super.initState();
    _loadSlaData();
  }

  Future<void> _loadSlaData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchSlaDashboard();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _slaDashboard = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load SLA telemetry.';
        });
      }
    }
  }

  Future<void> _resolveEscalation(String id) async {
    final success = await _repository.resolveEscalation(id, resolutionNote: 'Resolved by Admin via SLA Console.');
    if (success) {
      _loadSlaData();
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
            ElevatedButton(onPressed: _loadSlaData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final summary = (_slaDashboard?['summary'] as Map<String, dynamic>?) ?? {};
    final escalations = (_slaDashboard?['escalations'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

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
                Text('SLA & Escalation Control Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Server-side response/resolution SLA tracking, warning triggers & breach escalations', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),

        // KPI Summary Cards
        Row(
          children: [
            Expanded(child: _buildSlaTile('WITHIN SLA', '${summary['withinSla'] ?? 0}', FixKaroDesignSystem.successGreen)),
            const SizedBox(width: 12),
            Expanded(child: _buildSlaTile('APPROACHING BREACH', '${summary['approachingBreach'] ?? 0}', Colors.amber)),
            const SizedBox(width: 12),
            Expanded(child: _buildSlaTile('BREACHED', '${summary['breached'] ?? 0}', FixKaroDesignSystem.errorRose)),
            const SizedBox(width: 12),
            Expanded(child: _buildSlaTile('AVG RESPONSE TIME', '${summary['averageResponseTimeMinutes'] ?? 0}m', const Color(0xFF60A5FA))),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Active Escalations Queue', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        escalations.isEmpty
            ? const FixKaroEmptyState(title: 'Escalations Empty', description: 'Zero SLA breach escalations active.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: escalations.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final esc = escalations[idx];
                  final state = esc['state']?.toString() ?? 'WARNING';
                  final type = esc['entityType']?.toString() ?? '';
                  final entityId = esc['entityId']?.toString() ?? '';
                  final reason = esc['escalationReason']?.toString() ?? '';
                  final overrun = esc['overrunMinutes'] ?? 0;

                  Color stateColor = Colors.amber;
                  if (state == 'BREACHED') stateColor = FixKaroDesignSystem.errorRose;
                  if (state == 'RESOLVED') stateColor = FixKaroDesignSystem.successGreen;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.timer_off_rounded, color: stateColor, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text('$type — #$entityId', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: state, color: stateColor),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text('Overrun: ${overrun}m • Reason: $reason', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        if (state != 'RESOLVED')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                            onPressed: () => _resolveEscalation(esc['id']?.toString() ?? ''),
                            child: const Text('Resolve'),
                          ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildSlaTile(String title, String val, Color color) {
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
