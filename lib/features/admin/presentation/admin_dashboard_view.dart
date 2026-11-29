import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/widgets/admin_editorial_widgets.dart';
import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_shell.dart';

class AdminDashboardView extends StatefulWidget {
  const AdminDashboardView({
    super.key,
    this.initialData,
    this.initialTodayData,
    this.onNavigate,
  });

  final Map<String, dynamic>? initialData;
  final Map<String, dynamic>? initialTodayData;
  final void Function(AdminNavSection)? onNavigate;

  @override
  State<AdminDashboardView> createState() => _AdminDashboardViewState();
}

class _AdminDashboardViewState extends State<AdminDashboardView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _dashboardData;
  Map<String, dynamic>? _todayData;
  String? _todayError;
  bool _todayLoading = true;
  List<Map<String, dynamic>> _alerts = [];
  String _selectedFilter = 'ALL_TIME';

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _dashboardData = widget.initialData;
      if (widget.initialData!['alerts'] is List) {
        _alerts = (widget.initialData!['alerts'] as List).map((a) => Map<String, dynamic>.from(a as Map)).toList();
      }
      _isLoading = false;
    } else {
      _loadDashboard();
    }
    if (widget.initialTodayData != null) {
      _todayData = widget.initialTodayData;
      _todayLoading = false;
    } else {
      _loadToday();
    }
  }

  Future<void> _loadToday() async {
    setState(() {
      _todayLoading = true;
      _todayError = null;
    });
    final data = await _repository.fetchAdminToday();
    if (!mounted) return;
    setState(() {
      _todayLoading = false;
      _todayData = data;
      _todayError = data == null
          ? (_repository.lastAdminTodayError ?? 'Failed to load Today summary.')
          : null;
    });
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = _dashboardData == null; // spinner only on first load
      _errorMessage = null;
    });

    try {
      final data = await _repository.fetchDashboard(filter: _selectedFilter);
      try {
        final alertsRes = await _repository.fetchAdminAlerts();
        if (mounted && alertsRes != null && alertsRes['alerts'] is List) {
          setState(() {
            _alerts = (alertsRes['alerts'] as List).map((a) => Map<String, dynamic>.from(a as Map)).toList();
          });
        }
      } catch (_) {}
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

  Widget _buildAlertsPanel() {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminEditorialTheme.surface,
        borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusMd),
        border: Border.all(
          color: _alerts.isNotEmpty ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.35) : AdminEditorialTheme.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: _alerts.isNotEmpty ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.brandGold,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Operations Alerts',
                    style: TextStyle(
                      color: AdminEditorialTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _alerts.isNotEmpty ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.15) : FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _alerts.isNotEmpty ? '${_alerts.length} Active' : 'Normal',
                  style: TextStyle(
                    color: _alerts.isNotEmpty ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_alerts.isEmpty)
            const Text(
              'All systems normal. No low ratings (< 3★), failed payments, KYC pending over 24h, or SLA breaches detected.',
              style: TextStyle(color: AdminEditorialTheme.textSecondary, fontSize: 13),
            )
          else
            Column(
              children: _alerts.map((alert) {
                final isCritical = alert['severity'] == 'CRITICAL' || alert['type'] == 'PAYMENT_FAILED' || alert['type'] == 'REFUND_FAILED';
                final color = isCritical ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.warningAmber;
                AdminNavSection targetSection;
                switch (alert['type']) {
                  case 'LOW_RATING':
                    targetSection = AdminNavSection.workers;
                    break;
                  case 'PAYMENT_FAILED':
                    targetSection = AdminNavSection.payments;
                    break;
                  case 'REFUND_FAILED':
                    targetSection = AdminNavSection.payments;
                    break;
                  case 'KYC_OVERDUE':
                    targetSection = AdminNavSection.kyc;
                    break;
                  default:
                    targetSection = AdminNavSection.bookings;
                }
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onNavigate?.call(targetSection),
                  child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: color.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        alert['type'] == 'LOW_RATING'
                            ? Icons.star_border_purple500_rounded
                            : alert['type'] == 'PAYMENT_FAILED'
                                ? Icons.credit_card_off_rounded
                                : alert['type'] == 'REFUND_FAILED'
                                    ? Icons.money_off_rounded
                                    : alert['type'] == 'KYC_OVERDUE'
                                        ? Icons.access_time_rounded
                                        : Icons.timer_off_outlined,
                        color: color,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              alert['title']?.toString() ?? 'Alert',
                              style: TextStyle(
                                color: color,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              alert['message']?.toString() ?? '',
                              style: const TextStyle(
                                color: AdminEditorialTheme.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildTodaySummary() {
    final today = _todayData ?? const <String, dynamic>{};
    final metrics = <({
      String label,
      String key,
      IconData icon,
      AdminNavSection section,
      bool rupees,
    })>[
      (label: 'Bookings Today', key: 'bookingsToday', icon: Icons.today_rounded, section: AdminNavSection.bookings, rupees: false),
      (label: 'Unassigned', key: 'unassignedBookings', icon: Icons.person_search_rounded, section: AdminNavSection.dispatchBoard, rupees: false),
      (label: 'Late Jobs', key: 'lateBookings', icon: Icons.schedule_rounded, section: AdminNavSection.dispatchBoard, rupees: false),
      (label: 'Workers Online', key: 'onlineWorkers', icon: Icons.engineering_rounded, section: AdminNavSection.workers, rupees: false),
      (label: 'Open SOS', key: 'openSos', icon: Icons.sos_rounded, section: AdminNavSection.issuesEscalations, rupees: false),
      (label: 'Failed Refunds', key: 'failedRefunds', icon: Icons.money_off_rounded, section: AdminNavSection.payments, rupees: false),
      (label: 'Cash Due', key: 'cashDuePaise', icon: Icons.account_balance_wallet_rounded, section: AdminNavSection.cashCollection, rupees: true),
      (label: 'Pending KYC', key: 'pendingKyc', icon: Icons.verified_user_rounded, section: AdminNavSection.kyc, rupees: false),
      (label: 'SLA Breaches', key: 'ticketsBreachingSla', icon: Icons.support_agent_rounded, section: AdminNavSection.supportInbox, rupees: false),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminEditorialTheme.surface,
        borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusMd),
        border: Border.all(color: AdminEditorialTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Today at a glance',
                  style: TextStyle(
                    color: AdminEditorialTheme.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (_todayData?['date'] != null)
                Text(
                  _todayData!['date'].toString(),
                  style: const TextStyle(
                    color: AdminEditorialTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_todayLoading)
            const LinearProgressIndicator()
          else if (_todayError != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _todayError!,
                    style: const TextStyle(
                      color: AdminEditorialTheme.textSecondary,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _loadToday,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900
                    ? 5
                    : constraints.maxWidth >= 560
                        ? 3
                        : 2;
                const spacing = 8.0;
                final width =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: metrics.map((metric) {
                    final value = (today[metric.key] as num?) ?? 0;
                    final displayValue = metric.rupees
                        ? '₹${(value / 100).toStringAsFixed(2)}'
                        : value.toStringAsFixed(0);
                    return SizedBox(
                      width: width,
                      child: Material(
                        color: AdminEditorialTheme.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => widget.onNavigate?.call(metric.section),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  metric.icon,
                                  color: FixKaroDesignSystem.brandGold,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        displayValue,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color:
                                              AdminEditorialTheme.textPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        metric.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color:
                                              AdminEditorialTheme.textSecondary,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

    @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                color: FixKaroDesignSystem.errorRose,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: const TextStyle(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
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
      onRefresh: () async {
        await Future.wait([_loadDashboard(), _loadToday()]);
      },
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

          // ─── OPERATIONS ALERTS PANEL (Phase 2.5) ────────────────────────
          _buildAlertsPanel(),
          _buildTodaySummary(),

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
                    trend: null, // No prior-period data available yet
                    trendIsPositive: true,
                    icon: Icons.currency_rupee_rounded,
                  ),
                  AdminMetricCard(
                    label: 'Active Bookings',
                    value: '$activeBookings',
                    trend: 'Dispatched live',
                    trendIsPositive: true,
                    icon: Icons.assignment_rounded,
                    onTap: () => widget.onNavigate?.call(AdminNavSection.bookings),
                  ),
                  AdminMetricCard(
                    label: 'Active Workers',
                    value: '$activeWorkers',
                    trend: 'On-duty capacity',
                    trendIsPositive: true,
                    icon: Icons.engineering_rounded,
                    onTap: () => widget.onNavigate?.call(AdminNavSection.workers),
                  ),
                  AdminMetricCard(
                    label: 'Total Customers',
                    value: '$totalCustomers',
                    trend: 'Registered accounts',
                    trendIsPositive: true,
                    icon: Icons.people_alt_rounded,
                    onTap: () => widget.onNavigate?.call(AdminNavSection.customers),
                  ),
                  AdminMetricCard(
                    label: 'Pending KYC',
                    value: '$pendingKyc',
                    trend: pendingKyc > 0
                        ? 'Requires verification'
                        : 'Fully verified',
                    trendIsPositive: pendingKyc == 0,
                    icon: Icons.verified_user_rounded,
                    onTap: () => widget.onNavigate?.call(AdminNavSection.kyc),
                  ),
                  AdminMetricCard(
                    label: 'Open Disputes',
                    value: '$openDisputes',
                    trend: openDisputes > 0 ? 'Action required' : 'All clear',
                    trendIsPositive: openDisputes == 0,
                    icon: Icons.support_agent_rounded,
                    onTap: () => widget.onNavigate?.call(AdminNavSection.issuesEscalations),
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
                      onTap: () => widget.onNavigate?.call(AdminNavSection.kyc),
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
                      onTap: () => widget.onNavigate?.call(AdminNavSection.issuesEscalations),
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
                      onTap: () => widget.onNavigate?.call(AdminNavSection.payments),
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
            onPressed: () => widget.onNavigate?.call(AdminNavSection.dispatchBoard),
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
    Color color, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Row(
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
      ),
    );
  }
}
