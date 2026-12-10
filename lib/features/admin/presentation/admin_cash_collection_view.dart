import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminCashCollectionView extends StatefulWidget {
  const AdminCashCollectionView({super.key});

  @override
  State<AdminCashCollectionView> createState() => _AdminCashCollectionViewState();
}

class _AdminCashCollectionViewState extends State<AdminCashCollectionView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _summary;
  List<Map<String, dynamic>> _workers = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final summary = await _repository.fetchCashCollectionSummary();
      final workers = await _repository.fetchCashCollectionWorkers();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _summary = summary;
        _workers = workers;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load cash collection records.';
        });
      }
    }
  }

  void _showSettleDialog(Map<String, dynamic> worker) {
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String method = 'CASH_DEPOSIT';
    final cashInHandPaise = (worker['cashInHandPaise'] as num?)?.toInt() ?? 0;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text('Settle Cash: ${worker['workerName']}', style: const TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cash In Hand: ₹${(cashInHandPaise / 100).toStringAsFixed(2)}',
                    style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text('Settlement Method: ', style: TextStyle(color: Colors.white70)),
                      DropdownButton<String>(
                        value: method,
                        dropdownColor: const Color(0xFF1E293B),
                        items: const [
                          DropdownMenuItem(value: 'CASH_DEPOSIT', child: Text('Cash Deposit')),
                          DropdownMenuItem(value: 'UPI', child: Text('UPI / QR')),
                          DropdownMenuItem(value: 'ADJUSTED_AGAINST_PAYOUT', child: Text('Payout Offset')),
                        ],
                        onChanged: (v) => setDlgState(() => method = v ?? 'CASH_DEPOSIT'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: amountCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Amount to Settle in Paise (e.g. 50000 = ₹500)',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'Notes / Deposit Slip Reference'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(labelText: 'Audit Reason (Required)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final amt = int.tryParse(amountCtrl.text) ?? 0;
                if (amt <= 0 || amt > cashInHandPaise || reasonCtrl.text.isEmpty) {
                  return;
                }
                try {
                  await _repository.settleCashCollection({
                    'workerId': worker['workerId'],
                    'amountPaise': amt,
                    'method': method,
                    'note': noteCtrl.text.trim(),
                    'idempotencyKey': 'settle_${worker['workerId']}_${DateTime.now().millisecondsSinceEpoch}',
                    'reason': reasonCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadData();
                } catch (_) {}
              },
              child: const Text('Confirm Settle'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _workers.where((w) {
      final name = (w['workerName']?.toString() ?? '').toLowerCase();
      final phone = (w['phone']?.toString() ?? '').toLowerCase();
      return query.isEmpty || name.contains(query) || phone.contains(query);
    }).toList();

    return Column(
      children: [
        // Summary Cards
        if (_summary != null)
          Container(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            color: const Color(0xFF111827),
            child: Row(
              children: [
                _buildMetricCard(
                  'Total Cash In Hand',
                  '₹${((_summary!['totalCashInHandPaise'] ?? 0) / 100).toStringAsFixed(0)}',
                  Colors.amber,
                ),
                const SizedBox(width: 16),
                _buildMetricCard(
                  'Total Collected',
                  '₹${((_summary!['totalCollectedPaise'] ?? 0) / 100).toStringAsFixed(0)}',
                  Colors.green,
                ),
                const SizedBox(width: 16),
                _buildMetricCard(
                  'Total Settled',
                  '₹${((_summary!['totalSettledPaise'] ?? 0) / 100).toStringAsFixed(0)}',
                  Colors.blue,
                ),
                const SizedBox(width: 16),
                _buildMetricCard(
                  'At-Risk Workers (> Limit)',
                  '${_summary!['atRiskWorkersCount'] ?? 0}',
                  Colors.redAccent,
                ),
              ],
            ),
          ),
        const Divider(height: 1),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search workers by name or phone...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _loadData,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? FixKaroErrorState(message: _errorMessage!, onRetry: _loadData)
                  : filtered.isEmpty
                      ? const Center(
                          child: FixKaroEmptyState(
                            title: 'No Cash Collections',
                            description: 'No workers with COD collections found.',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: filtered.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final w = filtered[index];
                            final name = w['workerName']?.toString() ?? 'Worker';
                            final phone = w['phone']?.toString() ?? '';
                            final inHand = (w['cashInHandPaise'] as num?)?.toInt() ?? 0;
                            final collected = (w['totalCollectedPaise'] as num?)?.toInt() ?? 0;
                            final isRisk = w['isAboveRiskLimit'] == true;

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: isRisk ? Colors.red.shade900 : const Color(0xFF38BDF8).withValues(alpha: 0.1),
                                    child: Icon(
                                      isRisk ? Icons.warning_rounded : Icons.person_rounded,
                                      color: isRisk ? Colors.redAccent : const Color(0xFF38BDF8),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                            if (isRisk) ...[
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.red.shade900,
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Text('RISK LIMIT EXCEEDED', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text('Phone: $phone | Collections: ${w['collectionsCount'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Collected: ₹${(collected / 100).toStringAsFixed(0)} | In Hand: ₹${(inHand / 100).toStringAsFixed(2)}',
                                          style: TextStyle(
                                            color: isRisk ? Colors.redAccent : Colors.amber,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (inHand > 0)
                                    ElevatedButton.icon(
                                      icon: const Icon(Icons.check_circle_outline, size: 16),
                                      label: const Text('Settle Cash'),
                                      onPressed: () => _showSettleDialog(w),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _buildMetricCard(String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF334155)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
