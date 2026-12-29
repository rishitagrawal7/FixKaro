import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminMultiCityBranchView extends StatefulWidget {
  const AdminMultiCityBranchView({super.key});

  @override
  State<AdminMultiCityBranchView> createState() => _AdminMultiCityBranchViewState();
}

class _AdminMultiCityBranchViewState extends State<AdminMultiCityBranchView>
    with SingleTickerProviderStateMixin {
  final AdminRepository _repo = AdminRepository();
  late TabController _tabController;

  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _branches = [];
  List<Map<String, dynamic>> _cityComparison = [];
  List<Map<String, dynamic>> _alerts = [];
  String? _selectedCityFilter;
  String? _selectedStatusFilter;

  static const _validStatuses = ['PLANNING', 'READY', 'LIVE', 'PAUSED', 'CLOSED'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final results = await Future.wait([
        _repo.fetchBranchOperatingUnits(city: _selectedCityFilter, status: _selectedStatusFilter),
        _repo.fetchBranchCityComparison(),
        _repo.fetchBranchAlerts(),
      ]);
      if (mounted) {
        setState(() {
          _branches = results[0];
          _cityComparison = results[1];
          _alerts = results[2];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  Color _statusColor(String? status) {
    switch (status) {
      case 'LIVE': return Colors.green.shade600;
      case 'READY': return Colors.blue.shade600;
      case 'PLANNING': return Colors.orange.shade600;
      case 'PAUSED': return Colors.amber.shade700;
      case 'CLOSED': return Colors.grey.shade600;
      default: return Colors.grey;
    }
  }

  Color _severityColor(String? sev) {
    switch (sev) {
      case 'HIGH': return Colors.red.shade600;
      case 'MEDIUM': return Colors.orange.shade600;
      default: return Colors.blue.shade600;
    }
  }

  Color _readinessColor(String? val) {
    switch (val) {
      case 'READY': return Colors.green.shade600;
      case 'WARNING': return Colors.amber.shade700;
      case 'NOT_READY': return Colors.red.shade600;
      default: return Colors.grey;
    }
  }

  String _fmt(dynamic v) {
    if (v == null) return '0';
    final n = (v as num).toInt();
    if (n >= 100000) return '${(n / 100000).toStringAsFixed(1)}L';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  Future<void> _showCreateBranchDialog() async {
    final cityCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final capCtrl = TextEditingController(text: '100');
    final bkCapCtrl = TextEditingController(text: '300');
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Launch New Operating Unit'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: cityCtrl,
                decoration: const InputDecoration(labelText: 'City *', hintText: 'e.g. Noida'),
                validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
              ),
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Branch Name *', hintText: 'e.g. Sector 18 Hub'),
                validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
              ),
              TextFormField(controller: capCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Worker Capacity Target')),
              TextFormField(controller: bkCapCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Booking Capacity Target')),
              TextFormField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Contact Email')),
              TextFormField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Contact Phone')),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              if (!adminNumbersOk(context, whole: {'Worker Capacity Target': capCtrl, 'Booking Capacity Target': bkCapCtrl})) return;
              final result = await _repo.createBranchOperatingUnit(
                city: cityCtrl.text.trim(),
                branchName: nameCtrl.text.trim(),
                capacityTarget: int.parse(capCtrl.text.trim()),
                bookingCapacityTarget: int.parse(bkCapCtrl.text.trim()),
                contactEmail: emailCtrl.text.trim().isNotEmpty ? emailCtrl.text.trim() : null,
                contactPhone: phoneCtrl.text.trim().isNotEmpty ? phoneCtrl.text.trim() : null,
              );
              if (ctx.mounted) Navigator.pop(ctx, result != null);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (created == true) {
      _showSnack('Branch created successfully');
      _loadData();
    }
  }

  Future<void> _showBranchDetail(Map<String, dynamic> branch) async {
    final id = branch['id'] as String;
    final results = await Future.wait([
      _repo.fetchBranchKpiDashboard(id),
      _repo.fetchBranchReadiness(id),
      _repo.fetchBranchCapacityGaps(id),
    ]);
    final kpi = results[0];
    final readiness = results[1];
    final gapsData = results[2];
    final gaps = (gapsData?['gaps'] as List? ?? []).cast<Map<String, dynamic>>();

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, sc) => _BranchDetailSheet(
          branch: kpi ?? branch,
          readiness: readiness,
          gaps: gaps,
          scrollController: sc,
          repo: _repo,
          statusColor: _statusColor,
          readinessColor: _readinessColor,
          severityColor: _severityColor,
          fmtFn: _fmt,
          onRefresh: _loadData,
          onSnack: _showSnack,
        ),
      ),
    );
  }

  void _showSnack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Multi-City & Branch Operations'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(
            icon: const Icon(Icons.add_location_alt_outlined),
            tooltip: 'Launch New Branch',
            onPressed: _showCreateBranchDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Overview'),
            Tab(text: 'City Compare'),
            Tab(text: 'Alerts'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                ]))
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildOverviewTab(),
                    _buildComparisonTab(),
                    _buildAlertsTab(),
                  ],
                ),
    );
  }

  Widget _buildOverviewTab() {
    final allCities = _branches.map((b) => b['city'] as String?).whereType<String>().toSet().toList()..sort();
    final live = _branches.where((b) => b['status'] == 'LIVE').length;
    final planning = _branches.where((b) => b['status'] == 'PLANNING').length;
    final workers = _branches.fold<int>(0, (s, b) => s + ((b['activeWorkers'] as num?)?.toInt() ?? 0));
    final bookings = _branches.fold<int>(0, (s, b) {
      final m = b['metrics'] as Map? ?? {};
      return s + ((m['bookings'] as num?)?.toInt() ?? 0);
    });

    return RefreshIndicator(
      onRefresh: _loadData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(children: [
                const Icon(Icons.filter_list, size: 18),
                const SizedBox(width: 8),
                Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String?>(
                  isExpanded: true,
                  value: _selectedCityFilter,
                  hint: const Text('All Cities'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Cities')),
                    ...allCities.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                  ],
                  onChanged: (v) { setState(() => _selectedCityFilter = v); _loadData(); },
                ))),
                const SizedBox(width: 12),
                Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String?>(
                  isExpanded: true,
                  value: _selectedStatusFilter,
                  hint: const Text('All Statuses'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Statuses')),
                    ..._validStatuses.map((s) => DropdownMenuItem(value: s, child: Text(s))),
                  ],
                  onChanged: (v) { setState(() => _selectedStatusFilter = v); _loadData(); },
                ))),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            _SummaryCard(label: 'LIVE', value: '$live', color: Colors.green),
            const SizedBox(width: 8),
            _SummaryCard(label: 'PLANNING', value: '$planning', color: Colors.orange),
            const SizedBox(width: 8),
            _SummaryCard(label: 'Workers', value: '$workers', color: Colors.blue),
            const SizedBox(width: 8),
            _SummaryCard(label: 'Bookings', value: '$bookings', color: Colors.purple),
          ].map((w) => Expanded(child: w)).toList()),
          const SizedBox(height: 20),
          const Text('Operating Units & Hubs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (_branches.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No branches match the current filter.')))
          else
            ...(_branches.map((b) => _BranchCard(
              branch: b,
              statusColor: _statusColor,
              fmtFn: _fmt,
              onTap: () => _showBranchDetail(b),
            ))),
          const SizedBox(height: 32),
        ]),
      ),
    );
  }

  Widget _buildComparisonTab() {
    if (_cityComparison.isEmpty) {
      return const Center(child: Text('No comparison data available.'));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('City-Wise Performance Comparison', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(Colors.grey.shade100),
            columnSpacing: 20,
            columns: const [
              DataColumn(label: Text('City')),
              DataColumn(label: Text('Branch')),
              DataColumn(label: Text('Status')),
              DataColumn(label: Text('Bookings'), numeric: true),
              DataColumn(label: Text('GMV (Rs)'), numeric: true),
              DataColumn(label: Text('AOV (Rs)'), numeric: true),
              DataColumn(label: Text('Completion%'), numeric: true),
              DataColumn(label: Text('SLA%'), numeric: true),
              DataColumn(label: Text('Rating'), numeric: true),
              DataColumn(label: Text('Util%'), numeric: true),
              DataColumn(label: Text('Repeat%'), numeric: true),
              DataColumn(label: Text('Margin%'), numeric: true),
            ],
            rows: _cityComparison.map((item) {
              final s = item['status'] as String?;
              return DataRow(cells: [
                DataCell(Text(item['city']?.toString() ?? '')),
                DataCell(Text(item['branchName']?.toString() ?? '')),
                DataCell(Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: _statusColor(s).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                  child: Text(s ?? '', style: TextStyle(color: _statusColor(s), fontSize: 11, fontWeight: FontWeight.bold)),
                )),
                DataCell(Text('${item['bookingVolume'] ?? 0}')),
                DataCell(Text('Rs${_fmt(item['gmvRupees'])}')),
                DataCell(Text('Rs${item['aovRupees'] ?? 0}')),
                DataCell(Text('${item['completionRatePct'] ?? 0}%')),
                DataCell(Text('${item['slaPerformancePct'] ?? 0}%')),
                DataCell(Text('${item['customerRating'] ?? 0}')),
                DataCell(Text('${item['workerUtilizationPct'] ?? 0}%')),
                DataCell(Text('${item['repeatCustomerRatePct'] ?? 0}%')),
                DataCell(Text('${item['marginPct'] ?? 0}%')),
              ]);
            }).toList(),
          ),
        ),
      ]),
    );
  }

  Widget _buildAlertsTab() {
    if (_alerts.isEmpty) {
      return const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No city operational alerts at this time.')));
    }
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _alerts.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final alt = _alerts[i];
          final sev = alt['severity'] as String? ?? 'LOW';
          return Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: _severityColor(sev).withValues(alpha: 0.4)),
            ),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: _severityColor(sev).withValues(alpha: 0.15),
                child: Icon(Icons.warning_amber_rounded, color: _severityColor(sev), size: 20),
              ),
              title: Text(alt['message']?.toString() ?? '', style: const TextStyle(fontSize: 13)),
              subtitle: Text('${alt['city']} | ${alt['type']} | $sev', style: const TextStyle(fontSize: 11)),
              trailing: Chip(
                label: Text(sev, style: const TextStyle(fontSize: 11, color: Colors.white)),
                backgroundColor: _severityColor(sev),
                padding: EdgeInsets.zero,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label, value;
  final MaterialColor color;
  const _SummaryCard({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(children: [
        Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color.shade700)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
      ]),
    ),
  );
}

