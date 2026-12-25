import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminInvoiceTaxDocumentView extends StatefulWidget {
  const AdminInvoiceTaxDocumentView({super.key});

  @override
  State<AdminInvoiceTaxDocumentView> createState() => _AdminInvoiceTaxDocumentViewState();
}

class _AdminInvoiceTaxDocumentViewState extends State<AdminInvoiceTaxDocumentView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _invoices = [];
  Map<String, dynamic> _metrics = {};
  String _searchQuery = '';
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchInvoices(
      search: _searchQuery.isEmpty ? null : _searchQuery,
      status: _statusFilter == 'ALL' ? null : _statusFilter,
    );
    if (res != null) {
      _invoices = List<Map<String, dynamic>>.from(res['data'] ?? []);
      _metrics = Map<String, dynamic>.from(res['metrics'] ?? {});
    }
    setState(() => _isLoading = false);
  }

  void _showCorrectionDialog(Map<String, dynamic> invoice) {
    final reasonCtrl = TextEditingController();
    String correctionType = 'CREDIT';
    final amountCtrl = TextEditingController(text: '500');

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Issue Credit / Debit Note Correction', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Invoice: ${invoice['invoiceNumber']} • Customer: ${invoice['customerName']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF1E293B),
                    initialValue: correctionType,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Correction Type', labelStyle: TextStyle(color: Colors.white70)),
                    items: const [
                      DropdownMenuItem(value: 'CREDIT', child: Text('Credit Note (CN)')),
                      DropdownMenuItem(value: 'DEBIT', child: Text('Debit Note (DN)')),
                    ],
                    onChanged: (val) => setDlgState(() => correctionType = val!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Adjusted Amount (₹)', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 2,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Correction Reason', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                  onPressed: () async {
                    if (reasonCtrl.text.trim().isEmpty) return;
                    if (!adminNumbersOk(context, decimal: {'Adjusted Amount': amountCtrl})) return;
                    final amtPaise = (double.parse(amountCtrl.text.trim()) * 100).round();
                    final ok = await _repository.createInvoiceCorrection(
                      invoice['id'],
                      reason: reasonCtrl.text.trim(),
                      correctionType: correctionType,
                      adjustedTotalPaise: amtPaise,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (ok) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invoice correction recorded.')));
                      _loadData();
                    }
                  },
                  child: const Text('Issue Correction'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF3B82F6)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('INDEX 67 — Invoice & Tax Document Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('Server-authoritative tax invoices, HSN/SAC code tracking, GSTIN details, and credit/debit notes.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14)),
                  const SizedBox(height: 20),

                  // Metrics Cards
                  Row(
                    children: [
                      _buildMetricCard('Total Invoices', '${_metrics['totalInvoices'] ?? 0}', Colors.blue),
                      const SizedBox(width: 12),
                      _buildMetricCard('Total Taxable', '₹${((_metrics['totalTaxablePaise'] ?? 0) / 100).toStringAsFixed(2)}', const Color(0xFF10B981)),
                      const SizedBox(width: 12),
                      _buildMetricCard('CGST + SGST Collected', '₹${(((_metrics['totalCgstPaise'] ?? 0) + (_metrics['totalSgstPaise'] ?? 0)) / 100).toStringAsFixed(2)}', Colors.purple),
                      const SizedBox(width: 12),
                      _buildMetricCard('Gross Revenue', '₹${((_metrics['totalAmountPaise'] ?? 0) / 100).toStringAsFixed(2)}', Colors.amber),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Filters
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'Search invoice #, customer, booking...',
                            hintStyle: const TextStyle(color: Colors.white38),
                            prefixIcon: const Icon(Icons.search, color: Colors.white38),
                            filled: true,
                            fillColor: const Color(0xFF1E293B),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          ),
                          onChanged: (val) {
                            _searchQuery = val;
                            _loadData();
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      DropdownButton<String>(
                        dropdownColor: const Color(0xFF1E293B),
                        value: _statusFilter,
                        style: const TextStyle(color: Colors.white),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                          DropdownMenuItem(value: 'PAID', child: Text('PAID')),
                          DropdownMenuItem(value: 'GENERATED', child: Text('GENERATED')),
                          DropdownMenuItem(value: 'CORRECTED', child: Text('CORRECTED')),
                          DropdownMenuItem(value: 'CANCELLED', child: Text('CANCELLED')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _statusFilter = val);
                            _loadData();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Invoice Table
                  Container(
                    decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(12)),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _invoices.length,
                      separatorBuilder: (_, _) => const Divider(color: Colors.white10, height: 1),
                      itemBuilder: (ctx, i) {
                        final inv = _invoices[i];
                        final total = (inv['totalAmountPaise'] ?? 0) / 100;
                        final taxable = (inv['taxableAmountPaise'] ?? 0) / 100;
                        final cgst = (inv['cgstAmountPaise'] ?? 0) / 100;
                        final sgst = (inv['sgstAmountPaise'] ?? 0) / 100;

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          title: Row(
                            children: [
                              Text(inv['invoiceNumber'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: const Color(0xFF3B82F6).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                child: Text('v${inv['version'] ?? 1}', style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: (inv['status'] == 'PAID' ? Colors.green : Colors.amber).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(inv['status'] ?? '', style: TextStyle(color: inv['status'] == 'PAID' ? Colors.greenAccent : Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Customer: ${inv['customerName']} • Booking: ${inv['bookingId']} • HSN/SAC: ${inv['hsnSacCode']}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                                if (inv['customerGstin'] != null) Text('GSTIN: ${inv['customerGstin']}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                                const SizedBox(height: 4),
                                Text('Taxable: ₹${taxable.toStringAsFixed(2)} | CGST: ₹${cgst.toStringAsFixed(2)} | SGST: ₹${sgst.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                              ],
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('₹${total.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                              const SizedBox(width: 12),
                              IconButton(
                                icon: const Icon(Icons.edit_note, color: Color(0xFF60A5FA)),
                                tooltip: 'Credit / Debit Correction',
                                onPressed: () => _showCorrectionDialog(inv),
                              ),
                              IconButton(
                                icon: const Icon(Icons.picture_as_pdf, color: Color(0xFF10B981)),
                                tooltip: 'Download Invoice PDF',
                                onPressed: () async {
                                  final pdfRes = await _repository.generateInvoicePdf(inv['id']);
                                  if (ctx.mounted && pdfRes != null) {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Invoice document ref generated: ${pdfRes['pdfDocumentRef']}')));
                                  }
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildMetricCard(String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
