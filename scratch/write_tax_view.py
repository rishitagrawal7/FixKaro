import os

view_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_tax_reconciliation_view.dart"

view_code = '''import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import '../../../core/design_system/fixkaro_design_system.dart';

class AdminTaxReconciliationView extends StatefulWidget {
  const AdminTaxReconciliationView({super.key});

  @override
  State<AdminTaxReconciliationView> createState() => _AdminTaxReconciliationViewState();
}

class _AdminTaxReconciliationViewState extends State<AdminTaxReconciliationView> {
  final AdminRepository _repository = AdminRepository();
  bool _isLoading = true;
  Map<String, dynamic>? _dashboard;
  List<Map<String, dynamic>> _ledger = [];
  List<Map<String, dynamic>> _reconciliations = [];
  List<Map<String, dynamic>> _exceptions = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final dash = await _repository.fetchTaxDashboard();
    final ledger = await _repository.fetchTaxLedger();
    final recon = await _repository.fetchTaxReconciliation();
    final exc = await _repository.fetchTaxExceptions();

    if (mounted) {
      setState(() {
        _dashboard = dash;
        _ledger = ledger;
        _reconciliations = recon;
        _exceptions = exc;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tax & GST Compliance Center',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'GST Tax Ledger, State & Service-wise Reconciliation, Credit Adjustments & Compliance Reporting',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildMetricsOverview(),
          const SizedBox(height: 32),
          _buildGstLedgerSection(),
          const SizedBox(height: 32),
          _buildReconciliationExceptionsSection(),
        ],
      ),
    );
  }

  Widget _buildMetricsOverview() {
    final d = _dashboard ?? {};
    final taxable = (d['taxableRevenuePaise'] ?? 0) / 100;
    final cgst = (d['cgstPaise'] ?? 0) / 100;
    final sgst = (d['sgstPaise'] ?? 0) / 100;
    final igst = (d['igstPaise'] ?? 0) / 100;
    final totalTax = (d['totalTaxPaise'] ?? 0) / 100;

    return GridView.count(
      crossAxisCount: 4,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 2.2,
      children: [
        _buildMetricCard('Taxable Revenue', '₹${taxable.toStringAsFixed(2)}', Colors.blue, Icons.monetization_on),
        _buildMetricCard('CGST (Central Tax)', '₹${cgst.toStringAsFixed(2)}', Colors.orange, Icons.account_balance),
        _buildMetricCard('SGST (State Tax)', '₹${sgst.toStringAsFixed(2)}', Colors.teal, Icons.account_balance_wallet),
        _buildMetricCard('IGST (Integrated Tax)', '₹${igst.toStringAsFixed(2)}', Colors.purple, Icons.hub),
      ],
    );
  }

  Widget _buildMetricCard(String title, String value, Color color, IconData icon) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withOpacity(0.1),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, color: Colors.grey)),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGstLedgerSection() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'GST Tax Ledger',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            if (_ledger.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24.0),
                child: Center(child: Text('No GST ledger transactions recorded.')),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Booking ID')),
                    DataColumn(label: Text('Invoice Ref')),
                    DataColumn(label: Text('Taxable Amount')),
                    DataColumn(label: Text('CGST')),
                    DataColumn(label: Text('SGST')),
                    DataColumn(label: Text('IGST')),
                    DataColumn(label: Text('Total GST')),
                    DataColumn(label: Text('Customer State')),
                    DataColumn(label: Text('Status')),
                  ],
                  rows: _ledger.map((item) {
                    final taxable = ((item['taxableAmountPaise'] ?? 0) / 100).toStringAsFixed(2);
                    final cgst = ((item['cgstPaise'] ?? 0) / 100).toStringAsFixed(2);
                    final sgst = ((item['sgstPaise'] ?? 0) / 100).toStringAsFixed(2);
                    final igst = ((item['igstPaise'] ?? 0) / 100).toStringAsFixed(2);
                    final total = ((item['totalGstPaise'] ?? 0) / 100).toStringAsFixed(2);

                    return DataRow(cells: [
                      DataCell(Text(item['bookingId'] ?? '')),
                      DataCell(Text(item['invoiceRef'] ?? 'N/A')),
                      DataCell(Text('₹$taxable')),
                      DataCell(Text('₹$cgst')),
                      DataCell(Text('₹$sgst')),
                      DataCell(Text('₹$igst')),
                      DataCell(Text('₹$total', style: const TextStyle(fontWeight: FontWeight.bold))),
                      DataCell(Text(item['customerState'] ?? 'N/A')),
                      DataCell(Chip(
                        label: Text(item['taxStatus'] ?? 'PAID', style: const TextStyle(fontSize: 11, color: Colors.white)),
                        backgroundColor: item['taxStatus'] == 'ADJUSTED' ? Colors.orange : Colors.green,
                      )),
                    ]);
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildReconciliationExceptionsSection() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tax Reconciliation Exceptions & Compliance Flags',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            if (_exceptions.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24.0),
                child: Center(child: Text('Zero open tax reconciliation exceptions.')),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _exceptions.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, index) {
                  final exc = _exceptions[index];
                  return ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Colors.redAccent,
                      child: Icon(Icons.warning, color: Colors.white),
                    ),
                    title: Text('${exc['exceptionType']} - Booking #${exc['bookingId']}'),
                    subtitle: Text('${exc['description']}\\nAssigned: ${exc['assignedTo']}'),
                    trailing: Chip(
                      label: Text(exc['status'] ?? 'OPEN', style: const TextStyle(color: Colors.white, fontSize: 11)),
                      backgroundColor: Colors.red,
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
'''

with open(view_path, "w", encoding="utf-8") as f:
    f.write(view_code)

print("Created admin_tax_reconciliation_view.dart")
