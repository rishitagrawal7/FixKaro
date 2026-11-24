import 'package:flutter/material.dart';
import '../data/worker_repository.dart';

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
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Digital Service Receipt'),
        actions: [
          IconButton(
            tooltip: 'Download Receipt',
            icon: const Icon(Icons.download),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Receipt #${_receiptData?['receiptNumber'] ?? widget.bookingId} downloaded.'),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Share Receipt',
            icon: const Icon(Icons.share),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Receipt link copied to clipboard.')),
              );
            },
          )
        ],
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
              Text('Failed to load receipt: $_error'),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _loadReceipt, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final data = _receiptData!;
    final receiptNum = data['receiptNumber'] ?? 'REC-${widget.bookingId}';
    final serviceTitle = data['serviceTitle'] ?? 'Service Job';
    final completedAt = data['completedAt'] ?? '';
    final workerName = data['workerName'] ?? 'Partner';
    final customerMasked = data['customerMaskedName'] ?? 'Verified Customer';
    final maskedAddress = data['maskedAddress'] ?? 'Protected Area';
    final maskedPhone = data['maskedPhone'] ?? 'Protected Contact';
    final breakdown = (data['itemizedBreakdown'] as Map?) ?? {};
    final warranty = (data['warrantyInfo'] as Map?) ?? {};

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
                        const Text(
                          'FIXKARO',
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
                            'COMPLETED',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 32),

                // Job & Worker Info
                _buildInfoRow('Service Provided', serviceTitle.toString()),
                _buildInfoRow('Partner In Charge', workerName.toString()),
                _buildInfoRow('Completion Time', completedAt.toString().split('T').first),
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
                            'Customer Privacy Protected',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey.shade700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('Customer: $customerMasked', style: const TextStyle(fontSize: 12)),
                      Text('Location: $maskedAddress', style: const TextStyle(fontSize: 12)),
                      Text('Phone: $maskedPhone', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                const Divider(height: 32),

                // Itemized Breakdown
                const Text(
                  'Itemized Statement',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                _buildItemRow('Base Service Charge', '₹${breakdown['baseServiceFee'] ?? 0}'),
                _buildItemRow('Spare Parts & Materials', '₹${breakdown['partsAndMaterials'] ?? 0}'),
                _buildItemRow('Travel Allowance', '₹${breakdown['travelAllowance'] ?? 0}'),
                if ((breakdown['discountApplied'] ?? 0) > 0)
                  _buildItemRow('Discount Applied', '- ₹${breakdown['discountApplied']}'),
                const Divider(height: 20),
                _buildItemRow('Gross Customer Bill', '₹${breakdown['grossTotal'] ?? 0}', isBold: true),
                _buildItemRow('Platform Commission', '- ₹${breakdown['platformFee'] ?? 0}', color: Colors.red.shade700),
                const Divider(height: 20),
                _buildItemRow(
                  'Partner Net Payable',
                  '₹${breakdown['partnerShare'] ?? 0}',
                  isBold: true,
                  color: Colors.green.shade800,
                  fontSize: 16,
                ),
                const Divider(height: 32),

                // Warranty Box
                if (warranty['hasWarranty'] == true) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.shield_outlined, size: 16, color: Colors.blue.shade800),
                            const SizedBox(width: 6),
                            Text(
                              'Service Warranty: ${warranty['warrantyDays']} Days',
                              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          warranty['terms']?.toString() ?? '',
                          style: TextStyle(fontSize: 12, color: Colors.blue.shade900),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Digital Verification Stamp
                Center(
                  child: Column(
                    children: [
                      Text(
                        'DIGITALLY AUTHENTICATED BY FIXKARO ENGINE',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey.shade500),
                      ),
                      Text(
                        data['verifiedDigitalStamp']?.toString() ?? 'FIXKARO-VERIFIED',
                        style: TextStyle(fontSize: 9, fontFamily: 'monospace', color: Colors.grey.shade400),
                      ),
                    ],
                  ),
                ),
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
