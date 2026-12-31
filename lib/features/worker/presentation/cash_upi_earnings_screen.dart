import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/l10n/status_labels.dart';
import '../../../core/services/localization_service.dart';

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
  // False when the server sent no cash figures: totals show "—", never ₹0.
  bool _hasCash = false;
  String _cashMoney(int paise) => _hasCash ? '₹${paise / 100}' : '₹—';
  static String _money(Object? paise) => paise is num ? '₹${paise / 100}' : '₹—';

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
      final cashRes = await repo.fetchPerformanceDashboard(period: 'month', throwOnError: repo.isLoggedInNotifier.value);
      _upi = (upiRes.where((t) => (t['paymentMethod'] ?? '').toString().contains('UPI') || (t['paymentMethod'] ?? '').toString().contains('DIGITAL')).toList());
      _hasCash = cashRes?['cashTransactions'] is List;
      _cash = (cashRes?['cashTransactions'] as List<dynamic>? ?? []).map((e) => e as Map<String, dynamic>).toList();
      _settlement = (cashRes?['settlementHistory'] as List<dynamic>? ?? []).map((e) => e as Map<String, dynamic>).toList();
      setState(() => _error = null);
    } catch (_) { setState(() => _error = tr('worker.cash_upi_earnings.failed_to_load_cash')); }
    finally { setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('worker.cash_upi_earnings.cash_vs_upi_earnings'))),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: Text(tr('worker.common.retry')))]))
        : SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Summary cards
            Row(children: [
              Expanded(child: _SummaryCard(title: tr('worker.cash_upi_earnings.total_upi_received'), value: '₹${_upiTotal/100}')),
              const SizedBox(width: 8),
              Expanded(child: _SummaryCard(title: tr('worker.cash_upi_earnings.total_cash_collected'), value: _cashMoney(_cashTotal))),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _SummaryCard(title: tr('worker.cash_upi_earnings.cash_settled'), value: _cashMoney(_settled), color: FixKaroDesignSystem.successGreen)),
              const SizedBox(width: 8),
              Expanded(child: _SummaryCard(title: tr('worker.cash_upi_earnings.cash_pending'), value: _cashMoney(_pending), color: FixKaroTheme.softFawn)),
            ]),
            const SizedBox(height: 8),
            _SummaryCard(title: tr('worker.cash_upi_earnings.total_outstanding'), value: _cashMoney(_outstanding), color: FixKaroDesignSystem.errorRose),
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
                child: Text(
                  tr('worker.cash_upi_earnings.new_jobs_paused_cash'),
                  style: TextStyle(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                // No known amount: the payer types it; never a made-up one
                final amount = _outstanding > 0 ? '&am=${(_outstanding / 100).toStringAsFixed(2)}' : '';
                final upiUri = 'upi://pay?pa=fixkaro@upi&pn=FixKaro$amount&cu=INR&tn=FixKaroSettlement';
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(tr('worker.cash_upi_earnings.show_upi_qr')),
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
                      TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('worker.cash_upi_earnings.close'))),
                    ],
                  ),
                );
              },
              icon: const Icon(Icons.qr_code_2_rounded),
              label: Text(tr('worker.cash_upi_earnings.show_upi_qr')),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.cardSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('worker.cash_upi_earnings.how_to_settle'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  SizedBox(height: 4),
                  Text(tr('worker.cash_upi_earnings.1_tap_show_upi'), style: TextStyle(fontSize: 12)),
                  Text(tr('worker.cash_upi_earnings.2_or_deposit_cash'), style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // UPI Section
            _SectionHeader(title: tr('worker.cash_upi_earnings.upi_digital_payments')),
            _buildTable(headers: [tr('worker.cash_upi_earnings.booking'),tr('worker.cash_upi_earnings.service'),tr('worker.cash_upi_earnings.date'),'Amount',tr('worker.cash_upi_earnings.status'),'Earning'], rows: _upi.map((t) => [
              (t['bookingReference'] ?? t['bookingId'] ?? '-').toString(),
              (t['service'] ?? '-').toString(),
              (t['date'] ?? '-').toString(),
              _money(t['amountPaise']),
              (t['status'] ?? '-').toString(),
              _money(t['workerEarningPaise']),
            ] as List<dynamic>).toList()),
            const SizedBox(height: 16),
            // CASH Section
            _SectionHeader(title: tr('worker.cash_upi_earnings.cash_collected_settlement_pending')),
            _buildTable(headers: [tr('worker.cash_upi_earnings.booking'),tr('worker.cash_upi_earnings.service'),tr('worker.cash_upi_earnings.date'),tr('worker.cash_upi_earnings.cash_collected'),tr('worker.earnings_dashboard.commission'),tr('worker.cash_upi_earnings.net'),tr('worker.cash_upi_earnings.status')], rows: _cash.map((c) => [
              c['bookingId']?.toString() ?? '-', c['service']?.toString() ?? '-', c['date']?.toString() ?? '-', '₹${(c['cashCollectedPaise']??0)/100}', '₹${(c['commissionPaise']??0)/100}', '₹${(c['netEarningPaise']??0)/100}', workerStatusLabel(c['settlementStatus']?.toString() ?? 'PENDING')
            ]).toList()),
            const SizedBox(height: 16),
            // Settlement history
            _SectionHeader(title: tr('worker.cash_upi_earnings.settlement_history')),
            if (_settlement.isEmpty)
              FixKaroEmptyState(title: tr('worker.cash_upi_earnings.no_settlement_records'), description: tr('worker.cash_upi_earnings.settlement_empty'))
            else ..._settlement.map((s) => ListTile(
              title: Text(tr('worker.cash_upi_earnings.settlement_title', {'amount': (s['amountPaise']??0)/100, 'method': workerStatusLabel(s['method']?.toString() ?? 'BANK')})),
              subtitle: Text(tr('worker.cash_upi_earnings.settlement_ref', {'date': s['date'] ?? '', 'reference': s['reference'] ?? '-'})),
              trailing: Chip(label: Text(workerStatusLabel(s['status']?.toString() ?? 'PENDING'))),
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
