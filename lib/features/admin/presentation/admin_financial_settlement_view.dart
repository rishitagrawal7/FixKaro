import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminFinancialSettlementView extends StatefulWidget {
  const AdminFinancialSettlementView({super.key});

  @override
  State<AdminFinancialSettlementView> createState() => _AdminFinancialSettlementViewState();
}

class _AdminFinancialSettlementViewState extends State<AdminFinancialSettlementView> with SingleTickerProviderStateMixin {
  final _repository = AdminRepository();
  late TabController _tabController;
  bool _isLoading = true;
  List<Map<String, dynamic>> _ledgerEntries = [];
  List<Map<String, dynamic>> _settlementCycles = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final ledger = await _repository.fetchFinancialLedgerEntries();
    final cycles = await _repository.fetchSettlementCycles();
    setState(() {
      _ledgerEntries = ledger;
      _settlementCycles = cycles;
      _isLoading = false;
    });
  }

  void _showApproveCycleDialog(Map<String, dynamic> cycle) {
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text('Approve Settlement Cycle #${cycle['id'].toString().substring(0, 8)}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Worker: ${cycle['workerId']}', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 4),
            Text('Payout Amount: ₹${cycle['payoutAmountRupees']}',
                style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            TextField(
              controller: notesCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Approval Notes', labelStyle: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            onPressed: () async {
              final success = await _repository.approveSettlementCycle(
                cycle['id'],
                notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (success) _loadData();
            },
            child: const Text('Approve Payout'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Financial Operations & Settlement Platform',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF0EA5E9),
          labelColor: const Color(0xFF0EA5E9),
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(text: 'General Ledger Entries'),
            Tab(text: 'Worker Settlement Cycles'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
          : TabBarView(
              controller: _tabController,
              children: [
                // Ledger Entries Tab
                _ledgerEntries.isEmpty
                    ? const Center(child: Text('No ledger entries recorded.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _ledgerEntries.length,
                        itemBuilder: (ctx, i) {
                          final item = _ledgerEntries[i];
                          final isCredit = item['entryType'] == 'CREDIT';
                          return Card(
                            color: const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: Icon(
                                isCredit ? Icons.arrow_downward : Icons.arrow_upward,
                                color: isCredit ? Colors.greenAccent : Colors.redAccent,
                              ),
                              title: Text(
                                '${item['entryType']} - ₹${item['amountRupees']}',
                                style: TextStyle(
                                  color: isCredit ? Colors.greenAccent : Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                'Entity: ${item['entityType']} (${item['entityId']}) | Desc: ${item['description'] ?? ""}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              trailing: Text(
                                item['createdAt']?.toString().substring(0, 10) ?? '',
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
                              ),
                            ),
                          );
                        },
                      ),

                // Settlement Cycles Tab
                _settlementCycles.isEmpty
                    ? const Center(child: Text('No settlement cycles found.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _settlementCycles.length,
                        itemBuilder: (ctx, i) {
                          final cycle = _settlementCycles[i];
                          final isPending = cycle['status'] == 'CALCULATED' || cycle['status'] == 'PENDING';
                          return Card(
                            color: const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(
                                'Worker: ${cycle['workerId']} | Payout: ₹${cycle['payoutAmountRupees']}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'Gross: ₹${cycle['grossEarningsRupees']} | Deductions: ₹${cycle['deductionsRupees']} | Status: ${cycle['status']}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Chip(
                                    label: Text(
                                      cycle['status'] ?? 'PENDING',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                    backgroundColor: cycle['status'] == 'APPROVED' || cycle['status'] == 'PAID'
                                        ? Colors.green.withValues(alpha: 0.4)
                                        : Colors.amber.withValues(alpha: 0.4),
                                  ),
                                  if (isPending) ...[
                                    const SizedBox(width: 8),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF10B981),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      ),
                                      onPressed: () => _showApproveCycleDialog(cycle),
                                      child: const Text('Approve', style: TextStyle(fontSize: 12)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
    );
  }
}
