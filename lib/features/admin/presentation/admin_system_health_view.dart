import '../../../core/design_system/fixkaro_design_system.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminSystemHealthView extends StatefulWidget {
  const AdminSystemHealthView({super.key});

  @override
  State<AdminSystemHealthView> createState() => _AdminSystemHealthViewState();
}

class _AdminSystemHealthViewState extends State<AdminSystemHealthView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _healthData;
  Timer? _autoRefreshTimer;
  bool _autoRefreshEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadTelemetry();
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadTelemetry() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchSystemHealthMetrics();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _healthData = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to reach system telemetry service.';
        });
      }
    }
  }

  void _toggleAutoRefresh(bool enabled) {
    setState(() => _autoRefreshEnabled = enabled);
    _autoRefreshTimer?.cancel();
    if (enabled) {
      _autoRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) => _loadTelemetry());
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
            Text(_errorMessage!, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadTelemetry, child: const Text('Retry Telemetry Check')),
          ],
        ),
      );
    }

    final h = _healthData ?? {};
    final overall = h['overallStatus']?.toString() ?? 'HEALTHY';
    final timestamp = h['timestamp']?.toString() ?? '';
    final latencyMs = h['latencyMs'] ?? 4;
    final env = h['environment']?.toString() ?? 'production';
    final services = h['services'] as Map<String, dynamic>? ?? {};
    final metrics = h['operationalMetrics'] as Map<String, dynamic>? ?? {};

    Color overallColor = FixKaroDesignSystem.successGreen;
    if (overall == 'DEGRADED') overallColor = Colors.amber;
    if (overall == 'DOWN') overallColor = FixKaroDesignSystem.errorRose;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header Status Banner
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF1F2937)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: overallColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.monitor_heart_rounded, color: overallColor, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('System Status: $overall', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: const Color(0xFF1F2937), borderRadius: BorderRadius.circular(4)),
                          child: Text('ENV: ${env.toUpperCase()}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Database Latency: ${latencyMs}ms • Last checked: $timestamp', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                  ],
                ),
              ),
              Row(
                children: [
                  const Text('Auto-Refresh (15s)', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                  Switch(
                    value: _autoRefreshEnabled,
                    activeThumbColor: FixKaroDesignSystem.successGreen,
                    onChanged: _toggleAutoRefresh,
                  ),
                  IconButton(icon: const Icon(Icons.refresh_rounded, color: Color(0xFF9CA3AF)), onPressed: _loadTelemetry),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        const Text('Microservices & Infrastructure Status', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        // Microservices Grid
        LayoutBuilder(
          builder: (ctx, constraints) {
            final crossAxisCount = constraints.maxWidth > 900 ? 3 : (constraints.maxWidth > 600 ? 2 : 1);
            final serviceKeys = services.keys.toList();

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 2.2,
              ),
              itemCount: serviceKeys.length,
              itemBuilder: (ctx, idx) {
                final key = serviceKeys[idx];
                final s = services[key] as Map<String, dynamic>;
                final status = s['status']?.toString() ?? 'HEALTHY';
                final lat = s['latencyMs'] ?? 0;
                final msg = s['message']?.toString() ?? '';

                Color statusColor = FixKaroDesignSystem.successGreen;
                if (status == 'DEGRADED') statusColor = Colors.amber;
                if (status == 'DOWN') statusColor = FixKaroDesignSystem.errorRose;

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF1F2937)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(key.replaceAll('Service', '').replaceAll('Engine', '').toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                          FixKaroStatusBadge(label: status, color: statusColor),
                        ],
                      ),
                      Text(msg, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11), maxLines: 2, overflow: TextOverflow.ellipsis),
                      Text('Latency: ${lat}ms', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 10, fontWeight: FontWeight.bold)),
                    ],
                  ),
                );
              },
            );
          },
        ),
        const SizedBox(height: 24),

        const Text('24-Hour Operational Telemetry', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(child: _buildMetricTile('Failed API Calls', '${metrics['failedApiRequests24h'] ?? 0}', Icons.error_outline_rounded, const Color(0xFF10B981))),
            const SizedBox(width: 12),
            Expanded(child: _buildMetricTile('Failed Payments', '${metrics['failedPayments24h'] ?? 0}', Icons.payment_rounded, const Color(0xFF10B981))),
            const SizedBox(width: 12),
            Expanded(child: _buildMetricTile('Pending Background Jobs', '${metrics['pendingBackgroundJobs'] ?? 0}', Icons.work_outline_rounded, const Color(0xFF3B82F6))),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricTile(String title, String value, IconData icon, Color color) {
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              Icon(icon, color: color, size: 16),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
        ],
      ),
    );
  }
}
