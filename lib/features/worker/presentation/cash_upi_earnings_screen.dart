import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class CashUpiEarningsScreen extends StatefulWidget {
  const CashUpiEarningsScreen({super.key});

  @override
  State<CashUpiEarningsScreen> createState() => _CashUpiEarningsScreenState();
}

class _CashUpiEarningsScreenState extends State<CashUpiEarningsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _upi = [];
  List<Map<String, dynamic>> _cash = [];
  List<Map<String, dynamic>> _settlement = [];

  int get _upiTotal => _upi.fold(0, (s, e) => s + ((e['amountPaise'] ?? 0) as int));
  int get _cashTotal => _cash.fold(0, (s, e) => s + ((e['cashCollectedPaise'] ?? 0) as int));
  int get _commissionTotal => _cash.fold(0, (s, e) => s + ((e['commissionPaise'] ?? 0) as int));
  int get _settled => _settlement.where((s) => s['status'] == 'SETTLED').fold(0, (a, s) => a + ((s['amountPaise'] ?? 0) as int));
  int get _pending => _settlement.where((s) => s['status'] == 'PENDING').fold(0, (a, s) => a + ((s['amountPaise'] ?? 0) as int));
  // Worker collects cash in hand. Outstanding dues owed to platform equal
  // total platform commission on cash orders minus amount already settled/deducted.
  int get _outstanding => (_commissionTotal - _settled).clamp(0, 99999999);

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final repo = WorkerRepository.instance;
      final upiRes = await repo.fetchEarningsTransactions(period: 'month');
      final cashRes = await repo.fetchPerformanceDashboard(period: 'month');
      _upi = (upiRes.where((t) => (t['paymentMethod'] ?? '').toString().contains('UPI') || (t['paymentMethod'] ?? '').toString().contains('DIGITAL')).toList());
      _cash = (cashRes?['cashTransactions'] as List<dynamic>? ?? []).map((e) => e as Map<String, dynamic>).toList();
      _settlement = (cashRes?['settlementHistory'] as List<dynamic>? ?? []).map((e) => e as Map<String, dynamic>).toList();
      setState(() => _error = null);
    } catch (_) { setState(() => _error = 'Failed to load cash/UPI data.'); }
    finally { setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cash vs UPI Earnings')),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: const Text('Retry'))]))
        : SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Summary cards
            Row(children: [
              Expanded(child: _SummaryCard(title: 'Total UPI Received', value: '₹${_upiTotal/100}')),
              const SizedBox(width: 8),
              Expanded(child: _SummaryCard(title: 'Total Cash Collected', value: '₹${_cashTotal/100}')),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _SummaryCard(title: 'Cash Settled', value: '₹${_settled/100}', color: FixKaroDesignSystem.successGreen)),
              const SizedBox(width: 8),
              Expanded(child: _SummaryCard(title: 'Cash Pending', value: '₹${_pending/100}', color: FixKaroTheme.softFawn)),
            ]),
            const SizedBox(height: 8),
            _SummaryCard(title: 'Total Outstanding', value: '₹${_outstanding/100}', color: FixKaroDesignSystem.errorRose),
            if (WorkerRepository.instance.profileNotifier.value.cashLimit > 0 &&
                WorkerRepository.instance.profileNotifier.value.cashInHand >=
                    WorkerRepository.instance.profileNotifier.value.cashLimit) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.5)),
                ),
                child: const Text(
                  'New jobs paused: Cash-in-hand limit reached. Please settle dues below to resume.',
                  style: TextStyle(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                final amountRupees = (_outstanding > 0 ? _outstanding / 100 : 100.0).toStringAsFixed(2);
                final upiUri = 'upi://pay?pa=fixkaro@upi&pn=FixKaro&am=$amountRupees&cu=INR&tn=FixKaroSettlement';
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Show UPI QR'),
                    content: SizedBox(
                      width: 220,
                      height: 220,
                      child: Center(
                        child: QrImageView(
                          data: upiUri,
                          version: QrVersions.auto,
                          size: 200,
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                    ],
                  ),
                );
              },
              icon: const Icon(Icons.qr_code_2_rounded),
              label: const Text('Show UPI QR'),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.cardSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('How to Settle / भुगतान कैसे करें', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  SizedBox(height: 4),
                  Text('1. Tap "Show UPI QR" and pay the outstanding dues via any UPI app.', style: TextStyle(fontSize: 12)),
                  Text('2. Or deposit cash at your nearest FixKaro Partner Hub.', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // UPI Section
            _SectionHeader(title: 'UPI / Digital Payments'),
            _buildTable(headers: ['Booking','Service','Date','Amount','Status','Earning'], rows: _upi.map((t) => [
              (t['bookingId'] ?? '-').toString(),
              (t['service'] ?? '-').toString(),
              (t['date'] ?? '-').toString(),
              '₹${(t['amountPaise'] ?? 0) / 100}',
              (t['status'] ?? '-').toString(),
              '₹${(t['workerEarningPaise'] ?? 0) / 100}',
            ] as List<dynamic>).toList()),
            const SizedBox(height: 16),
            // CASH Section
            _SectionHeader(title: 'Cash Collected — Settlement Pending'),
            _buildTable(headers: ['Booking','Service','Date','Cash Collected','Commission','Net','Status'], rows: _cash.map((c) => [
              c['bookingId']?.toString() ?? '-', c['service']?.toString() ?? '-', c['date']?.toString() ?? '-', '₹${(c['cashCollectedPaise']??0)/100}', '₹${(c['commissionPaise']??0)/100}', '₹${(c['netEarningPaise']??0)/100}', c['settlementStatus'] ?? 'PENDING'
            ]).toList()),
            const SizedBox(height: 16),
            // Settlement history
            _SectionHeader(title: 'Settlement History'),
            if (_settlement.isEmpty)
              const FixKaroEmptyState(title: 'No settlement records', description: 'Settlement history appears after cash is reconciled.')
            else ..._settlement.map((s) => ListTile(
              title: Text('₹${(s['amountPaise']??0)/100} — ${(s['method'] ?? 'BANK')}'.toString()),
              subtitle: Text('${s['date'] ?? ''} • Ref: ${s['reference'] ?? '-'}'),
              trailing: Chip(label: Text(s['status'] ?? 'PENDING')),
            )),
          ])),
    );
  }

  Widget _buildTable({required List<String> headers, required List<List<dynamic>> rows}) {
    return Card(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
      columns: headers.map((h) => DataColumn(label: Text(h, style: const TextStyle(fontWeight: FontWeight.bold)))).toList(),
      rows: rows.map((r) => DataRow(cells: r.map((cell) => DataCell(Text(cell?.toString() ?? '-'))).toList())).toList(),
      headingRowHeight: 40,
      dataRowMinHeight: 40,
      dataRowMaxHeight: 40,
      horizontalMargin: 12,
      columnSpacing: 16,
    )));
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.title, required this.value, this.color});
  final String title, value; final Color? color;
  @override Widget build(BuildContext context) => FixKaroSectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: const TextStyle(fontSize: 11, color: Colors.black54)), const SizedBox(height: 4),
    Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color ?? FixKaroTheme.softFawn)),
  ]));
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title}); final String title;
  @override Widget build(BuildContext context) => Row(children: [
    Container(width: 4, height: 18, decoration: BoxDecoration(color: FixKaroTheme.softFawn, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 8), Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
  ]);
}
