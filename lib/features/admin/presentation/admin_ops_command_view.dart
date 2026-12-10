import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/widgets/admin_editorial_widgets.dart';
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

  // Filter state
  String _selectedDate = '';
  String _selectedStatus = 'ALL';
  String _selectedServiceId = 'ALL';
  String _selectedArea = 'ALL';
  String? _selectedKpiKey;

  // Authoritative Telemetry Data
  Map<String, dynamic> _kpis = {
    'bookingsToday': 0,
    'pendingUnassigned': 0,
    'activeJobs': 0,
    'completedJobs': 0,
    'cancellations': 0,
    'workersOnline': 0,
    'paymentFailures': 0,
    'urgentCases': 0,
  };
  List<Map<String, dynamic>> _records = [];
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _areas = [];

  @override
  void initState() {
    super.initState();
    _loadCommandCenter();
  }

  Future<void> _loadCommandCenter() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchOperationsCommandCenter(
        date: _selectedDate.isNotEmpty ? _selectedDate : null,
        status: _selectedStatus != 'ALL' ? _selectedStatus : null,
        serviceId: _selectedServiceId != 'ALL' ? _selectedServiceId : null,
        area: _selectedArea != 'ALL' ? _selectedArea : null,
        kpi: _selectedKpiKey,
      );

      if (!mounted) return;

      if (res != null) {
        setState(() {
          _isLoading = false;
          _kpis = Map<String, dynamic>.from(res['kpis'] ?? _kpis);
          _records = List<Map<String, dynamic>>.from(
            (res['records'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
          );
          _services = List<Map<String, dynamic>>.from(
            (res['services'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
          );
          _areas = List<Map<String, dynamic>>.from(
            (res['areas'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
          );
        });
      } else {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load real-time operational command center data.';
        });
      }
    }
  }

  void _onKpiSelected(String kpiKey) {
    setState(() {
      if (_selectedKpiKey == kpiKey) {
        _selectedKpiKey = null; // Toggle off
      } else {
        _selectedKpiKey = kpiKey;
      }
    });
    _loadCommandCenter();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isNotEmpty ? (DateTime.tryParse(_selectedDate) ?? now) : now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1),
      builder: (ctx, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFF2563EB),
            surface: Color(0xFF1E293B),
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      final y = picked.year.toString().padLeft(4, '0');
      final m = picked.month.toString().padLeft(2, '0');
      final d = picked.day.toString().padLeft(2, '0');
      setState(() => _selectedDate = '$y-$m-$d');
      _loadCommandCenter();
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadCommandCenter,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        children: [
          // ─── HEADER ────────────────────────────────────────────────────────
          AdminEditorialHeader(
            eyebrow: 'FIXKARO / OPERATIONS',
            title: 'Operations Command Center',
            subtitle: 'Real-time authoritative operational KPIs, dispatch tracking & incident triage',
            statusBadgeText: 'LIVE TELEMETRY',
            action: IconButton(
              icon: const Icon(Icons.refresh_rounded, color: AdminEditorialTheme.textPrimary),
              onPressed: _loadCommandCenter,
              tooltip: 'Refresh Command Center',
            ),
          ),

          // ─── FILTER BAR ────────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Date filter button
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF475569)),
                  ),
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(_selectedDate.isEmpty ? 'Today (All Day)' : _selectedDate),
                  onPressed: _pickDate,
                ),
                if (_selectedDate.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16, color: Colors.grey),
                    tooltip: 'Clear Date Filter',
                    onPressed: () {
                      setState(() => _selectedDate = '');
                      _loadCommandCenter();
                    },
                  ),

                // Status Filter
                DropdownButton<String>(
                  value: _selectedStatus,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                    DropdownMenuItem(value: 'CONFIRMED', child: Text('Confirmed')),
                    DropdownMenuItem(value: 'ASSIGNING_WORKER', child: Text('Assigning Worker')),
                    DropdownMenuItem(value: 'ASSIGNED', child: Text('Assigned')),
                    DropdownMenuItem(value: 'WORK_IN_PROGRESS', child: Text('In Progress')),
                    DropdownMenuItem(value: 'COMPLETED', child: Text('Completed')),
                    DropdownMenuItem(value: 'CANCELLED', child: Text('Cancelled')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedStatus = val);
                      _loadCommandCenter();
                    }
                  },
                ),

                // Service Filter
                DropdownButton<String>(
                  value: _selectedServiceId,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  underline: const SizedBox(),
                  items: [
                    const DropdownMenuItem(value: 'ALL', child: Text('All Services')),
                    ..._services.map(
                      (s) => DropdownMenuItem(
                        value: s['id']?.toString() ?? '',
                        child: Text(s['title']?.toString() ?? 'Service'),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedServiceId = val);
                      _loadCommandCenter();
                    }
                  },
                ),

                // Area Filter
                DropdownButton<String>(
                  value: _selectedArea,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  underline: const SizedBox(),
                  items: [
                    const DropdownMenuItem(value: 'ALL', child: Text('All Areas')),
                    ..._areas.map(
                      (a) => DropdownMenuItem(
                        value: a['city']?.toString() ?? a['name']?.toString() ?? '',
                        child: Text('${a['city'] ?? a['name']}'),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedArea = val);
                      _loadCommandCenter();
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ─── 8 OPERATIONAL KPI CARDS ───────────────────────────────────────
          LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth > 1200 ? 4 : (constraints.maxWidth > 700 ? 2 : 1);
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 2.1,
                children: [
                  _buildInteractiveKpiCard(
                    title: 'Bookings Today',
                    count: _kpis['bookingsToday'] ?? 0,
                    kpiKey: 'BOOKINGS_TODAY',
                    icon: Icons.calendar_today_rounded,
                    accentColor: const Color(0xFF38BDF8),
                  ),
                  _buildInteractiveKpiCard(
                    title: 'Pending Unassigned',
                    count: _kpis['pendingUnassigned'] ?? 0,
                    kpiKey: 'PENDING_UNASSIGNED',
                    icon: Icons.assignment_late_rounded,
                    accentColor: const Color(0xFFFBBF24),
                  ),
                  _buildInteractiveKpiCard(
                    title: 'Active Jobs',
                    count: _kpis['activeJobs'] ?? 0,
                    kpiKey: 'ACTIVE_JOBS',
                    icon: Icons.run_circle_rounded,
                    accentColor: const Color(0xFF34D399),
                  ),
                  _buildInteractiveKpiCard(
                    title: 'Completed Jobs',
                    count: _kpis['completedJobs'] ?? 0,
                    kpiKey: 'COMPLETED',
                    icon: Icons.check_circle_rounded,
                    accentColor: FixKaroDesignSystem.successGreen,
                  ),
                  _buildInteractiveKpiCard(
                    title: 'Cancellations',
                    count: _kpis['cancellations'] ?? 0,
                    kpiKey: 'CANCELLATIONS',
                    icon: Icons.cancel_rounded,
                    accentColor: FixKaroDesignSystem.errorRose,
                  ),
                  _buildInteractiveKpiCard(
                    title: 'Workers Online',
                    count: _kpis['workersOnline'] ?? 0,
                    kpiKey: 'WORKERS_ONLINE',
                    icon: Icons.person_pin_rounded,
                    accentColor: const Color(0xFF818CF8),
                  ),
                  _buildInteractiveKpiCard(
                    title: 'Payment Failures',
                    count: _kpis['paymentFailures'] ?? 0,
                    kpiKey: 'PAYMENT_FAILURES',
                    icon: Icons.credit_card_off_rounded,
                    accentColor: Colors.deepOrangeAccent,
                  ),
                  _buildInteractiveKpiCard(
                    title: 'Urgent / Replacement',
                    count: _kpis['urgentCases'] ?? 0,
                    kpiKey: 'URGENT',
                    icon: Icons.warning_amber_rounded,
                    accentColor: Colors.amberAccent,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),

          // ─── FILTERED OPERATIONAL RECORDS LIST ─────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _selectedKpiKey != null
                    ? 'RECORDS FOR: $_selectedKpiKey (${_records.length})'
                    : 'LIVE OPERATIONAL RECORDS (${_records.length})',
                style: const TextStyle(
                  color: AdminEditorialTheme.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              if (_selectedKpiKey != null)
                TextButton.icon(
                  icon: const Icon(Icons.clear_rounded, size: 14),
                  label: const Text('Reset KPI Filter'),
                  onPressed: () {
                    setState(() => _selectedKpiKey = null);
                    _loadCommandCenter();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (_isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_errorMessage != null)
            FixKaroEmptyState(
              title: 'Command Center Telemetry Error',
              description: _errorMessage!,
            )
          else if (_records.isEmpty)
            const FixKaroEmptyState(
              title: 'No Matching Operational Records',
              description: 'No bookings or dispatch tasks match the selected operational filters.',
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _records.length,
              separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
              itemBuilder: (ctx, idx) {
                final rec = _records[idx];
                final ref = rec['bookingReference']?.toString() ?? 'BK-REF';
                final service = rec['serviceTitle']?.toString() ?? 'Home Service';
                final customer = rec['customerName']?.toString() ?? 'Customer';
                final status = rec['status']?.toString() ?? 'CONFIRMED';
                final rupees = rec['totalRupees']?.toString() ?? '0';
                final isUrgent = rec['isUrgent'] == true;

                Color statusColor = const Color(0xFF38BDF8);
                if (status == 'COMPLETED') statusColor = FixKaroDesignSystem.successGreen;
                if (status == 'CANCELLED') statusColor = FixKaroDesignSystem.errorRose;
                if (status == 'CONFIRMED') statusColor = const Color(0xFFFBBF24);

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isUrgent ? Colors.amber : const Color(0xFF1F2937),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isUrgent ? Icons.priority_high_rounded : Icons.confirmation_number_rounded,
                        color: isUrgent ? Colors.amber : const Color(0xFF64748B),
                        size: 24,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '#$ref',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FixKaroStatusBadge(label: status, color: statusColor),
                                if (isUrgent) ...[
                                  const SizedBox(width: 6),
                                  const FixKaroStatusBadge(label: 'URGENT', color: Colors.amber),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$service • Customer: $customer • City: ${rec['addressCity'] ?? 'Bangalore'}',
                              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '₹$rupees',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildInteractiveKpiCard({
    required String title,
    required dynamic count,
    required String kpiKey,
    required IconData icon,
    required Color accentColor,
  }) {
    final isSelected = _selectedKpiKey == kpiKey;

    return InkWell(
      onTap: () => _onKpiSelected(kpiKey),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? accentColor.withValues(alpha: 0.15) : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? accentColor : const Color(0xFF334155),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: accentColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isSelected ? Colors.white : const Color(0xFF94A3B8),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$count',
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
              color: isSelected ? accentColor : const Color(0xFF64748B),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