class _BranchCard extends StatelessWidget {
  final Map<String, dynamic> branch;
  final Color Function(String?) statusColor;
  final String Function(dynamic) fmtFn;
  final VoidCallback onTap;

  const _BranchCard({
    required this.branch,
    required this.statusColor,
    required this.fmtFn,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final metrics = branch['metrics'] as Map? ?? {};
    final capacity = (branch['capacityTarget'] as num?)?.toInt() ?? 0;
    final workers = (branch['activeWorkers'] as num?)?.toInt() ?? 0;
    final utilPct = capacity > 0 ? (workers / capacity * 100).round() : 0;
    final status = branch['status'] as String? ?? 'UNKNOWN';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(branch['branchName']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 2),
                Text('${branch['city']} | Launch: ${branch['launchDate'] ?? '-'}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ])),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: statusColor(status).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                child: Text(status, style: TextStyle(color: statusColor(status), fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ]),
            const Divider(height: 20),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _kpiChip('Bookings', '${metrics['bookings'] ?? 0}'),
              _kpiChip('GMV', 'Rs${fmtFn(metrics['gmvRupees'])}'),
              _kpiChip('Rating', '${metrics['customerRating'] ?? 0}'),
              _kpiChip('SLA', '${metrics['slaPerformancePct'] ?? 0}%'),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Text('Workers $workers/$capacity ', style: const TextStyle(fontSize: 12)),
              Expanded(child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: capacity > 0 ? (workers / capacity).clamp(0.0, 1.0) : 0,
                  backgroundColor: Colors.grey.shade200,
                  color: utilPct > 90 ? Colors.red : utilPct > 70 ? Colors.orange : Colors.green,
                  minHeight: 6,
                ),
              )),
              const SizedBox(width: 6),
              Text('$utilPct%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ]),
            if (branch['operatingManagerName'] != null) ...[
              const SizedBox(height: 6),
              Text('Manager: ${branch['operatingManagerName']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _kpiChip(String label, String value) => Column(children: [
    Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
    const SizedBox(height: 2),
    Text(label, style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
  ]);
}

class _BranchDetailSheet extends StatelessWidget {
  final Map<String, dynamic> branch;
  final Map<String, dynamic>? readiness;
  final List<Map<String, dynamic>> gaps;
  final ScrollController scrollController;
  final AdminRepository repo;
  final Color Function(String?) statusColor;
  final Color Function(String?) readinessColor;
  final Color Function(String?) severityColor;
  final String Function(dynamic) fmtFn;
  final VoidCallback onRefresh;
  final void Function(String) onSnack;

  const _BranchDetailSheet({
    required this.branch,
    required this.readiness,
    required this.gaps,
    required this.scrollController,
    required this.repo,
    required this.statusColor,
    required this.readinessColor,
    required this.severityColor,
    required this.fmtFn,
    required this.onRefresh,
    required this.onSnack,
  });

  String get _id => branch['branchId']?.toString() ?? branch['id']?.toString() ?? '';

  @override
  Widget build(BuildContext context) {
    final kpis = branch['kpis'] as Map? ?? branch['metrics'] as Map? ?? {};
    final workforce = branch['workforce'] as Map? ?? {};
    final readinessSummary = branch['readinessSummary'] as Map?;
    final status = branch['status'] as String? ?? 'UNKNOWN';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: ListView(
        controller: scrollController,
        padding: const EdgeInsets.all(20),
        children: [
          Center(child: Container(
            width: 36, height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
          )),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(branch['branchName']?.toString() ?? 'Branch', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              Text(branch['city']?.toString() ?? '', style: TextStyle(color: Colors.grey.shade600)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(color: statusColor(status).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
              child: Text(status, style: TextStyle(color: statusColor(status), fontWeight: FontWeight.bold)),
            ),
          ]),
          if (branch['operatingManagerName'] != null) ...[
            const SizedBox(height: 4),
            Text('Manager: ${branch['operatingManagerName']} (${branch['operatingManagerId'] ?? '-'})',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              icon: const Icon(Icons.person_add, size: 16),
              label: const Text('Assign Manager'),
              onPressed: () => _assignManagerDialog(context),
            )),
            if (branch['operatingManagerId'] != null) ...[
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                icon: const Icon(Icons.person_remove, size: 16),
                label: const Text('Remove Manager'),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () async {
                  final ok = await repo.removeBranchManager(_id);
                  if (context.mounted) Navigator.pop(context);
                  if (ok) { onSnack('Manager removed'); onRefresh(); }
                  else { onSnack('Failed to remove manager'); }
                },
              )),
            ],
          ]),
          const SizedBox(height: 12),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Change Status', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
          Wrap(spacing: 8, runSpacing: 6, children: [
            'PLANNING', 'READY', 'LIVE', 'PAUSED', 'CLOSED'
          ].map((s) => ActionChip(
            label: Text(s),
            backgroundColor: s == status ? statusColor(s).withValues(alpha: 0.2) : null,
            side: BorderSide(color: s == status ? statusColor(s) : Colors.grey.shade300),
            labelStyle: TextStyle(color: s == status ? statusColor(s) : null, fontWeight: s == status ? FontWeight.bold : null),
            onPressed: s == status ? null : () async {
              final ok = await repo.updateBranchStatus(_id, s);
              if (context.mounted) Navigator.pop(context);
              if (ok) { onSnack('Status updated to $s'); onRefresh(); }
              else { onSnack('Failed to update status'); }
            },
          )).toList()),
          const SizedBox(height: 16),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('KPI Dashboard', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
          _KpiGrid(kpis: kpis, fmtFn: fmtFn),
          const SizedBox(height: 16),
          if (workforce.isNotEmpty) ...[
            const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Workforce', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
            Card(child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Row2('Active Workers', '${workforce['activeWorkers'] ?? 0} / ${workforce['capacityTarget'] ?? 0}'),
                _Row2('Available Now', '${workforce['availableWorkers'] ?? 0}'),
                _Row2('Capacity Utilization', '${workforce['capacityUtilizationPct'] ?? 0}%'),
                _Row2('Booking Target', '${workforce['bookingCapacityTarget'] ?? 0}'),
              ]),
            )),
            const SizedBox(height: 16),
          ],
          if (readiness != null) ...[
            const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Launch Readiness Checklist', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
            _ReadinessCard(readiness: readiness!, readinessColor: readinessColor),
            const SizedBox(height: 16),
          ] else if (readinessSummary != null) ...[
            const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Readiness Summary', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
            Card(child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Overall: ${readinessSummary['overallStatus']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('Ready: ${readinessSummary['readyCount']} | Warning: ${readinessSummary['warningCount']} | Not Ready: ${readinessSummary['notReadyCount']}'),
              ]),
            )),
            const SizedBox(height: 16),
          ],
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Capacity Gaps (${gaps.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
          if (gaps.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No capacity gaps detected.')))
          else
            ...gaps.map((g) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: severityColor(g['severity'] as String?).withValues(alpha: 0.4)),
              ),
              child: ListTile(
                dense: true,
                leading: Icon(Icons.warning_amber_rounded, color: severityColor(g['severity'] as String?)),
                title: Text(g['message']?.toString() ?? '', style: const TextStyle(fontSize: 13)),
                subtitle: Text('${g['type']} | Severity: ${g['severity']}', style: const TextStyle(fontSize: 11)),
              ),
            )),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<void> _assignManagerDialog(BuildContext context) async {
    final idCtrl = TextEditingController(text: branch['operatingManagerId']?.toString() ?? '');
    final nameCtrl = TextEditingController(text: branch['operatingManagerName']?.toString() ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Branch Manager'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: idCtrl, decoration: const InputDecoration(labelText: 'Manager User ID *')),
          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Manager Name')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (idCtrl.text.isEmpty) return;
              final ok = await repo.assignBranchManager(
                _id,
                idCtrl.text.trim(),
                operatingManagerName: nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : null,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (ok) { onSnack('Manager assigned'); onRefresh(); }
              else { onSnack('Failed to assign manager'); }
            },
            child: const Text('Assign'),
          ),
        ],
      ),
    );
    if (context.mounted) Navigator.pop(context);
  }
}

