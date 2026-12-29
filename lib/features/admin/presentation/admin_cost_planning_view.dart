import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminCostPlanningView extends StatefulWidget {
  const AdminCostPlanningView({super.key});

  @override
  State<AdminCostPlanningView> createState() => _AdminCostPlanningViewState();
}

class _AdminCostPlanningViewState extends State<AdminCostPlanningView>
    with SingleTickerProviderStateMixin {
  final AdminRepository _repo = AdminRepository();
  late TabController _tabController;

  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _dashboard;
  List<Map<String, dynamic>> _budgets = [];
  // fetchCostVariance returns Map? (summary + items list), not a bare List
  Map<String, dynamic>? _varianceData;
  List<Map<String, dynamic>> _alerts = [];
  Map<String, dynamic>? _simulationResult;

  String? _selectedCity;
  String? _selectedCategory;

  static const _categories = [
    'WORKER_INCENTIVES',
    'PROCUREMENT',
    'INVENTORY_CONSUMPTION',
    'REFUNDS_CREDITS',
    'CUSTOMER_RECOVERY',
    'PARTNER_COSTS',
    'CITY_OPERATIONS',
    'TRAINING_CERTIFICATION'
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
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
        _repo.fetchCostDashboard(),
        _repo.fetchOperatingBudgets(city: _selectedCity, category: _selectedCategory),
        _repo.fetchCostVariance(),
        _repo.fetchCostAlerts(),
      ]);
      if (mounted) {
        setState(() {
          _dashboard   = results[0] as Map<String, dynamic>?;
          _budgets     = (results[1] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _varianceData = results[2] as Map<String, dynamic>?;
          _alerts      = (results[3] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _isLoading   = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  Color _statusColor(String? status) {
    switch (status) {
      case 'ACTIVE':
      case 'APPROVED': return Colors.green.shade600;
      case 'PENDING_APPROVAL': return Colors.orange.shade700;
      case 'DRAFT': return Colors.blue.shade600;
      case 'CLOSED': return Colors.grey.shade600;
      case 'CANCELLED': return Colors.red.shade600;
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

  void _showSnack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Operational Cost & Resource Planning'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(
            icon: const Icon(Icons.add_card_outlined),
            tooltip: 'Create Operating Budget',
            onPressed: _showCreateBudgetDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Dashboard'),
            Tab(text: 'Budgets'),
            Tab(text: 'Variance'),
            Tab(text: 'Simulations'),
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
                    _buildDashboardTab(),
                    _buildBudgetsTab(),
                    _buildVarianceTab(),
                    _buildSimulationsTab(),
                  ],
                ),
    );
  }

  // ---- Dashboard Tab ------------------------------------------------------
  Widget _buildDashboardTab() {
    final summary = _dashboard?['summary'] as Map? ?? {};
    final categories = (_dashboard?['categoryBreakdown'] as List? ?? []).cast<Map<String, dynamic>>();

    return RefreshIndicator(
      onRefresh: _loadData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Alerts Banner
          if (_alerts.isNotEmpty) ...[
            Card(
              color: Colors.red.shade50,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.red.shade300)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.red, size: 20),
                    SizedBox(width: 8),
                    Text('Budget Limit Warnings', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                  ]),
                  const SizedBox(height: 6),
                  ..._alerts.map((a) => Text('• ${a['message']}', style: const TextStyle(fontSize: 12))),
                ]),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Summary Grid
          Row(children: [
            _SummaryCard(label: 'Allocated Budget', value: 'Rs${_fmt(summary['totalAllocatedRupees'])}', color: Colors.blue),
            const SizedBox(width: 8),
            _SummaryCard(label: 'Actual Spent', value: 'Rs${_fmt(summary['totalSpentRupees'])}', color: Colors.purple),
            const SizedBox(width: 8),
            _SummaryCard(label: 'Remaining', value: 'Rs${_fmt(summary['totalRemainingRupees'])}', color: Colors.green),
            const SizedBox(width: 8),
            _SummaryCard(label: 'Utilization', value: '${summary['overallUtilizationPct'] ?? 0}%', color: Colors.orange),
          ].map((w) => Expanded(child: w)).toList()),
          const SizedBox(height: 20),

          const Text('Cost Breakdown by Category', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),

          ...categories.map((c) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(c['category']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Allocated: Rs${_fmt(c['allocatedRupees'])} | Variance: Rs${_fmt(c['varianceRupees'])}'),
              trailing: Text('Spent: Rs${_fmt(c['spentRupees'])}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ),
          )),
          const SizedBox(height: 32),
        ]),
      ),
    );
  }

  // ---- Budgets Tab ---------------------------------------------------------
  Widget _buildBudgetsTab() {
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
                  value: _selectedCategory,
                  hint: const Text('All Categories'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Categories')),
                    ..._categories.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                  ],
                  onChanged: (v) { setState(() => _selectedCategory = v); _loadData(); },
                ))),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Operating Budgets', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Create Budget'),
              onPressed: _showCreateBudgetDialog,
            ),
          ]),
          const SizedBox(height: 12),

          if (_budgets.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No budgets match the criteria.')))
          else
            ..._budgets.map((b) {
              final status = b['status'] as String? ?? 'ACTIVE';
              final util = (b['utilizationPct'] as num?)?.toDouble() ?? 0.0;
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Expanded(child: Text(b['category']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                      Chip(
                        label: Text(status, style: TextStyle(color: _statusColor(status), fontWeight: FontWeight.bold, fontSize: 11)),
                        backgroundColor: _statusColor(status).withValues(alpha: 0.15),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Text('City: ${b['city']} | Period: ${b['period']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    const SizedBox(height: 12),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('Allocated: Rs${_fmt(b['allocatedRupees'])}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      Text('Spent: Rs${_fmt(b['spentRupees'])}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.purple)),
                      Text('Remaining: Rs${_fmt(b['remainingRupees'])}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.green)),
                    ]),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (util / 100).clamp(0.0, 1.0),
                        backgroundColor: Colors.grey.shade200,
                        color: util > 90 ? Colors.red : util > 75 ? Colors.orange : Colors.green,
                        minHeight: 8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('Utilization: $util%', style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
                  ]),
                ),
              );
            }),
          const SizedBox(height: 32),
        ]),
      ),
    );
  }

  // ---- Variance Tab -------------------------------------------------------
  Widget _buildVarianceTab() {
    // fetchCostVariance returns a Map; the line items are under 'items' key
    final items = (_varianceData?['items'] as List?)
        ?.cast<Map<String, dynamic>>() ?? [];
    if (items.isEmpty) {
      return const Center(child: Text('No variance analysis data available.'));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Budget vs Actual Cost Variance', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(Colors.grey.shade100),
            columns: const [
              DataColumn(label: Text('Category')),
              DataColumn(label: Text('City')),
              DataColumn(label: Text('Allocated (Rs)'), numeric: true),
              DataColumn(label: Text('Spent (Rs)'), numeric: true),
              DataColumn(label: Text('Variance (Rs)'), numeric: true),
              DataColumn(label: Text('Variance %'), numeric: true),
            ],
            rows: items.map((v) => DataRow(cells: [
              DataCell(Text(v['category']?.toString() ?? '')),
              DataCell(Text(v['city']?.toString() ?? '')),
              DataCell(Text('Rs${_fmt(v['allocatedRupees'])}')),
              DataCell(Text('Rs${_fmt(v['spentRupees'])}')),
              DataCell(Text('Rs${_fmt(v['absoluteVarianceRupees'])}',
                  style: TextStyle(
                      color: (v['isOverBudget'] == true) ? Colors.red : Colors.green,
                      fontWeight: FontWeight.bold))),
              DataCell(Text('${v['percentageVariancePct'] ?? 0}%')),
            ])).toList(),
          ),
        ),
      ]),
    );
  }

  // ---- Simulations Tab ----------------------------------------------------
  Widget _buildSimulationsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Non-Mutating Cost Planning Simulations', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text('Simulate the cost impact of expansion and demand spikes without mutating production budgets.', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
        const SizedBox(height: 16),

        _SimulationForm(
          onSimulate: (demand, incentive, procurement) async {
            final res = await _repo.simulateCostScenario(
              scenarioName: 'CUSTOM_SIMULATION',
              demandIncreasePct: demand,
              incentiveIncreasePct: incentive,
              procurementIncreasePct: procurement,
            );
            if (mounted) setState(() => _simulationResult = res);
          },
        ),

        if (_simulationResult != null) ...[
          const SizedBox(height: 20),
          Card(
            color: Colors.amber.shade50,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.amber.shade400)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.science_outlined, color: Colors.amber, size: 20),
                  const SizedBox(width: 8),
                  Text('SIMULATION RESULT (${_simulationResult!['scenarioName']})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ]),
                const SizedBox(height: 4),
                const Text('⚠️ Output is for planning only. No financial records were altered.', style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic)),
                const Divider(height: 16),
                _SimRow('Baseline Operational Cost', 'Rs${_fmt(_simulationResult!['baselineCostRupees'])}'),
                _SimRow('Simulated Cost Projection', 'Rs${_fmt(_simulationResult!['simulatedCostRupees'])}'),
                _SimRow('Cost Variance', 'Rs${_fmt(_simulationResult!['varianceRupees'])}'),
                _SimRow('Projected Utilization', '${_simulationResult!['projectedUtilizationPct']}%'),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  // ---- Dialogs ------------------------------------------------------------
  Future<void> _showCreateBudgetDialog() async {
    final branchIdCtrl = TextEditingController(text: 'branch_01');
    final cityCtrl = TextEditingController(text: 'Delhi');
    final amountCtrl = TextEditingController(text: '100000');
    final notesCtrl = TextEditingController();
    String category = 'WORKER_INCENTIVES';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Create Operating Budget'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: branchIdCtrl, decoration: const InputDecoration(labelText: 'Branch Operating Unit ID *')),
              TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City *')),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Cost Category *'),
                items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) => setSt(() => category = v!),
              ),
              TextField(controller: amountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Allocated Amount (Rs) *')),
              TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes / Justification')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (branchIdCtrl.text.isEmpty || amountCtrl.text.isEmpty) return;
                if (!adminNumbersOk(context, decimal: {'Allocated Amount': amountCtrl})) return;
                final _ = await _repo.createOperatingBudget(
                  branchId: branchIdCtrl.text.trim(),
                  city: cityCtrl.text.trim(),
                  category: category,
                  allocatedRupees: num.parse(amountCtrl.text.trim()),
                  notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _showSnack('Operating budget created'); _loadData();
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// HELPER WIDGETS
// =============================================================================
class _SummaryCard extends StatelessWidget {
  final String label, value;
  final MaterialColor color;
  const _SummaryCard({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(children: [
        Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color.shade700)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 10, color: Colors.grey.shade600), textAlign: TextAlign.center),
      ]),
    ),
  );
}

