import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import '../../../core/utils/visible_poller.dart';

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
  VisiblePoller? _autoRefresh;
  bool _autoRefreshEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadTelemetry();
  }

  /// Back from a page that covered this one: catch up now, not one interval later.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _autoRefresh?.wake();
  }

  @override
  void dispose() {
    _autoRefresh?.stop();
    super.dispose();
  }

  Future<void> _loadTelemetry() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final monitor = await _repository.fetchSystemHealthMonitor();
      final res = monitor ?? await _repository.fetchSystemHealthMetrics();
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
    _autoRefresh?.stop();
    if (enabled) {
      _autoRefresh = VisiblePoller(
        interval: () => const Duration(seconds: 15),
        isVisible: () => mounted && TickerMode.valuesOf(context).enabled,
        onPoll: _loadTelemetry,
      )..start();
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
            Text(_errorMessage!, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadTelemetry, child: const Text('Retry Telemetry Check')),
          ],
        ),
      );
    }

    final h = _healthData ?? {};
    final overall = h['overallStatus']?.toString() ?? 'UNKNOWN';
    final timestamp = h['lastUpdated']?.toString() ?? h['timestamp']?.toString() ?? 'Just now';
    final isMaintenance = h['maintenanceMode'] == true;
    final services = h['services'] as Map<String, dynamic>? ?? {};
    final metrics = h['metrics'] as Map<String, dynamic>? ?? h['operationalMetrics'] as Map<String, dynamic>? ?? {};
    final recentErrors = (h['recentCriticalErrors'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

    Color overallColor = FixKaroDesignSystem.successGreen;
    if (overall == 'DEGRADED') overallColor = Colors.amber;
    if (overall == 'DOWN') overallColor = FixKaroDesignSystem.errorRose;
    if (overall == 'UNKNOWN') overallColor = const Color(0xFF9CA3AF);

    final db = services['database'] as Map<String, dynamic>? ?? {};
    final dbStatus = db['status']?.toString() ?? 'UNKNOWN';
    final dbLatency = db['latencyMs'] ?? 0;

    final backend = services['backend'] as Map<String, dynamic>? ?? {};
    final backendStatus = backend['status']?.toString() ?? 'UNKNOWN';
    final uptimeSecs = backend['uptimeSeconds'] ?? 0;
    final memoryMb = backend['memoryUsageMb'] ?? 0;

    final pg = services['paymentGateway'] as Map<String, dynamic>? ?? {};
    final pgStatus = pg['status']?.toString() ?? 'UNKNOWN';

    final fcm = services['notificationFcm'] as Map<String, dynamic>? ?? {};
    final fcmStatus = fcm['status']?.toString() ?? 'UNKNOWN';

    final apiErrorRate = metrics['apiErrorRatePercent'] ?? 0.0;
    final failedJobs = metrics['failedJobsCount'] ?? 0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header Status Banner
        LayoutBuilder(
          builder: (ctx, constraints) {
            final isNarrow = constraints.maxWidth < 650;
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF1F2937)),
              ),
              child: isNarrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: overallColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.monitor_heart_rounded, color: overallColor, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text('System Status: $overall', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isMaintenance ? Colors.amber.withValues(alpha: 0.2) : const Color(0xFF1F2937),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      isMaintenance ? 'MAINTENANCE ACTIVE' : 'PROD LIVE',
                                      style: TextStyle(
                                        color: isMaintenance ? Colors.amber : const Color(0xFF9CA3AF),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('Database: $dbStatus (${dbLatency}ms) • Last checked: $timestamp', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                        const Divider(height: 16, color: Color(0xFF1F2937)),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Text('Auto-Refresh', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                const SizedBox(width: 4),
                                Switch(
                                  value: _autoRefreshEnabled,
                                  activeThumbColor: FixKaroDesignSystem.successGreen,
                                  onChanged: _toggleAutoRefresh,
                                ),
                              ],
                            ),
                            IconButton(icon: const Icon(Icons.refresh_rounded, color: Color(0xFF9CA3AF)), onPressed: _loadTelemetry),
                          ],
                        ),
                      ],
                    )
                  : Row(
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
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 10,
                                runSpacing: 4,
                                children: [
                                  Text('System Status: $overall', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isMaintenance ? Colors.amber.withValues(alpha: 0.2) : const Color(0xFF1F2937),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      isMaintenance ? 'MAINTENANCE ACTIVE' : 'PROD LIVE',
                                      style: TextStyle(
                                        color: isMaintenance ? Colors.amber : const Color(0xFF9CA3AF),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('Database: $dbStatus (${dbLatency}ms) • Last checked: $timestamp', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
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
            );
          },
        ),
        const SizedBox(height: 24),

        const Text('Core Subsystems & Gateway Integrations', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        // Subsystems Grid
        LayoutBuilder(
          builder: (ctx, constraints) {
            final crossAxisCount = constraints.maxWidth > 900 ? 4 : (constraints.maxWidth > 600 ? 2 : 1);
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.8,
              children: [
                _buildServiceCard('Backend Node.js API', backendStatus, 'Uptime: ${uptimeSecs}s • Mem: ${memoryMb}MB', Icons.dns_rounded),
                _buildServiceCard('PostgreSQL Database', dbStatus, 'Latency: ${dbLatency}ms • ACID Pool Active', Icons.storage_rounded),
                _buildServiceCard('Payment Gateway', pgStatus, 'Razorpay & Cashfree Webhooks Live', Icons.credit_score_rounded),
                _buildServiceCard('Notification / FCM', fcmStatus, 'Firebase Messaging Engine Active', Icons.notifications_active_rounded),
              ],
            );
          },
        ),
        const SizedBox(height: 24),

        const Text('Real-Time Reliability Metrics', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        LayoutBuilder(
          builder: (ctx, constraints) {
            final isNarrow = constraints.maxWidth < 600;
            if (isNarrow) {
              return Column(
                children: [
                  _buildMetricTile('API Error Rate', '$apiErrorRate%', Icons.bug_report_rounded, apiErrorRate > 2 ? Colors.amber : const Color(0xFF10B981)),
                  const SizedBox(height: 10),
                  _buildMetricTile('Failed Jobs (DLQ)', '$failedJobs', Icons.running_with_errors_rounded, failedJobs > 0 ? FixKaroDesignSystem.errorRose : const Color(0xFF10B981)),
                  const SizedBox(height: 10),
                  _buildMetricTile('Service Maintenance', isMaintenance ? 'ON' : 'OFF', Icons.build_circle_rounded, isMaintenance ? Colors.amber : const Color(0xFF3B82F6)),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: _buildMetricTile('API Error Rate', '$apiErrorRate%', Icons.bug_report_rounded, apiErrorRate > 2 ? Colors.amber : const Color(0xFF10B981))),
                const SizedBox(width: 12),
                Expanded(child: _buildMetricTile('Failed Jobs (DLQ)', '$failedJobs', Icons.running_with_errors_rounded, failedJobs > 0 ? FixKaroDesignSystem.errorRose : const Color(0xFF10B981))),
                const SizedBox(width: 12),
                Expanded(child: _buildMetricTile('Service Maintenance', isMaintenance ? 'ON' : 'OFF', Icons.build_circle_rounded, isMaintenance ? Colors.amber : const Color(0xFF3B82F6))),
              ],
            );
          },
        ),
        const SizedBox(height: 24),

        // Recent Critical Errors
        const Text('Recent Critical System Events (Sanitized)', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        recentErrors.isEmpty
            ? const FixKaroEmptyState(
                title: 'No Critical Errors Recorded',
                description: 'System log is clean. Zero unhandled 5xx exceptions or credential leaks.',
              )
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: recentErrors.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
                itemBuilder: (ctx, idx) {
                  final err = recentErrors[idx];
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 18),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            err['message']?.toString() ?? 'Internal system exception',
                            style: const TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ),
                        Text(
                          err['timestamp']?.toString().split('T').last.substring(0, 8) ?? '',
                          style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildServiceCard(String name, String status, String subtitle, IconData icon) {
    Color statusColor = FixKaroDesignSystem.successGreen;
    if (status == 'DEGRADED') statusColor = Colors.amber;
    if (status == 'DOWN') statusColor = FixKaroDesignSystem.errorRose;
    if (status == 'UNKNOWN' || status == 'NOT_CONFIGURED') statusColor = const Color(0xFF9CA3AF);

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
              Expanded(
                child: Row(
                  children: [
                    Icon(icon, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FixKaroStatusBadge(label: status, color: statusColor),
            ],
          ),
          Text(subtitle, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
        ],
      ),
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
