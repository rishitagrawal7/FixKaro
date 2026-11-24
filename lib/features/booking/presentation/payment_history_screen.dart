import 'package:flutter/material.dart';

import '../data/booking_repository.dart';
import 'payment_receipt_screen.dart';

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
        _payments = data.expand<Map<String, dynamic>>((booking) {
          final payments = (booking['payments'] as List<dynamic>?) ?? [];
          return payments.map<Map<String, dynamic>>((p) => {
                ...p as Map<String, dynamic>,
                'bookingId': booking['id'],
              });
        }).toList();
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

  Future<void> _retry(Map<String, dynamic> payment) async {
    final bookingId = payment['bookingId'] as String? ?? '';
    setState(() => payment['_retrying'] = true);
    try {
      final result = await BookingRepository.instance.retryPayment(bookingId);
      if (!mounted) return;
      if (result != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment retry initiated. Check status shortly.')),
        );
        await _loadHistory();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Retry failed. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Retry error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => payment.remove('_retrying'));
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

  bool _isRetryable(String? status) {
    final s = status?.toUpperCase();
    return s == 'FAILED' || s == 'PENDING' || s == 'CREATED';
  }

  String _formatAmount(dynamic amountPaise) {
    final paise = (amountPaise as num?)?.toInt() ?? 0;
    return '?${(paise / 100).toStringAsFixed(2)}';
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return 'â€”';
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
        title: const Text('Payment History'),
        actions: [
          IconButton(
            onPressed: _loadHistory,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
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
                        ElevatedButton(onPressed: _loadHistory, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : _payments.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey),
                          SizedBox(height: 16),
                          Text('No payment history yet.', style: TextStyle(color: Colors.grey)),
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
                          final refunds = (p['refunds'] as List<dynamic>?) ?? [];
                          final totalRefundedPaise = refunds.fold<int>(0, (sum, r) {
                            return sum + ((r as Map)['amountPaise'] as num? ?? 0).toInt();
                          });
                          final isRetrying = p['_retrying'] == true;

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
                                        'Order: ${p['gatewayOrderId']}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: Colors.grey[600]),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    if (p['bookingId'] != null)
                                      Text(
                                        'Booking: ${(p['bookingId'] as String).substring(0, 8)}â€¦',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: Colors.grey[600]),
                                      ),
                                    Text(
                                      _formatDate(p['updatedAt'] as String?),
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
                                          'Refunded: ${_formatAmount(totalRefundedPaise)} '
                                          '(${refunds.length} refund${refunds.length > 1 ? "s" : ""})',
                                          style: const TextStyle(
                                              color: Colors.indigo, fontSize: 12),
                                        ),
                                      ),
                                    ],
                                    if (_isRetryable(status)) ...[
                                      const SizedBox(height: 12),
                                      SizedBox(
                                        width: double.infinity,
                                        child: OutlinedButton.icon(
                                          onPressed: isRetrying ? null : () => _retry(p),
                                          icon: isRetrying
                                              ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child: CircularProgressIndicator(strokeWidth: 2),
                                                )
                                              : const Icon(Icons.refresh_rounded, size: 16),
                                          label: Text(isRetrying ? 'Retryingâ€¦' : 'Retry Payment'),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 4),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        'Tap for details & receipt',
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
