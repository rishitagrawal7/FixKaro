import 'package:flutter/material.dart';
import '../../../core/network/user_message.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerJobReceiptScreen extends StatefulWidget {
  final String bookingId;

  const WorkerJobReceiptScreen({
    super.key,
    required this.bookingId,
  });

  @override
  State<WorkerJobReceiptScreen> createState() => _WorkerJobReceiptScreenState();
}

class _WorkerJobReceiptScreenState extends State<WorkerJobReceiptScreen> {
  final WorkerRepository _repo = WorkerRepository.instance;
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _receiptData;

  @override
  void initState() {
    super.initState();
    _loadReceipt();
  }

  Future<void> _loadReceipt() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await _repo.fetchJobReceipt(widget.bookingId);
      setState(() {
        _receiptData = res;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = userMessage(e, fallbackKey: 'worker.data_unavailable');
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.job_receipt.digital_service_receipt')),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _receiptData == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(tr('worker.job_receipt.failed_to_load_receipt', {'error': _error})),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _loadReceipt, child: Text(tr('worker.common.retry'))),
            ],
          ),
        ),
      );
    }

    final data = _receiptData!;
    final receiptNum = data['receiptNumber'] ?? 'REC-${widget.bookingId}';
    final serviceTitle = data['serviceTitle'] ?? tr('worker.job_receipt.service_job');
    final completedAt = data['completedAt'] ?? '';
    final workerName = data['workerName'] ?? '';
    final customerMasked = data['customerMaskedName'] ?? '';
    final maskedAddress = data['maskedAddress'] ?? '';
    final breakdown = (data['itemizedBreakdown'] as Map?) ?? {};

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Receipt Card Container
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                )
              ],
              border: Border.all(color: Colors.grey.shade200),
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header with Seal
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('worker.job_receipt.fixkaro'),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                            color: Colors.indigo,
                          ),
                        ),
                        Text(
                          receiptNum.toString(),
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        border: Border.all(color: Colors.green.shade600),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.verified, size: 16, color: Colors.green.shade700),
                          const SizedBox(width: 4),
                          Text(
                            tr('worker.job_receipt.completed'),
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 32),

                // Job & Worker Info
                _buildInfoRow(tr('worker.job_receipt.service_provided'), serviceTitle.toString()),
                _buildInfoRow(tr('worker.job_receipt.partner_in_charge'), workerName.toString()),
                _buildInfoRow(tr('worker.job_receipt.completion_time'), completedAt.toString().split('T').first),
                const SizedBox(height: 8),

                // Masked Customer & Privacy Zone
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.security, size: 14, color: Colors.blueGrey.shade700),
                          const SizedBox(width: 6),
                          Text(
                            tr('worker.job_receipt.customer_privacy_protected'),
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey.shade700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(tr('worker.job_receipt.customer_customermasked', {'customerMasked': customerMasked}), style: const TextStyle(fontSize: 12)),
                      Text(tr('worker.job_receipt.location_maskedaddress', {'maskedAddress': maskedAddress}), style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                const Divider(height: 32),

                // Itemized Breakdown
                Text(
                  tr('worker.job_receipt.itemized_statement'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                if ((breakdown['discountApplied'] ?? 0) > 0)
                  _buildItemRow(tr('worker.job_receipt.discount'), '- ${_rupees(breakdown['discountApplied'])}'),
                const Divider(height: 20),
                _buildItemRow(tr('worker.job_receipt.customer_bill'), _rupees(breakdown['grossTotal']), isBold: true),
                _buildItemRow(tr('worker.job_receipt.taxes'), '- ${_rupees(breakdown['taxes'])}'),
                _buildItemRow(tr('worker.job_receipt.commission'), '- ${_rupees(breakdown['platformFee'])}', color: Colors.red.shade700),
                const Divider(height: 20),
                _buildItemRow(
                  tr('worker.job_receipt.partner_net_payable'),
                  _rupees(breakdown['partnerShare']),
                  isBold: true,
                  color: Colors.green.shade800,
                  fontSize: 16,
                ),
                const Divider(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  static String _rupees(Object? value) => value is num ? '₹${value.toStringAsFixed(2)}' : '₹—';

  Widget _buildItemRow(String title, String amount, {bool isBold = false, Color? color, double fontSize = 13}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color,
            ),
          ),
          Text(
            amount,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