class _SimRow extends StatelessWidget {
  final String label, value;
  const _SimRow(this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: const TextStyle(fontSize: 13)),
      Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
    ]),
  );
}

class _SimulationForm extends StatefulWidget {
  final Function(double demand, double incentive, double procurement) onSimulate;
  const _SimulationForm({required this.onSimulate});

  @override
  State<_SimulationForm> createState() => _SimulationFormState();
}

class _SimulationFormState extends State<_SimulationForm> {
  double demandPct = 15;
  double incentivePct = 10;
  double procurementPct = 5;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Simulation Parameters', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text('Booking Demand Increase: ${demandPct.round()}%'),
          Slider(value: demandPct, min: 0, max: 100, divisions: 20, onChanged: (v) => setState(() => demandPct = v)),
          Text('Worker Incentive Increase: ${incentivePct.round()}%'),
          Slider(value: incentivePct, min: 0, max: 50, divisions: 10, onChanged: (v) => setState(() => incentivePct = v)),
          Text('Procurement Cost Increase: ${procurementPct.round()}%'),
          Slider(value: procurementPct, min: 0, max: 50, divisions: 10, onChanged: (v) => setState(() => procurementPct = v)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => widget.onSimulate(demandPct, incentivePct, procurementPct),
              child: const Text('Run Cost Simulation'),
            ),
          ),
        ]),
      ),
    );
  }
}
