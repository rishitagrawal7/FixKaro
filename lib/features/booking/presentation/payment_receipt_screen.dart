import 'package:flutter/material.dart';

import '../data/booking_repository.dart';
import '../../../core/services/localization_service.dart';

class PaymentReceiptScreen extends StatefulWidget {
  const PaymentReceiptScreen({
    super.key,
    required this.payment,
    required this.refunds,
  });

  final Map<String, dynamic> payment;
  final List<Map<String, dynamic>> refunds;

  @override
  State<PaymentReceiptScreen> createState() => _PaymentReceiptScreenState();
}

class _PaymentReceiptScreenState extends State<PaymentReceiptScreen> {
  Map<String, dynamic>? _receipt;
  bool _isLoadingReceipt = false;
  String? _receiptError;

  String get _paymentId => widget.payment['paymentId'] as String? ?? '';

  String _formatAmount(dynamic amountPaise) {
    final paise = (amountPaise as num?)?.toInt() ?? 0;
    return '₹${(paise / 100).toStringAsFixed(2)}';
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return '—';
    try {
      final d = DateTime.parse(dateStr).toLocal();
      return '${d.day}/${d.month}/${d.year}  ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateStr;
    }
  }

  Color _statusColor(String? status) {
    switch (status?.toUpperCase()) {
      case 'CAPTURED':
        return Colors.green;
      case 'PENDING':
      case 'CREATED':
        return Colors.orange;
      case 'FAILED':
        return Colors.red;
      case 'REFUNDED':
        return Colors.blueGrey;
      case 'PARTIALLY_REFUNDED':
        return Colors.indigo;
      default:
        return Colors.grey;
    }
  }

  bool get _canViewReceipt {
    final s = (widget.payment['status'] as String?)?.toUpperCase();
    return s == 'CAPTURED' || s == 'REFUNDED' || s == 'PARTIALLY_REFUNDED';
  }

  Future<void> _fetchReceipt() async {
    if (!_canViewReceipt) return;
    setState(() {
      _isLoadingReceipt = true;
      _receiptError = null;
    });
    try {
      final result = await BookingRepository.instance.fetchPaymentReceipt(_paymentId);
      if (!mounted) return;
      setState(() {
        _receipt = result;
        _isLoadingReceipt = false;
        if (result == null) _receiptError = 'Receipt not yet available.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingReceipt = false;
        _receiptError = 'Unable to load receipt. Please check your connection and try again.';
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _fetchReceipt();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    final status = p['status'] as String?;
    final statusColor = _statusColor(status);
    final totalRefundedPaise = widget.refunds.fold<int>(0, (sum, r) {
      return sum + ((r['amountPaise'] as num?) ?? 0).toInt();
    });

    return Scaffold(
      appBar: AppBar(title: Text(tr('payment_receipt.payment_details'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: statusColor.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.payment_rounded, color: statusColor, size: 28),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status?.replaceAll('_', ' ') ?? 'Unknown',
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        _formatAmount(p['amountPaise']),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            _DetailCard(
              title: tr('payment_receipt.payment_information'),
              rows: [
                _DetailRow('Amount', _formatAmount(p['amountPaise'])),
                _DetailRow('Currency', p['currency'] as String? ?? 'INR'),
                _DetailRow('Status', status?.replaceAll('_', ' ') ?? '—'),
                _DetailRow('Date', _formatDate(p['createdAt'] as String?)),
                if (p['gatewayOrderId'] != null)
                  _DetailRow('Gateway Order ID', p['gatewayOrderId'] as String),
                if (p['gatewayPaymentId'] != null)
                  _DetailRow('Payment ID', p['gatewayPaymentId'] as String),
                if (p['bookingReference'] != null)
                  _DetailRow('Booking Ref', '${p['bookingReference']}'),
              ],
            ),

            if (widget.refunds.isNotEmpty) ...[
              const SizedBox(height: 16),
              _DetailCard(
                title: tr('payment_receipt.refunds', {'refunds': widget.refunds.length}),
                rows: [
                  ...widget.refunds.map((r) => _DetailRow(
                        _formatDate(r['createdAt'] as String?),
                        '${_formatAmount(r['amountPaise'])} — ${r['status'] ?? ''}',
                      )),
                  _DetailRow('Total Refunded', _formatAmount(totalRefundedPaise)),
                ],
              ),
            ],

            const SizedBox(height: 16),

            // Receipt section
            _DetailCard(
              title: tr('payment_receipt.receipt_invoice'),
              rows: _receiptRows(),
            ),

            if (_receiptError != null && !_isLoadingReceipt)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _receiptError!,
                  style: const TextStyle(color: Colors.orange, fontSize: 12),
                ),
              ),

            if (_canViewReceipt && _receipt == null && !_isLoadingReceipt)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  onPressed: _fetchReceipt,
                  icon: const Icon(Icons.receipt_outlined, size: 16),
                  label: Text(tr('payment_receipt.generate_receipt')),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<_DetailRow> _receiptRows() {
    if (_isLoadingReceipt) {
      return [const _DetailRow('Status', 'Loading receipt…')];
    }
    if (_receipt == null) {
      if (!_canViewReceipt) {
        return [const _DetailRow('Status', 'Receipt unavailable for this payment status.')];
      }
      return [const _DetailRow('Status', 'Not yet generated.')];
    }
    return [
      _DetailRow('Receipt No.', _receipt!['receiptNumber'] as String? ?? '—'),
      _DetailRow('Amount', _formatAmount(_receipt!['amountPaise'])),
      _DetailRow('Currency', _receipt!['currency'] as String? ?? 'INR'),
      _DetailRow('Payment Date', _formatDate(_receipt!['paymentDate'] as String?)),
      if (_receipt!['refundSummary'] != null)
        _DetailRow('Refund Summary', _receipt!['refundSummary'] as String),
    ];
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.title, required this.rows});

  final String title;
  final List<_DetailRow> rows;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const Divider(height: 16),
            ...rows.map((r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          r.label,
                          style: TextStyle(color: Colors.grey[600], fontSize: 13),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          r.value,
                          style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

class _DetailRow {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;
}
