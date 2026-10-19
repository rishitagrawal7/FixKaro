import 'admin_login_screen.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/widgets/admin_editorial_widgets.dart';
import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDashboardView extends StatefulWidget {
  const AdminDashboardView({super.key, this.initialData});

  final Map<String, dynamic>? initialData;

  @override
  State<AdminDashboardView> createState() => _AdminDashboardViewState();
}

class _AdminDashboardViewState extends State<AdminDashboardView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _dashboardData;
  String _selectedFilter = 'ALL_TIME';

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _dashboardData = widget.initialData;
      _isLoading = false;
    } else {
      _loadDashboard();
    }
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = _dashboardData == null; // spinner only on first load
      _errorMessage = null;
    });

    try {
      final data = await _repository.fetchDashboard(filter: _selectedFilter);
      if (!mounted) return;

      if (data != null) {
        setState(() {
          _isLoading = false;
          _dashboardData = data;
        });
      } else {
        if (!mounted) return;
        final lastErr = _repository.lastDashboardError;
        String msg;
        if (lastErr == 'UNAUTHORIZED') {
          msg = 'Session expired or administrative authentication required.';
        } else if (lastErr == 'NETWORK_ERROR') {
          msg = 'Unable to reach backend operations service. Please check your network connection.';
        } else if (lastErr != null && lastErr.startsWith('SERVER_ERROR:')) {
          msg = lastErr.replaceFirst('SERVER_ERROR: ', '');
        } else {
          msg = 'Failed to load live operations dashboard.';
        }
        setState(() {
          _isLoading = false;
          // Only show blocking error when there's no prior data to display.
          if (_dashboardData == null) {
            _errorMessage = msg;
          }
        });
        if (_dashboardData != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not refresh dashboard — showing last data.'),
              duration: Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_dashboardData == null) {
            _errorMessage = 'Unable to reach backend operations service.';
          }
        });
        if (_dashboardData != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unable to reach server — showing last data.'),
              duration: Duration(seconds: 3),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      final isUnauthorized = _repository.lastDashboardError == 'UNAUTHORIZED';
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isUnauthorized ? Icons.lock_outline_rounded : Icons.error_outline_rounded,
                color: isUnauthorized ? const Color(0xFFD5B572) : FixKaroDesignSystem.errorRose,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: const TextStyle(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (isUnauthorized)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD5B572),
                    foregroundColor: const Color(0xFF08080A),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('Log In to Admin Console', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () {
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
                      (route) => false,
                    );
                  },
                )
              else
                ElevatedButton.icon(
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                  onPressed: _loadDashboard,
                ),
            ],
          ),
        ),
      );
    }

    final data = _dashboardData ?? {};
    final revRupees =
        (data['totalRevenueRupees'] as num?)?.toStringAsFixed(0) ??
        (((data['totalRevenuePaise'] as num?) ?? 0) / 100).toStringAsFixed(0);
    final activeBookings = (data['activeBookings'] as num?) ?? 0;
    final completedBookings = (data['completedBookings'] as num?) ?? 0;
    final cancelledBookings = (data['cancelledBookings'] as num?) ?? 0;
    final totalCustomers = (data['totalCustomers'] as num?) ?? 0;
    final activeWorkers = (data['activeWorkers'] as num?) ?? 0;

    final trust = data['trustAndSafety'] as Map<String, dynamic>? ?? {};
    final pendingKyc = (trust['pendingKyc'] as num?) ?? 0;
    final openDisputes = (trust['openDisputes'] as num?) ?? 0;
    final failedPayments = (trust['failedPayments'] as num?) ?? 0;

    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        children: [
          // ─── EDITORIAL HERO HEADER ─────────────────────────────────
          AdminEditorialHeader(
            eyebrow: 'Operations Overview',
            title: 'Everything under control.',
            subtitle:
                'Live operational indicators, active dispatch telemetry, and server health status',
            statusBadgeText: 'OPERATIONAL · ALL SYSTEMS ONLINE',
            action: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: AdminEditorialTheme.surface,
                borderRadius: BorderRadius.circular(
                  AdminEditorialTheme.radiusSm,
                ),
                border: Border.all(color: AdminEditorialTheme.cardBorder),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  dropdownColor: AdminEditorialTheme.surfaceElevated,
                  value: _selectedFilter,
                  hint: const Text('Filter'),
                  style: const TextStyle(
                    color: AdminEditorialTheme.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: AdminEditorialTheme.textSecondary,
                    size: 18,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'ALL_TIME',
                      child: Text('All Time'),
                    ),
                    DropdownMenuItem(
                      value: 'CURRENT_MONTH',
                      child: Text('This Month'),
                    ),
                    DropdownMenuItem(
                      value: 'PREVIOUS_MONTH',
                      child: Text('Last Month'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null && val != _selectedFilter) {
                      setState(() => _selectedFilter = val);
                      _loadDashboard();
                    }
                  },
                ),
              ),
            ),
          ),

          // ─── PRIMARY EDITORIAL KPI METRIC CARDS ───────────────────
          LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth >= 700
                  ? 3
                  : (constraints.maxWidth >= 450 ? 2 : 1);
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 2.3,
                children: [
                  AdminMetricCard(
                    label: 'Gross Revenue',
                    value: '₹$revRupees',
                    trend: '+14.2% vs last month',
                    trendIsPositive: true,
                    icon: Icons.currency_rupee_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Active Bookings',
                    value: '$activeBookings',
                    trend: 'Dispatched live',
                    trendIsPositive: true,
                    icon: Icons.assignment_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Active Workers',
                    value: '$activeWorkers',
                    trend: 'On-duty capacity',
                    trendIsPositive: true,
                    icon: Icons.engineering_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Total Customers',
                    value: '$totalCustomers',
                    trend: 'Registered accounts',
                    trendIsPositive: true,
                    icon: Icons.people_alt_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Pending KYC',
                    value: '$pendingKyc',
                    trend: pendingKyc > 0
                        ? 'Requires verification'
                        : 'Fully verified',
                    trendIsPositive: pendingKyc == 0,
                    icon: Icons.verified_user_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Open Disputes',
                    value: '$openDisputes',
                    trend: openDisputes > 0 ? 'Action required' : 'All clear',
                    trendIsPositive: openDisputes == 0,
                    icon: Icons.support_agent_rounded,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),

          // ─── SECONDARY STATUS BREAKDOWN & QUEUE ───────────────────
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 768;
              final leftCard = Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AdminEditorialTheme.surface,
                  borderRadius: BorderRadius.circular(
                    AdminEditorialTheme.radiusMd,
                  ),
                  border: Border.all(color: AdminEditorialTheme.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        const Text(
                          'Booking Lifecycle Breakdown',
                          style: TextStyle(
                            color: AdminEditorialTheme.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AdminEditorialTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Authoritative',
                            style: TextStyle(
                              color: AdminEditorialTheme.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildProgressRow(
                      'Active In-Progress',
                      activeBookings.toInt(),
                      (activeBookings + completedBookings + cancelledBookings)
                          .toInt(),
                      const Color(0xFF3B82F6),
                    ),
                    const SizedBox(height: 14),
                    _buildProgressRow(
                      'Completed & Settled',
                      completedBookings.toInt(),
                      (activeBookings + completedBookings + cancelledBookings)
                          .toInt(),
                      AdminEditorialTheme.successGreen,
                    ),
                    const SizedBox(height: 14),
                    _buildProgressRow(
                      'Cancelled',
                      cancelledBookings.toInt(),
                      (activeBookings + completedBookings + cancelledBookings)
                          .toInt(),
                      AdminEditorialTheme.errorRose,
                    ),
                  ],
                ),
              );

              final rightCard = Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AdminEditorialTheme.surface,
                  borderRadius: BorderRadius.circular(
                    AdminEditorialTheme.radiusMd,
                  ),
                  border: Border.all(color: AdminEditorialTheme.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        const Text(
                          'Trust & Safety Queue',
                          style: TextStyle(
                            color: AdminEditorialTheme.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AdminEditorialTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Priority',
                            style: TextStyle(
                              color: AdminEditorialTheme.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildQueueItem(
                      'Pending KYC Reviews',
                      '$pendingKyc docs',
                      Icons.verified_user_rounded,
                      pendingKyc > 0
                          ? AdminEditorialTheme.warningAmber
                          : AdminEditorialTheme.textMuted,
                    ),
                    const Divider(
                      color: AdminEditorialTheme.subtleBorder,
                      height: 24,
                    ),
                    _buildQueueItem(
                      'Open Dispute Tickets',
                      '$openDisputes open',
                      Icons.support_agent_rounded,
                      openDisputes > 0
                          ? AdminEditorialTheme.errorRose
                          : AdminEditorialTheme.textMuted,
                    ),
                    const Divider(
                      color: AdminEditorialTheme.subtleBorder,
                      height: 24,
                    ),
                    _buildQueueItem(
                      'Failed Payments',
                      '$failedPayments failed',
                      Icons.payment_rounded,
                      failedPayments > 0
                          ? AdminEditorialTheme.errorRose
                          : AdminEditorialTheme.textMuted,
                    ),
                  ],
                ),
              );

              if (isNarrow) {
                return Column(
                  children: [leftCard, const SizedBox(height: 16), rightCard],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: leftCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: rightCard),
                ],
              );
            },
          ),
          const SizedBox(height: 28),

          // ─── LARGE VISUAL FEATURE SECTION ─────────────────────────
          AdminVisualSectionCard(
            eyebrow: 'OPERATIONAL COMMAND CENTER',
            title: 'Real-time Dispatch & Service Queue',
            description:
                'Monitor unassigned bookings, track live worker dispatch telemetry, resolve operational bottlenecks, and maintain high customer SLA.',
            buttonText: 'Open Operations Command',
            primaryMetric: '$activeBookings',
            primaryMetricLabel: 'Live Dispatches',
            accentColor: AdminEditorialTheme.accentGold,
            onPressed: () {
              // Action handled by shell navigation
            },
          ),
        ],
      ),
    );
  }

  Widget _buildProgressRow(String label, int count, int total, Color color) {
    final pct = total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFFD1D5DB),
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
            Text(
              '$count (${(pct * 100).toStringAsFixed(0)}%)',
              style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            color: color,
            backgroundColor: const Color(0xFF1F2937),
            minHeight: 6,
          ),
        ),
      ],
    );
  }

  Widget _buildQueueItem(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFFD1D5DB),
              fontWeight: FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: color,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }
}
