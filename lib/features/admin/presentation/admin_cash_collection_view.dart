import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

/// Worker cash-in-hand from pay-after-service jobs, and admin settlement of it.
/// Every figure comes from /admin/cash-collection; nothing here is sample data.
class AdminCashCollectionView extends StatefulWidget {
  const AdminCashCollectionView({super.key, this.repository});

  /// For tests; the app uses [AdminRepository.instance].
  final AdminRepository? repository;

  @override
  State<AdminCashCollectionView> createState() => _AdminCashCollectionViewState();
}

class _AdminCashCollectionViewState extends State<AdminCashCollectionView> {
  late final AdminRepository _repository = widget.repository ?? AdminRepository.instance;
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

  static String _rupees(num paise) => '₹${(paise / 100).toStringAsFixed(2)}';

  /// An amount the server did not send is not zero.
  static String _known(Object? paise) => paise is num ? _rupees(paise) : '—';

  void _showSettleDialog(Map<String, dynamic> worker) {
    final cashInHandPaise = (worker['cashInHandPaise'] as num?)?.toInt() ?? 0;
    // Rupees, prefilled with the full balance; the API takes paise
    final amountCtrl = TextEditingController(text: (cashInHandPaise / 100).toStringAsFixed(2));
    final reasonCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String method = 'CASH_DEPOSIT';
    String? error;
    bool saving = false;
    // One key per dialog, so a double tap or a retry cannot settle twice
    final idempotencyKey = 'settle_${worker['workerId']}_${DateTime.now().microsecondsSinceEpoch}';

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
                    'Cash In Hand: ${_rupees(cashInHandPaise)}',
                    style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: method,
                    isExpanded: true,
                    dropdownColor: const Color(0xFF1E293B),
                    decoration: const InputDecoration(labelText: 'Settlement Method'),
                    items: const [
                      DropdownMenuItem(value: 'CASH_DEPOSIT', child: Text('Cash Deposit')),
                      DropdownMenuItem(value: 'UPI', child: Text('UPI / QR')),
                      DropdownMenuItem(value: 'ADJUSTED_AGAINST_PAYOUT', child: Text('Payout Offset')),
                    ],
                    onChanged: (v) => setDlgState(() => method = v ?? 'CASH_DEPOSIT'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('settle_amount'),
                    controller: amountCtrl,
                    decoration: const InputDecoration(labelText: 'Amount to settle (₹)', prefixText: '₹ '),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'Notes / Deposit Slip Reference'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('settle_reason'),
                    controller: reasonCtrl,
                    decoration: const InputDecoration(labelText: 'Audit Reason (Required)'),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final rupees = double.tryParse(amountCtrl.text.trim().replaceAll(',', ''));
                      final amt = rupees == null ? 0 : (rupees * 100).round();
                      if (amt <= 0 || amt > cashInHandPaise) {
                        setDlgState(() => error = 'Enter an amount between ₹0.01 and ${_rupees(cashInHandPaise)}.');
                        return;
                      }
                      if (reasonCtrl.text.trim().isEmpty) {
                        setDlgState(() => error = 'An audit reason is required.');
                        return;
                      }
                      setDlgState(() {
                        error = null;
                        saving = true;
                      });
                      try {
                        await _repository.settleCashCollection({
                          'workerId': worker['workerId'],
                          'amountPaise': amt,
                          'method': method,
                          'note': noteCtrl.text.trim(),
                          'idempotencyKey': idempotencyKey,
                          'reason': reasonCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(content: Text('Settled ${_rupees(amt)} for ${worker['workerName']}')),
                          );
                        }
                        _loadData();
                      } catch (e) {
                        setDlgState(() {
                          saving = false;
                          error = 'Settlement failed: ${adminErrorText(e)}';
                        });
                      }
                    },
              child: saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Confirm Settle'),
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
        // Summary cards: two per row on a phone, four across on a wide screen
        if (_summary != null)
          Container(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            color: const Color(0xFF111827),
            child: LayoutBuilder(
              builder: (context, c) {
                final perRow = c.maxWidth < 600 ? 2 : 4;
                final w = (c.maxWidth - 12 * (perRow - 1)) / perRow;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _buildMetricCard(w, 'Total Cash In Hand', _known(_summary!['totalCashInHandPaise']), Colors.amber),
                    _buildMetricCard(w, 'Total Collected', _known(_summary!['totalCollectedPaise']), Colors.green),
                    _buildMetricCard(w, 'Total Settled', _known(_summary!['totalSettledPaise']), Colors.blue),
                    _buildMetricCard(w, 'At-Risk Workers (> Limit)', '${_summary!['atRiskWorkersCount'] ?? 0}', Colors.redAccent),
                  ],
                );
              },
            ),
          ),
        const Divider(height: 1),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Refresh',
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
                          itemBuilder: (context, index) => _buildWorkerCard(filtered[index]),
                        ),
        ),
      ],
    );
  }

  Widget _buildWorkerCard(Map<String, dynamic> w) {
    final name = w['workerName']?.toString() ?? 'Worker';
    final phone = w['phone']?.toString() ?? '';
    // Unknown is shown as "—" and cannot be settled
    final inHand = (w['cashInHandPaise'] as num?)?.toInt() ?? 0;
    final isRisk = w['isAboveRiskLimit'] == true;

    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: isRisk ? Colors.red.shade900 : const Color(0xFF38BDF8).withValues(alpha: 0.1),
                child: Icon(
                  isRisk ? Icons.warning_rounded : Icons.person_rounded,
                  color: isRisk ? Colors.redAccent : const Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        if (isRisk)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: Colors.red.shade900, borderRadius: BorderRadius.circular(4)),
                            child: const Text('RISK LIMIT EXCEEDED', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Phone: $phone | Collections: ${w['collectionsCount'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 4),
                    Text(
                      'Collected: ${_known(w['totalCollectedPaise'])} | In Hand: ${_known(w['cashInHandPaise'])}',
                      style: TextStyle(color: isRisk ? Colors.redAccent : Colors.amber, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (inHand > 0)
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                key: Key('settle_${w['workerId']}'),
                icon: const Icon(Icons.check_circle_outline, size: 16),
                label: const Text('Settle Cash'),
                onPressed: () => _showSettleDialog(w),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(double width, String title, String value, Color color) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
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
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