class _Row2 extends StatelessWidget {
  final String label, value;
  const _Row2(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: const TextStyle(fontSize: 13)),
      Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
    ]),
  );
}

class _KpiGrid extends StatelessWidget {
  final Map kpis;
  final String Function(dynamic) fmtFn;
  const _KpiGrid({required this.kpis, required this.fmtFn});

  @override
  Widget build(BuildContext context) {
    final items = <(String, String)>[
      ('Bookings', '${kpis['bookings'] ?? 0}'),
      ('GMV', 'Rs${fmtFn(kpis['gmvRupees'])}'),
      ('Revenue', 'Rs${fmtFn(kpis['netRevenueRupees'])}'),
      ('AOV', 'Rs${kpis['aovRupees'] ?? 0}'),
      ('Completion', '${kpis['completionRatePct'] ?? 0}%'),
      ('Cancellation', '${kpis['cancellationRatePct'] ?? 0}%'),
      ('SLA', '${kpis['slaPerformancePct'] ?? 0}%'),
      ('Rating', '${kpis['customerRating'] ?? 0}'),
      ('Worker Util', '${kpis['workerUtilizationPct'] ?? 0}%'),
      ('Repeat Cust', '${kpis['repeatCustomerRatePct'] ?? 0}%'),
      ('Margin', '${kpis['marginPct'] ?? 0}%'),
      ('Open Issues', '${kpis['openOperationalIssues'] ?? 0}'),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 2,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => Card(
        color: Colors.grey.shade50,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(items[i].$2, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            const SizedBox(height: 2),
            Text(items[i].$1, style: TextStyle(fontSize: 10, color: Colors.grey.shade600), textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}

class _ReadinessCard extends StatelessWidget {
  final Map<String, dynamic> readiness;
  final Color Function(String?) readinessColor;
  const _ReadinessCard({required this.readiness, required this.readinessColor});

  static const _labels = <String, String>{
    'serviceCoverage': 'Service Coverage',
    'workerCapacity': 'Worker Capacity',
    'kycReadiness': 'KYC Readiness',
    'inventoryReadiness': 'Inventory Readiness',
    'paymentReadiness': 'Payment Readiness',
    'supportReadiness': 'Support Readiness',
    'staffingReadiness': 'Staffing Readiness',
  };

  Color _overallColor(String? status) {
    switch (status) {
      case 'LIVE':
      case 'READY': return Colors.green.shade700;
      case 'IN_PROGRESS': return Colors.orange.shade700;
      case 'NOT_READY': return Colors.red.shade700;
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final checklist = readiness['checklist'] as Map? ?? {};
    final overall = readiness['overallStatus']?.toString() ?? 'UNKNOWN';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('Overall: ', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(overall, style: TextStyle(color: _overallColor(overall), fontWeight: FontWeight.bold)),
          ]),
          const Divider(height: 16),
          ..._labels.entries.map((e) {
            final val = checklist[e.key]?.toString() ?? 'NOT_READY';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(e.value, style: const TextStyle(fontSize: 13)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: readinessColor(val).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(val, style: TextStyle(fontSize: 11, color: readinessColor(val), fontWeight: FontWeight.bold)),
                ),
              ]),
            );
          }),
        ]),
      ),
    );
  }
}
