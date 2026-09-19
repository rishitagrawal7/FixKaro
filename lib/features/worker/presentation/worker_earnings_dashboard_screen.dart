import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerEarningsDashboardScreen extends StatefulWidget {
  const WorkerEarningsDashboardScreen({super.key});

  @override
  State<WorkerEarningsDashboardScreen> createState() => _WorkerEarningsDashboardScreenState();
}

class _WorkerEarningsDashboardScreenState extends State<WorkerEarningsDashboardScreen> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _dashboard;
  List<Map<String, dynamic>> _transactions = [];
  String _selectedPeriod = 'today';

  final List<String> _periods = ['today', 'week', 'month', 'custom'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final repo = WorkerRepository.instance;
      final dash = await repo.fetchAnalyticsDashboard(period: _selectedPeriod);
      final trans = await repo.fetchEarningsTransactions(period: _selectedPeriod);
      if (mounted) {
        setState(() {
          _dashboard = dash;
          _transactions = trans;
          _error = null;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = 'Failed to load earnings data.'; _isLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Earnings Dashboard'), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
      ]),
      body: _isLoading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _loadData, child: const Text('Retry'))]))
        : SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Period selector
                Wrap(
                  spacing: 8,
                  children: _periods.map((p) => ChoiceChip(
                    label: Text(p[0].toUpperCase() + p.substring(1)),
                    selected: _selectedPeriod == p,
                    onSelected: (_) { setState(() => _selectedPeriod = p); _loadData(); },
                  )).toList(),
                ),
                const SizedBox(height: 16),
                // Summary cards from real backend
                if (_dashboard != null) ...[
                  Row(children: [
                    Expanded(child: _SummaryCard(title: 'Gross Earnings', value: '₹${(_dashboard!['grossEarningsPaise'] ?? 0) / 100}')),
                    const SizedBox(width: 8),
                    Expanded(child: _SummaryCard(title: 'Commission', value: '₹${(_dashboard!['commissionPaise'] ?? 0) / 100}')),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _SummaryCard(title: 'Net Earnings', value: '₹${(_dashboard!['netEarningsPaise'] ?? 0) / 100}', color: FixKaroDesignSystem.successGreen)),
                    const SizedBox(width: 8),
                    Expanded(child: _SummaryCard(title: 'Payouts', value: '₹${(_dashboard!['totalPayoutsPaise'] ?? 0) / 100}')),
                  ]),
                ],
                const SizedBox(height: 16),
                // Cash vs UPI breakdown
                if (_dashboard != null && (_dashboard!['cashPaise'] != null || _dashboard!['upiPaise'] != null))
                  FixKaroSectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Payment Breakdown', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 8),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('Cash (POD)'),
                      Text('₹${(_dashboard!['cashPaise'] ?? 0) / 100}'),
                    ]),
                    const SizedBox(height: 4),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('UPI / Digital'),
                      Text('₹${(_dashboard!['upiPaise'] ?? 0) / 100}'),
                    ]),
                  ])),
                const SizedBox(height: 16),
                Text('Transactions', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (_transactions.isEmpty)
                  const FixKaroEmptyState(title: 'No transactions', description: 'Earnings transactions will appear here.')
                else ..._transactions.take(20).map((t) => ListTile(
                  title: Text(t['bookingId']?.toString() ?? t['description'] ?? 'Transaction'),
                  subtitle: Text('${t['date'] ?? t['createdAt']} • ${t['paymentMethod'] ?? ''}'),
                  trailing: Text('₹${(t['amountPaise'] ?? 0) / 100}', style: const TextStyle(fontWeight: FontWeight.bold)),
                )),
              ],
            ),
          ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.title, required this.value, this.color});
  final String title, value;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    return FixKaroSectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
      const SizedBox(height: 4),
      Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color ?? FixKaroTheme.softFawn)),
    ]));
  }
}
