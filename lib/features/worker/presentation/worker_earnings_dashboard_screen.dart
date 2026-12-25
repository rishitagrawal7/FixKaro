import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerEarningsDashboardScreen extends StatefulWidget {
  const WorkerEarningsDashboardScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerEarningsDashboardScreen> createState() => _WorkerEarningsDashboardScreenState();
}

class _WorkerEarningsDashboardScreenState extends State<WorkerEarningsDashboardScreen> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _dashboard;
  List<Map<String, dynamic>> _transactions = [];
  String _selectedPeriod = 'Week';
  DateTimeRange? _customDateRange;

  static const List<String> periodOptions = [
    'Week',
    'Month',
    'Last Month',
    '3 Months',
    '6 Months',
    'Year',
    'Custom Date Range',
  ];

  /// The English names are also the value sent to the server; only the label is translated.
  static String _periodLabel(String p) => tr('worker.earnings_dashboard.period_${const {
        'Week': 'week', 'Month': 'month', 'Last Month': 'last_month', '3 Months': '3_months',
        '6 Months': '6_months', 'Year': 'year', 'Custom Date Range': 'custom',
      }[p]}');

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  DateTimeRange _getDateRangeForPeriod(String period) {
    final now = DateTime.now();
    switch (period) {
      case 'Week':
        return DateTimeRange(
          start: now.subtract(const Duration(days: 7)),
          end: now,
        );
      case 'Month':
        return DateTimeRange(
          start: DateTime(now.year, now.month, 1),
          end: now,
        );
      case 'Last Month':
        final firstDayCurrentMonth = DateTime(now.year, now.month, 1);
        final lastDayLastMonth = firstDayCurrentMonth.subtract(const Duration(days: 1));
        final firstDayLastMonth = DateTime(lastDayLastMonth.year, lastDayLastMonth.month, 1);
        return DateTimeRange(
          start: firstDayLastMonth,
          end: DateTime(lastDayLastMonth.year, lastDayLastMonth.month, lastDayLastMonth.day, 23, 59, 59),
        );
      case '3 Months':
        return DateTimeRange(
          start: now.subtract(const Duration(days: 90)),
          end: now,
        );
      case '6 Months':
        return DateTimeRange(
          start: now.subtract(const Duration(days: 180)),
          end: now,
        );
      case 'Year':
        return DateTimeRange(
          start: DateTime(now.year, 1, 1),
          end: now,
        );
      case 'Custom Date Range':
        return _customDateRange ??
            DateTimeRange(
              start: now.subtract(const Duration(days: 30)),
              end: now,
            );
      default:
        return DateTimeRange(
          start: now.subtract(const Duration(days: 7)),
          end: now,
        );
    }
  }

  String _formatDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _selectCustomDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: _customDateRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 30)),
            end: now,
          ),
    );
    if (picked != null) {
      setState(() {
        _customDateRange = picked;
        _selectedPeriod = 'Custom Date Range';
      });
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final range = _getDateRangeForPeriod(_selectedPeriod);
      final periodKey = _selectedPeriod.toLowerCase().replaceAll(' ', '_');
      final repo = widget.repository ?? WorkerRepository.instance;
      final dash = await repo.fetchAnalyticsDashboard(
        throwOnError: true,
        period: periodKey,
        startDate: range.start,
        endDate: range.end,
      );
      final trans = await repo.fetchEarningsTransactions(
        period: periodKey,
        startDate: range.start,
        endDate: range.end,
      );
      if (mounted) {
        setState(() {
          _dashboard = dash;
          _transactions = trans;
          _error = null;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = tr('worker.earnings_dashboard.failed_to_load_earnings'); _isLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeRange = _getDateRangeForPeriod(_selectedPeriod);

    return Scaffold(
      appBar: AppBar(title: Text(tr('worker.earnings_dashboard.earnings_dashboard')), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
      ]),
      body: _isLoading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _loadData, child: Text(tr('worker.common.retry')))]))
        : SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Period selector chips
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: periodOptions.map((p) {
                    final isSelected = _selectedPeriod == p;
                    return ChoiceChip(
                      label: Text(_periodLabel(p)),
                      selected: isSelected,
                      onSelected: (_) {
                        if (p == 'Custom Date Range') {
                          _selectCustomDateRange();
                        } else {
                          setState(() => _selectedPeriod = p);
                          _loadData();
                        }
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                // Active range display
                Row(
                  children: [
                    const Icon(Icons.date_range_rounded, size: 14, color: FixKaroTheme.mutedText),
                    const SizedBox(width: 4),
                    Text(
                      tr('worker.earnings_dashboard.start_end', {'start': _formatDate(activeRange.start), 'end': _formatDate(activeRange.end)}),
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText, fontWeight: FontWeight.w500),
                    ),
                    if (_selectedPeriod == 'Custom Date Range') ...[
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: _selectCustomDateRange,
                        child: Text(tr('worker.earnings_dashboard.change'), style: TextStyle(fontSize: 12, color: FixKaroTheme.softFawn, decoration: TextDecoration.underline)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                // Summary cards from real backend
                if (_dashboard != null) ...[
                  Row(children: [
                    Expanded(child: _SummaryCard(title: tr('worker.earnings_dashboard.gross_earnings'), value: '₹${(_dashboard!['grossEarningsPaise'] ?? 0) / 100}')),
                    const SizedBox(width: 8),
                    Expanded(child: _SummaryCard(title: tr('worker.earnings_dashboard.commission'), value: '₹${(_dashboard!['commissionPaise'] ?? 0) / 100}')),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _SummaryCard(title: tr('worker.earnings_dashboard.net_earnings'), value: '₹${(_dashboard!['netEarningsPaise'] ?? 0) / 100}', color: FixKaroDesignSystem.successGreen)),
                    const SizedBox(width: 8),
                    Expanded(child: _SummaryCard(title: tr('worker.earnings_dashboard.payouts'), value: '₹${(_dashboard!['totalPayoutsPaise'] ?? 0) / 100}')),
                  ]),
                ],
                const SizedBox(height: 16),
                // Cash vs UPI breakdown
                if (_dashboard != null && (_dashboard!['cashPaise'] != null || _dashboard!['upiPaise'] != null))
                  FixKaroSectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('worker.earnings_dashboard.payment_breakdown'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 8),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(tr('worker.earnings_dashboard.cash_pod')),
                      Text(tr('worker.common.rupees_amount', {'amount': (_dashboard!['cashPaise'] ?? 0) / 100})),
                    ]),
                    const SizedBox(height: 4),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(tr('worker.earnings_dashboard.upi_digital')),
                      Text(tr('worker.common.rupees_amount', {'amount': (_dashboard!['upiPaise'] ?? 0) / 100})),
                    ]),
                  ])),
                const SizedBox(height: 16),
                Text(tr('worker.earnings_dashboard.transactions'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (_transactions.isEmpty)
                  FixKaroEmptyState(title: tr('worker.earnings_dashboard.no_transactions'), description: tr('worker.earnings_dashboard.transactions_appear_here'))
                else ..._transactions.take(20).map((t) => ListTile(
                  title: Text(t['bookingId']?.toString() ?? t['description'] ?? tr('worker.earnings_dashboard.transaction')),
                  subtitle: Text(tr('worker.common.pair_dot', {'a': t['date'] ?? t['createdAt'], 'b': t['paymentMethod'] ?? ''})),
                  trailing: Text(tr('worker.common.rupees_amount', {'amount': (t['amountPaise'] ?? 0) / 100}), style: const TextStyle(fontWeight: FontWeight.bold)),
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
      Text(title, style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
      const SizedBox(height: 4),
      Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color ?? FixKaroTheme.softFawn)),
    ]));
  }
}
