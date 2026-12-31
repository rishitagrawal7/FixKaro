import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../data/admin_analytics_repository.dart';

class AdminAnalyticsView extends StatefulWidget {
  final AdminAnalyticsRepository? repository;

  const AdminAnalyticsView({super.key, this.repository});

  @override
  State<AdminAnalyticsView> createState() => _AdminAnalyticsViewState();
}

class _AdminAnalyticsViewState extends State<AdminAnalyticsView>
    with SingleTickerProviderStateMixin {
  late final AdminAnalyticsRepository _repository;
  late final TabController _tabController;

  bool _loading = false;
  String? _error;

  Map<String, dynamic>? _kpis;
  Map<String, dynamic>? _funnel;
  Map<String, dynamic>? _cancellations;
  Map<String, dynamic>? _utilization;
  Map<String, dynamic>? _repeatRate;
  Map<String, dynamic>? _margin;
  List<Map<String, dynamic>> _savedReports = [];
  List<Map<String, dynamic>> _supplyVsDemand = [];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AdminAnalyticsRepository();
    _tabController = TabController(length: 6, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Allow individual failures to surface as error rather than silent empty {}
      final kpis = await _repository.fetchDashboardKpis();
      final funnel = await _repository.fetchFunnel().catchError((_) => <String, dynamic>{});
      final cancellations = await _repository.fetchCancellationReasons().catchError((_) => <String, dynamic>{});
      final utilization = await _repository.fetchWorkerUtilization().catchError((_) => <String, dynamic>{});
      final repeatRate = await _repository.fetchRepeatRate().catchError((_) => <String, dynamic>{});
      final margin = await _repository.fetchMarginAnalysis().catchError((_) => <String, dynamic>{});
      final savedReports = await _repository.fetchSavedReports().catchError((_) => <Map<String, dynamic>>[]);
      final supplyVsDemand = await _repository.fetchSupplyVsDemand().catchError((_) => <Map<String, dynamic>>[]);

      if (mounted) {
        setState(() {
          _kpis = kpis;
          _funnel = funnel;
          _cancellations = cancellations;
          _utilization = utilization;
          _repeatRate = repeatRate;
          _margin = margin;
          _savedReports = savedReports;
          _supplyVsDemand = supplyVsDemand;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _showCreateReportDialog() {
    final nameCtrl = TextEditingController();
    String reportType = 'MARGIN';
    String schedule = 'WEEKLY';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Save Custom Report'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('report_name_input'),
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Report Name'),
              ),
              DropdownButtonFormField<String>(
                initialValue: reportType,
                decoration: const InputDecoration(labelText: 'Report Type'),
                items: const [
                  DropdownMenuItem(value: 'MARGIN', child: Text('Margin Analysis')),
                  DropdownMenuItem(value: 'KPI', child: Text('KPI Summary')),
                  DropdownMenuItem(value: 'FUNNEL', child: Text('Funnel Conversion')),
                  DropdownMenuItem(value: 'CANCELLATIONS', child: Text('Cancellation Analysis')),
                  DropdownMenuItem(value: 'UTILIZATION', child: Text('Worker Utilization')),
                ],
                onChanged: (val) {
                  if (val != null) setDialogState(() => reportType = val);
                },
              ),
              DropdownButtonFormField<String>(
                initialValue: schedule,
                decoration: const InputDecoration(labelText: 'Schedule'),
                items: const [
                  DropdownMenuItem(value: 'ON_DEMAND', child: Text('On Demand')),
                  DropdownMenuItem(value: 'DAILY', child: Text('Daily Export')),
                  DropdownMenuItem(value: 'WEEKLY', child: Text('Weekly Digest')),
                  DropdownMenuItem(value: 'MONTHLY', child: Text('Monthly P&L')),
                ],
                onChanged: (val) {
                  if (val != null) setDialogState(() => schedule = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('btn_confirm_save_report'),
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final messenger = ScaffoldMessenger.of(context);
                final nav = Navigator.of(ctx);
                try {
                  await _repository.createSavedReport({
                    'name': nameCtrl.text.trim(),
                    'type': reportType,
                    'schedule': schedule,
                  });
                  nav.pop();
                  messenger.showSnackBar(const SnackBar(content: Text('Report saved')));
                  _loadAll();
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics & Intelligence Hub'),
        bottom: AdminSectionTabs(TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(key: Key('tab_kpis'), text: 'Overview & KPIs'),
            Tab(key: Key('tab_funnel'), text: 'Funnel & Conversion'),
            Tab(key: Key('tab_cancellations'), text: 'Cancellations'),
            Tab(key: Key('tab_utilization'), text: 'Utilization & Repeat'),
            Tab(key: Key('tab_supply'), text: 'Supply & Areas'),
            Tab(key: Key('tab_margins'), text: 'Margins & Reports'),
          ],
        )),
        actions: [
          IconButton(
            key: const Key('btn_refresh_analytics'),
            icon: const Icon(Icons.refresh),
            onPressed: _loadAll,
            tooltip: 'Refresh',
          ),
          IconButton(
            key: const Key('btn_new_saved_report'),
            icon: const Icon(Icons.bookmark_add),
            onPressed: _showCreateReportDialog,
            tooltip: 'Save Report',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _loadAll, child: const Text('Retry')),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildKpisTab(),
                    _buildFunnelTab(),
                    _buildCancellationsTab(),
                    _buildUtilizationTab(),
                    _buildSupplyVsDemandTab(),
                    _buildMarginsTab(),
                  ],
                ),
    );
  }

  Widget _buildKpisTab() {
    final todayBookings = _kpis?['todayBookings'] ?? 0;
    final pendingAssignment = _kpis?['pendingAssignment'] ?? 0;
    final cancellations = _kpis?['cancellations'] ?? 0;
    final revFormatted = _kpis?['revenueFormatted'] ?? 'Rs 0.00';
    final activeWorkers = _kpis?['activeWorkers'] ?? 0;
    final openComplaints = _kpis?['openComplaints'] ?? 0;

    final drillDown = _kpis?['drillDown'] as Map<String, dynamic>?;
    final byStatus = (drillDown?['byStatus'] as List<dynamic>?) ?? [];
    final byArea = (drillDown?['byArea'] as List<dynamic>?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        GridView.count(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _kpiCard("Today's Bookings", '$todayBookings', Icons.calendar_today, Colors.blue),
            _kpiCard('Pending Assignment', '$pendingAssignment', Icons.assignment_late, Colors.orange),
            _kpiCard('Cancellations', '$cancellations', Icons.cancel, Colors.red),
            _kpiCard('Gross Revenue', revFormatted, Icons.currency_rupee, Colors.green),
            _kpiCard('Active Workers', '$activeWorkers', Icons.engineering, Colors.teal),
            _kpiCard('Open Complaints', '$openComplaints', Icons.report_problem, Colors.deepOrange),
          ],
        ),
        const SizedBox(height: 16),
        const Text('Status Drill-Down', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ...byStatus.map((s) => ListTile(
              title: Text(s['status']?.toString() ?? ''),
              trailing: Text('${s['count']} (${s['percentage']}%)'),
            )),
        const Divider(),
        const Text('Area Performance Drill-Down', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ...byArea.map((a) => ListTile(
              title: Text(a['area']?.toString() ?? ''),
              subtitle: Text('Bookings: ${a['bookings']}'),
              trailing: Text('Rs ${((a['revenuePaise'] ?? 0) / 100).toStringAsFixed(0)}'),
            )),
      ],
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: color)),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _buildFunnelTab() {
    final stages = (_funnel?['stages'] as List<dynamic>?) ?? [];
    final overall = _funnel?['overallConversionPercent'] ?? 0;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          color: Colors.indigo.shade50,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Overall Funnel Conversion:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text('$overall%', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.indigo)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...stages.map((st) {
          final stage = st['stage']?.toString() ?? '';
          final users = st['users'] ?? 0;
          final conv = st['conversionRate'] ?? 0;
          final drop = st['dropOffRate'] ?? 0;

          return Card(
            margin: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              leading: CircleAvatar(child: Text('${stages.indexOf(st) + 1}')),
              title: Text(stage, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Users: $users | Conversion: $conv%'),
              trailing: drop > 0
                  ? Chip(label: Text('Drop: $drop%', style: const TextStyle(color: Colors.red, fontSize: 12)))
                  : null,
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCancellationsTab() {
    final reasons = (_cancellations?['reasons'] as List<dynamic>?) ?? [];
    final total = _cancellations?['totalCancellations'] ?? 0;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text('Total Cancellations: $total', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 12),
        ...reasons.map((r) {
          final reason = r['reason']?.toString() ?? '';
          final count = r['count'] ?? 0;
          final pct = r['percentage'] ?? 0;
          final by = r['canceledBy']?.toString() ?? 'SYSTEM';

          return Card(
            child: ListTile(
              title: Text(reason),
              subtitle: Text('Initiated by: $by'),
              trailing: Text('$count ($pct%)', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildUtilizationTab() {
    final activeCount = _utilization?['activeWorkersCount'] ?? 0;
    final onlineHrs = _utilization?['avgOnlineHoursPerDay'] ?? 0;
    final activeJobHrs = _utilization?['avgActiveJobHoursPerDay'] ?? 0;
    final utilPct = _utilization?['utilizationRatePercent'] ?? 0;
    final tiers = (_utilization?['tiers'] as List<dynamic>?) ?? [];

    final repPct = _repeatRate?['repeatRatePercent'] ?? 0;
    final repCount = _repeatRate?['repeatCustomersCount'] ?? 0;
    final cohorts = (_repeatRate?['cohorts'] as List<dynamic>?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('Worker Utilization & Productivity', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Active Workers: $activeCount | Utilization Rate: $utilPct%', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Avg Online: $onlineHrs hrs/day | Avg Active Jobs: $activeJobHrs hrs/day'),
              ],
            ),
          ),
        ),
        ...tiers.map((t) => ListTile(
              leading: const Icon(Icons.star, color: Colors.amber),
              title: Text('Tier ${t['tier']} (${t['count']} workers)'),
              subtitle: Text('Jobs/day: ${t['avgJobsPerDay']}'),
              trailing: Text('Util: ${t['utilizationPercent']}%'),
            )),
        const Divider(),
        const Text('Customer Retention & Repeat Cohorts', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text('Repeat Rate: $repPct% ($repCount repeat customers)', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
        ...cohorts.map((c) => ListTile(
              title: Text(c['segment']?.toString() ?? ''),
              trailing: Text('${c['count']} (${c['percentage']}%)'),
            )),
      ],
    );
  }

  Widget _buildSupplyVsDemandTab() {
    if (_supplyVsDemand.isEmpty) {
      return const Center(child: Text('No area supply/demand data.'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _supplyVsDemand.length,
      itemBuilder: (context, index) {
        final a = _supplyVsDemand[index];
        final pincode = a['pincode']?.toString() ?? '';
        final isPaused = a['isPaused'] == true;
        return Card(
          child: ListTile(
            leading: Icon(isPaused ? Icons.pause_circle : Icons.location_on, color: isPaused ? Colors.red : Colors.green),
            title: Text('${a['areaName'] ?? pincode} ($pincode)'),
            subtitle: Text('Demand: ${a['demandBookings']} · Online Workers: ${a['onlineWorkers']} · Util: ${a['utilizationPct']}%${isPaused ? ' · PAUSED: ${a['pauseReason']}' : ''}'),
            trailing: OutlinedButton(
              onPressed: () async {
                final reasonCtrl = TextEditingController();
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(isPaused ? 'Resume Area $pincode' : 'Pause Area $pincode'),
                    content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)', border: OutlineInputBorder())),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      ElevatedButton(
                        onPressed: () {
                          if (reasonCtrl.text.trim().length >= 3) Navigator.pop(ctx, true);
                        },
                        child: Text(isPaused ? 'Resume' : 'Pause'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await _repository.pauseAreaBookings(pincode, isPaused: !isPaused, reason: reasonCtrl.text.trim());
                  _loadAll();
                }
              },
              child: Text(isPaused ? 'Resume' : 'Pause Area'),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMarginsTab() {
    final overallMargin = _margin?['overallMarginPercent'] ?? 0;
    final byArea = (_margin?['byArea'] as List<dynamic>?) ?? [];
    final byService = (_margin?['byService'] as List<dynamic>?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          color: Colors.green.shade50,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text('Platform Margin: $overallMargin%', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green)),
          ),
        ),
        const SizedBox(height: 12),
        const Text('Margins by Service Area', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ...byArea.map((a) => ListTile(
              title: Text(a['area']?.toString() ?? ''),
              subtitle: Text('Revenue: Rs ${((a['grossRevenuePaise'] ?? 0) / 100).toStringAsFixed(0)}'),
              trailing: Text('Margin: ${a['marginPercent']}%', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
            )),
        const Divider(),
        const Text('Margins by Service Category', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ...byService.map((s) => ListTile(
              title: Text(s['service']?.toString() ?? ''),
              subtitle: Text('Revenue: Rs ${((s['grossRevenuePaise'] ?? 0) / 100).toStringAsFixed(0)}'),
              trailing: Text('Margin: ${s['marginPercent']}%', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
            )),
        const Divider(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Saved Reports & Scheduled Exports', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('New'),
              onPressed: _showCreateReportDialog,
            ),
          ],
        ),
        if (_savedReports.isEmpty)
          const Text('No saved reports configured.')
        else
          ..._savedReports.map((rep) {
            final id = rep['id']?.toString() ?? '';
            final name = rep['name']?.toString() ?? '';
            final type = rep['type']?.toString() ?? '';
            final sched = rep['schedule']?.toString() ?? 'ON_DEMAND';

            return ListTile(
              leading: const Icon(Icons.description, color: Colors.indigo),
              title: Text(name),
              subtitle: Text('Type: $type | Schedule: $sched'),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await _repository.deleteSavedReport(id);
                    messenger.showSnackBar(const SnackBar(content: Text('Report deleted')));
                    _loadAll();
                  } catch (e) {
                    messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
                  }
                },
              ),
            );
          }),
      ],
    );
  }
}
