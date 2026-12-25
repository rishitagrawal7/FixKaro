import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminCustomerWalletLedgerView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCustomerWalletLedgerView({super.key, required this.repository});

  @override
  State<AdminCustomerWalletLedgerView> createState() => _AdminCustomerWalletLedgerViewState();
}

class _AdminCustomerWalletLedgerViewState extends State<AdminCustomerWalletLedgerView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _dashboardData;
  List<Map<String, dynamic>> _ledgerItems = [];
  int _total = 0;
  int _page = 1;
  final int _limit = 20;
  String? _typeFilter;
  String? _customerIdFilter;
  final _customerIdCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _customerIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final dashboard = await widget.repository.fetchCustomerWalletLedgerDashboard();
      final ledger = await widget.repository.fetchWalletLedger(
        page: _page, limit: _limit, type: _typeFilter, customerId: _customerIdFilter,
      );
      if (mounted) setState(() {
        _dashboardData = dashboard;
        _ledgerItems = (ledger?['items'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        _total = ledger?['total'] ?? 0;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  void _showAdjustDialog() {
    final customerCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final idempotencyCtrl = TextEditingController(
      text: DateTime.now().millisecondsSinceEpoch.toString(),
    );
    String type = 'CREDIT';
    bool _saving = false;
    String? _dialogError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Adjust Customer Wallet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_dialogError != null) Container(
                  padding: const EdgeInsets.all(8),
                  color: Colors.red.shade900,
                  child: Text(_dialogError!, style: const TextStyle(color: Colors.white, fontSize: 12)),
                ),
                const SizedBox(height: 8),
                TextField(controller: customerCtrl, style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Customer ID *', labelStyle: TextStyle(color: Colors.white54), enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)))),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: type,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Type *', labelStyle: TextStyle(color: Colors.white54), enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24))),
                  items: ['CREDIT', 'DEBIT', 'PROMO_CREDIT', 'REFUND_TO_WALLET']
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) => setS(() => type = v!),
                ),
                const SizedBox(height: 10),
                TextField(controller: amountCtrl, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Amount (paise, e.g. 10000 = ₹100) *', labelStyle: TextStyle(color: Colors.white54), enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)))),
                const SizedBox(height: 10),
                TextField(controller: reasonCtrl, style: const TextStyle(color: Colors.white), maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Reason *', labelStyle: TextStyle(color: Colors.white54), enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)))),
                const SizedBox(height: 10),
                TextField(controller: idempotencyCtrl, style: const TextStyle(color: Colors.white54, fontSize: 11),
                  decoration: const InputDecoration(labelText: 'Idempotency Key', labelStyle: TextStyle(color: Colors.white38), enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white12)))),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
            ElevatedButton(
              onPressed: _saving ? null : () async {
                if (customerCtrl.text.trim().isEmpty || amountCtrl.text.trim().isEmpty || reasonCtrl.text.trim().isEmpty) {
                  setS(() => _dialogError = 'Customer ID, Amount, and Reason are required');
                  return;
                }
                final amount = int.tryParse(amountCtrl.text.trim());
                if (amount == null || amount <= 0) { setS(() => _dialogError = 'Enter a valid positive amount in paise'); return; }
                setS(() { _saving = true; _dialogError = null; });
                try {
                  await widget.repository.adminWalletAdjust(
                    customerId: customerCtrl.text.trim(), amountPaise: amount, type: type,
                    reason: reasonCtrl.text.trim(), idempotencyKey: idempotencyCtrl.text.trim(),
                  );
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wallet adjusted successfully'), backgroundColor: Colors.green));
                    _load();
                  }
                } catch (e) {
                  setS(() { _saving = false; _dialogError = adminErrorText(e); });
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: Colors.black),
              child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black)) : const Text('Adjust'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: const Color(0xFF0D0E12),
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFD5B572),
            unselectedLabelColor: Colors.white54,
            indicatorColor: const Color(0xFFD5B572),
            tabs: const [Tab(text: 'Dashboard'), Tab(text: 'Ledger')],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [_buildDashboard(), _buildLedger()],
          ),
        ),
      ],
    );
  }

  Widget _buildDashboard() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_error!, style: const TextStyle(color: Colors.red)), const SizedBox(height: 12),
      ElevatedButton(onPressed: _load, child: const Text('Retry')),
    ]));
    final d = _dashboardData ?? {};
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: _statCard('Active Wallets', '${d['totalActiveWalletsCount'] ?? 0}', Icons.account_balance_wallet, Colors.amber)),
            const SizedBox(width: 16),
            Expanded(child: _statCard('Total Balance', '₹${((d['totalSystemWalletBalancePaise'] ?? 0) / 100).toStringAsFixed(0)}', Icons.currency_rupee, Colors.green)),
            const SizedBox(width: 16),
            Expanded(child: _statCard('Reconciliation', '${d['ledgerReconciliationStatus'] ?? 'OK'}', Icons.verified, Colors.teal)),
          ]),
          const SizedBox(height: 24),
          Row(children: [
            const Text('Wallet Ledger', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: _showAdjustDialog,
              icon: const Icon(Icons.add),
              label: const Text('Adjust Wallet'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: Colors.black),
            ),
          ]),
          const SizedBox(height: 8),
          const Text('Use the Ledger tab for full paginated ledger view.', style: TextStyle(color: Colors.white54)),
        ],
      ),
    );
  }

  Widget _buildLedger() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _customerIdCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Filter by Customer ID',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 18),
                    filled: true, fillColor: const Color(0xFF18191E),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onSubmitted: (v) { _customerIdFilter = v.trim().isEmpty ? null : v.trim(); _page = 1; _load(); },
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String?>(
                value: _typeFilter,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                hint: const Text('All Types', style: TextStyle(color: Colors.white54)),
                items: [null, 'CREDIT', 'DEBIT', 'PROMO_CREDIT', 'REFUND_TO_WALLET']
                    .map((t) => DropdownMenuItem(value: t, child: Text(t ?? 'All Types')))
                    .toList(),
                onChanged: (v) { setState(() => _typeFilter = v); _page = 1; _load(); },
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _showAdjustDialog,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Adjust'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: Colors.black),
              ),
            ],
          ),
        ),
        if (_isLoading) const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_error != null) Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, style: const TextStyle(color: Colors.red)), const SizedBox(height: 12),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ])))
        else if (_ledgerItems.isEmpty) const Expanded(child: Center(child: Text('No ledger entries found.', style: TextStyle(color: Colors.white54))))
        else Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _ledgerItems.length,
            itemBuilder: (ctx, i) {
              final e = _ledgerItems[i];
              final isCredit = ['CREDIT', 'PROMO_CREDIT', 'REFUND_TO_WALLET'].contains(e['type']);
              return ListTile(
                leading: Icon(isCredit ? Icons.arrow_downward : Icons.arrow_upward, color: isCredit ? Colors.green : Colors.red),
                title: Text('${e['customerId'] ?? '—'} · ${e['type']}', style: const TextStyle(color: Colors.white, fontSize: 13)),
                subtitle: Text('Ref: ${e['referenceId'] ?? '—'} · ${e['reason'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                trailing: Text('₹${((e['amountPaise'] ?? 0) / 100).toStringAsFixed(0)}',
                  style: TextStyle(color: isCredit ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.bold)),
              );
            },
          ),
        ),
        if (!_isLoading && _total > _limit) Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(icon: const Icon(Icons.chevron_left, color: Colors.white), onPressed: _page > 1 ? () { _page--; _load(); } : null),
              Text('Page $_page of ${((_total + _limit - 1) ~/ _limit)}', style: const TextStyle(color: Colors.white54)),
              IconButton(icon: const Icon(Icons.chevron_right, color: Colors.white), onPressed: _page * _limit < _total ? () { _page++; _load(); } : null),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: const Color(0xFF18191E), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF2D2E34))),
      child: Row(children: [
        Icon(icon, color: color, size: 32),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
        ])),
      ]),
    );
  }
}
