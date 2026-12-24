import 'package:flutter/material.dart';
import 'package:fixkaro_app/core/utils/money_text.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

/// The Money Hub ledger. Read only: worker payouts are approved and paid from Money Hub batches.
class AdminFinancialSettlementView extends StatefulWidget {
  const AdminFinancialSettlementView({super.key});

  @override
  State<AdminFinancialSettlementView> createState() => _AdminFinancialSettlementViewState();
}

class _AdminFinancialSettlementViewState extends State<AdminFinancialSettlementView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  bool _failed = false;
  List<Map<String, dynamic>> _ledgerEntries = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    var ledger = <Map<String, dynamic>>[];
    var failed = false;
    try {
      ledger = await _repository.fetchFinancialLedgerEntries();
    } catch (e) {
      debugPrint('AdminFinancialSettlementView: ledger failed: $e');
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _ledgerEntries = ledger;
      _failed = failed;
      _isLoading = false;
    });
  }

  Widget _message(String text) => Center(child: Text(text, style: const TextStyle(color: Colors.white60)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Financial Ledger', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
          : _failed
              ? _message('Could not load the ledger.')
              : _ledgerEntries.isEmpty
                  ? _message('No ledger entries recorded.')
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _ledgerEntries.length,
                      itemBuilder: (ctx, i) {
                        final item = _ledgerEntries[i];
                        final isCredit = item['direction'] == 'CREDIT';
                        final date = '${item['createdAt'] ?? ''}';
                        return Card(
                          color: const Color(0xFF1E293B),
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: Icon(
                              isCredit ? Icons.arrow_downward : Icons.arrow_upward,
                              color: isCredit ? Colors.greenAccent : Colors.redAccent,
                            ),
                            title: Text(
                              '${item['direction']} - ₹${rupeeText(((item['amountPaise'] as num?) ?? 0) / 100)} (${item['entryType']})',
                              style: TextStyle(color: isCredit ? Colors.greenAccent : Colors.white, fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              'Entity: ${item['entityType']} (${item['entityId']}) | ${item['narrative'] ?? ''}',
                              style: const TextStyle(color: Colors.white70),
                            ),
                            trailing: Text(
                              date.length >= 10 ? date.substring(0, 10) : date,
                              style: const TextStyle(color: Colors.white54, fontSize: 12),
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}
