import 'widgets/admin_report_table.dart';
import 'package:flutter/material.dart';
import "dart:convert";
import "package:http/http.dart" as http;
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';

class AdminRevenueOverviewScreen extends StatefulWidget {
  const AdminRevenueOverviewScreen({super.key});
  @override
  State<AdminRevenueOverviewScreen> createState() => _AdminRevenueOverviewScreenState();
}

class _AdminRevenueOverviewScreenState extends State<AdminRevenueOverviewScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;
  String _period = 'thisMonth';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // Real backend endpoint call via existing admin analytics API
      final res = await _fetchAnalytics();
      if (res != null && res['success'] == true && res['data'] != null) {
        _data = (res['data'] as Map<String, dynamic>);
      } else {
        _data = null;
      }
      _error = null;
    } catch (e) { _error = 'Failed to load analytics'; _data = null; }
    finally { if (mounted) setState(() => _loading = false); }
  }

  Future<Map<String, dynamic>?> _fetchAnalytics() async {
    try {
      final uri = Uri.parse('http://localhost:3000/api/v1/admin/analytics/revenue?period=$_period');
      final response = await http.get(uri, headers: {'Content-Type':'application/json'}).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        return (body['data'] as Map<String, dynamic>?) ?? body;
      }
    } catch (_) {}
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null) return Scaffold(appBar: AppBar(title: const Text('Admin Revenue Analytics')), body: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: const Text('Retry'))])));
    final d = _data ?? {};
    int p(String k) => (d[k] ?? 0) as int;
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Revenue Analytics')),
      body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, children: ['Today','This Week','This Month','Last Month','Last 3 Months','This Year'].map((f) => ChoiceChip(
          label: Text(f), selected: _period == f.toLowerCase().replaceAll(' ',''),
          onSelected: (s) { setState(() => _period = f.toLowerCase().replaceAll(' ','')); _load(); },
        )).toList()),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _SummaryCard(title: 'Total Revenue', value: '₹${p('totalRevenuePaise')/100}')),
          const SizedBox(width: 8), Expanded(child: _SummaryCard(title: 'Cash Revenue', value: '₹${p('cashRevenuePaise')/100}')),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _SummaryCard(title: 'Online / UPI', value: '₹${p('onlineRevenuePaise')/100}')),
          const SizedBox(width: 8), Expanded(child: _SummaryCard(title: 'Completed', value: '${p('completedOrders')}')),
        ]),
        const SizedBox(height: 16),
        FixKaroSectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Cash vs Online', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            Column(children: [const Icon(Icons.money, color: FixKaroTheme.softFawn, size: 28), const SizedBox(height: 4), const Text('Cash'), Text('₹${p('cashRevenuePaise')/100}')]),
            Column(children: [const Icon(Icons.account_balance_wallet, color: FixKaroDesignSystem.successGreen, size: 28), const SizedBox(height: 4), const Text('UPI'), Text('₹${p('onlineRevenuePaise')/100}')]),
          ]),
        ])),
        const SizedBox(height: 16),
        const Text('Worker Earnings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        AdminReportTable(
          columns: const [DataColumn(label: Text('Worker')), DataColumn(label: Text('Orders')), DataColumn(label: Text('Gross')), DataColumn(label: Text('Earn')), DataColumn(label: Text('Settled'))],
          rows: (d['workers'] as List<dynamic>? ?? []).map((w) => DataRow(cells: [
            DataCell(Text(w['name']?.toString() ?? '')),
            DataCell(Text('${w['orders'] ?? 0}')),
            DataCell(Text('₹${(w['grossPaise']??0)/100}')),
            DataCell(Text('₹${(w['earningPaise']??0)/100}')),
            DataCell(Text('₹${(w['settledPaise']??0)/100}')),
          ])).toList(),
        ),
      ])),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.title, required this.value}); final String title, value;
  @override Widget build(BuildContext context) => FixKaroSectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 11, color: Colors.black54)), const SizedBox(height: 4), Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: FixKaroTheme.softFawn))]));
}
