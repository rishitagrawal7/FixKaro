import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminOperationalCostPlanningView extends StatefulWidget {
  const AdminOperationalCostPlanningView({super.key});

  @override
  State<AdminOperationalCostPlanningView> createState() => _AdminOperationalCostPlanningViewState();
}

class _AdminOperationalCostPlanningViewState extends State<AdminOperationalCostPlanningView> {
  final AdminRepository _repository = AdminRepository();
  bool _isLoading = true;
  Map<String, dynamic>? _dashboard;
  List<Map<String, dynamic>> _budgets = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final db = await _repository.fetchCostDashboard();
    final bdgs = await _repository.fetchOperatingBudgets();

    if (mounted) {
      setState(() {
        _dashboard = db;
        _budgets = bdgs;
        _isLoading = false;
      });
    }
  }

  Future<void> _showCreateBudgetModal() async {
    final branchCtrl = TextEditingController(text: 'branch_01');
    final categoryCtrl = TextEditingController(text: 'WORKER_INCENTIVES');
    final amountCtrl = TextEditingController(text: '150000');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Branch Operating Budget'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: branchCtrl, decoration: const InputDecoration(labelText: 'Branch ID')),
            TextField(controller: categoryCtrl, decoration: const InputDecoration(labelText: 'Cost Category')),
            TextField(controller: amountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Allocated Amount (₹)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (branchCtrl.text.isNotEmpty && amountCtrl.text.isNotEmpty) {
                if (!adminNumbersOk(context, decimal: {'Allocated Amount': amountCtrl})) return;
                final _ = await _repository.createOperatingBudget(
                  branchId: branchCtrl.text.trim(),
                  category: categoryCtrl.text.trim(),
                  allocatedRupees: num.parse(amountCtrl.text.trim()),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _loadData();
              }
            },
            child: const Text('Allocate Budget'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Operational Cost & Resource Planning Center'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(icon: const Icon(Icons.add_chart), onPressed: _showCreateBudgetModal, tooltip: 'Allocate Budget'),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildCostSummaryCard(),
                    const SizedBox(height: 24),
                    const Text('Operating Unit Budgets & Utilization', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _budgets.length,
                      itemBuilder: (ctx, idx) {
                        final b = _budgets[idx];
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.account_balance_wallet, color: Colors.teal),
                            title: Text('Category: ${b['category']} (${b['period']})'),
                            subtitle: Text('Spent: ₹${b['spentRupees']} / ₹${b['allocatedRupees']} (${b['utilizationPct']}%)'),
                            trailing: Chip(
                              label: Text('${b['utilizationPct']}%'),
                              backgroundColor: (b['utilizationPct'] as num) > 80 ? Colors.red.shade100 : Colors.green.shade100,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildCostSummaryCard() {
    final summary = _dashboard?['summary'] as Map<String, dynamic>? ?? {};
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Quarterly Operational Cost Summary', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem('Allocated Budget', '₹${summary['totalAllocatedRupees'] ?? 0}'),
                _buildStatItem('Actual Spent', '₹${summary['totalSpentRupees'] ?? 0}'),
                _buildStatItem('Remaining', '₹${summary['totalRemainingRupees'] ?? 0}'),
                _buildStatItem('Utilization', '${summary['overallUtilizationPct'] ?? 0}%'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String val) {
    return Column(
      children: [
        Text(val, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.teal)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }
}
