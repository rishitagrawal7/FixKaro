import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/widgets/admin_editorial_widgets.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminOpsCommandView extends StatefulWidget {
  const AdminOpsCommandView({super.key});

  @override
  State<AdminOpsCommandView> createState() => _AdminOpsCommandViewState();
}

class _AdminOpsCommandViewState extends State<AdminOpsCommandView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _commandData;
  List<Map<String, dynamic>> _alerts = [];
  int _unassignedCount = 0;
  int _pendingKycCount = 0;
  int _pendingPayoutsCount = 0;
  int _dlqCount = 0;
  int _openDisputesCount = 0;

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
        _repository.fetchOpsCommandFeed(),
        _repository.fetchOpsAlerts(),
        _repository.fetchBookings(status: 'CONFIRMED'),
        _repository.fetchKycQueue(status: 'PENDING'),
        _repository.fetchPayouts(),
        _repository.fetchCacheQueueManagementDashboard(),
        _repository.fetchDisputes(),
      ]);

      if (!mounted) return;

      final unassigned = results[2] as List<Map<String, dynamic>>? ?? [];
      final kycDocs = results[3] as List<Map<String, dynamic>>? ?? [];
      final payouts = results[4] as List<Map<String, dynamic>>? ?? [];
      final queueDash = results[5] as Map<String, dynamic>? ?? {};
      final disputes = results[6] as List<Map<String, dynamic>>? ?? [];

      setState(() {
        _isLoading = false;
        _commandData = results[0] as Map<String, dynamic>?;
        _alerts = (results[1] as List<Map<String, dynamic>>?) ?? [];
        _unassignedCount = unassigned.length;
        _pendingKycCount = kycDocs.length;
        _pendingPayoutsCount = payouts.where((p) => p['status'] == 'PROCESSING').length;
        _dlqCount = (queueDash['metrics']?['deadLetterQueueSize'] as num?)?.toInt() ?? 0;
        _openDisputesCount = disputes.where((d) => d['status'] == 'OPEN' || d['status'] == 'IN_PROGRESS').length;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load real-time operational telemetry.';
        });
      }
    }
  }

  Future<void> _acknowledgeAlert(String id) async {
    final success = await _repository.acknowledgeOpsAlert(id);
    if (success) _loadData();
  }

  Future<void> _resolveAlert(String id) async {
    final success = await _repository.resolveOpsAlert(id);
    if (success) _loadData();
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
            Text(_errorMessage!, style: const TextStyle(color: Colors.white)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final feed = (_commandData?['activityFeed'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        children: [
          // ─── EDITORIAL HEADER ──────────────────────────────────────
          AdminEditorialHeader(
            eyebrow: 'FIXKARO / OPERATIONS',
            title: 'Operations Command Center',
            subtitle: 'Real-time operational KPI cards, dispatch tracking & system telemetry',
            statusBadgeText: 'LIVE TELEMETRY',
            action: IconButton(
              icon: const Icon(Icons.refresh_rounded, color: AdminEditorialTheme.textPrimary),
              onPressed: _loadData,
              tooltip: 'Refresh Telemetry',
            ),
          ),

          // ─── OPERATIONAL KPI SUMMARY CARDS ─────────────────────────
          LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth > 1100 ? 3 : (constraints.maxWidth > 700 ? 2 : 1);
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 1.75,
                children: [
                  AdminMetricCard(
                    label: 'Unassigned Bookings',
                    value: '$_unassignedCount',
                    trend: _unassignedCount > 0 ? 'Action required' : 'Fully assigned',
                    trendIsPositive: _unassignedCount == 0,
                    icon: Icons.assignment_late_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Pending KYC',
                    value: '$_pendingKycCount',
                    trend: _pendingKycCount > 0 ? 'Verification queue' : 'Up to date',
                    trendIsPositive: _pendingKycCount == 0,
                    icon: Icons.badge_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Pending Payouts',
                    value: '$_pendingPayoutsCount',
                    trend: 'Processing ledger',
                    trendIsPositive: true,
                    icon: Icons.account_balance_wallet_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Dead-Letter (DLQ)',
                    value: '$_dlqCount',
                    trend: _dlqCount > 0 ? 'Failed queue jobs' : 'Queue clean',
                    trendIsPositive: _dlqCount == 0,
                    icon: Icons.running_with_errors_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Open Disputes',
                    value: '$_openDisputesCount',
                    trend: _openDisputesCount > 0 ? 'Active desk tickets' : 'No open tickets',
                    trendIsPositive: _openDisputesCount == 0,
                    icon: Icons.gavel_rounded,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),

          // Critical Alerts Section
          const Text(
            'CRITICAL OPERATIONAL ALERTS',
            style: TextStyle(
              color: AdminEditorialTheme.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 12),

          _alerts.isEmpty
              ? const FixKaroEmptyState(title: 'No Operational Alerts', description: 'All dispatch systems operating within normal parameters.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _alerts.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final alt = _alerts[idx];
                    final title = alt['title']?.toString() ?? '';
                    final sev = alt['severity']?.toString() ?? 'HIGH';
                    final status = alt['status']?.toString() ?? 'OPEN';
                    final city = alt['city']?.toString() ?? '';

                    Color sevColor = Colors.amber;
                    if (sev == 'CRITICAL') sevColor = FixKaroDesignSystem.errorRose;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: sevColor, size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: sev, color: sevColor),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: status, color: const Color(0xFF60A5FA)),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text('City: $city • Booking: #${alt['bookingId']}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              ],
                            ),
                          ),
                          if (status == 'OPEN')
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                              onPressed: () => _acknowledgeAlert(alt['id']?.toString() ?? ''),
                              child: const Text('Acknowledge'),
                            ),
                          if (status != 'RESOLVED') ...[
                            const SizedBox(width: 10),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                              onPressed: () => _resolveAlert(alt['id']?.toString() ?? ''),
                              child: const Text('Resolve'),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
          const SizedBox(height: 24),

          // Activity Stream
          const Text('Live Booking Activity Stream', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),

          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: feed.length,
            separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
            itemBuilder: (ctx, idx) {
              final f = feed[idx];
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
                child: Row(
                  children: [
                    const Icon(Icons.bolt_rounded, color: Color(0xFF60A5FA), size: 20),
                    const SizedBox(width: 12),
                    Expanded(child: Text(f['description']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 13))),
                    Text(f['timestamp']?.toString().split('T')[1].substring(0, 5) ?? '', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
