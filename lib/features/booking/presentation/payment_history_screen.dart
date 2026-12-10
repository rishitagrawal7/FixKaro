import 'package:flutter/material.dart';

import '../data/booking_repository.dart';
import 'payment_receipt_screen.dart';
import '../../../core/services/localization_service.dart';

class PaymentHistoryScreen extends StatefulWidget {
  const PaymentHistoryScreen({super.key});

  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  List<Map<String, dynamic>> _payments = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await BookingRepository.instance.fetchPaymentHistory();
      if (!mounted) return;
      setState(() {
        _payments = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load payment history.';
        _isLoading = false;
      });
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

  IconData _statusIcon(String? status) {
    switch (status?.toUpperCase()) {
      case 'CAPTURED':
        return Icons.check_circle_outline_rounded;
      case 'PENDING':
      case 'CREATED':
        return Icons.schedule_rounded;
      case 'FAILED':
        return Icons.cancel_outlined;
      case 'REFUNDED':
        return Icons.replay_rounded;
      case 'PARTIALLY_REFUNDED':
        return Icons.incomplete_circle_rounded;
      default:
        return Icons.help_outline_rounded;
    }
  }

  String _statusLabel(String? status) {
    switch (status?.toUpperCase()) {
      case 'CAPTURED':
        return 'Payment Captured';
      case 'PENDING':
      case 'CREATED':
        return 'Payment Pending';
      case 'FAILED':
        return 'Payment Failed';
      case 'REFUNDED':
        return 'Refunded';
      case 'PARTIALLY_REFUNDED':
        return 'Partially Refunded';
      default:
        return status ?? 'Unknown';
    }
  }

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('payment_history.payment_history')),
        actions: [
          IconButton(
            onPressed: _loadHistory,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('payment_history.refresh'),
          )
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded, size: 48, color: Colors.grey),
                        const SizedBox(height: 16),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton(onPressed: _loadHistory, child: Text(tr('payment_history.retry'))),
                      ],
                    ),
                  ),
                )
              : _payments.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey),
                          SizedBox(height: 16),
                          Text(tr('payment_history.no_payment_history_yet'), style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadHistory,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _payments.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final p = _payments[index];
                          final status = p['status'] as String?;
                          final statusColor = _statusColor(status);
                          final refunds = ((p['refunds'] as List<dynamic>?) ?? [])
                              .where((r) => (r as Map)['status'] != 'FAILED')
                              .toList();
                          final totalRefundedPaise = refunds.fold<int>(0, (sum, r) {
                            return sum + ((r as Map)['amountPaise'] as num? ?? 0).toInt();
                          });

                          return Card(
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: statusColor.withValues(alpha: 0.3), width: 1),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PaymentReceiptScreen(
                                      payment: p,
                                      refunds: refunds
                                          .map((r) => r as Map<String, dynamic>)
                                          .toList(),
                                    ),
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(_statusIcon(status), color: statusColor, size: 20),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _statusLabel(status),
                                            style: TextStyle(
                                              color: statusColor,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          _formatAmount(p['amountPaise']),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    if (p['gatewayOrderId'] != null)
                                      Text(
                                        tr('payment_history.order', {'p': p['gatewayOrderId']}),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: Colors.grey[600]),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    if (p['bookingReference'] != null)
                                      Text(
                                        tr('payment_history.booking', {'p': p['bookingReference']}),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: Colors.grey[600]),
                                      ),
                                    Text(
                                      _formatDate(p['createdAt'] as String?),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: Colors.grey[500]),
                                    ),
                                    if (refunds.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.indigo.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          tr(refunds.length > 1 ? 'payment_history.refunded_refunds' : 'payment_history.refunded_refund', {'totalRefundedPaise': _formatAmount(totalRefundedPaise), 'refunds': refunds.length}),
                                          style: const TextStyle(
                                              color: Colors.indigo, fontSize: 12),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 4),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        tr('payment_history.tap_for_details_receipt'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: Colors.grey[400], fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
