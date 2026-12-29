import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';
import '../../booking/data/cash_payment_recorder.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../booking/domain/booking_model.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/presentation/pay_online.dart';
import '../../../core/services/localization_service.dart';

class CustomerPaymentStatusView extends StatefulWidget {
  final BookingModel booking;
  /// How a payment is taken; tests pass their own.
  final Future<bool> Function(BuildContext context, BookingModel booking) payOnline;
  const CustomerPaymentStatusView({super.key, required this.booking, this.payOnline = payOnlineForBooking});

  @override
  State<CustomerPaymentStatusView> createState() => _CustomerPaymentStatusViewState();
}

class _CustomerPaymentStatusViewState extends State<CustomerPaymentStatusView> {
  bool _retrying = false;

  Future<void> _retryPayment() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      final navigator = Navigator.of(context);
      if (await widget.payOnline(context, widget.booking)) {
        await BookingRepository.instance.syncBookingsFromBackend();
        if (mounted) navigator.pop();
      }
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final status = booking.paymentStatus;
    final isFailed = status == 'Payment Failed';
    final isRefunded = status == 'Refunded';
    final isSuccess = status == 'Paid Online' || status == 'Paid in Cash';
    final isPending = !isFailed && !isRefunded && !isSuccess;

    return Scaffold(
      appBar: AppBar(title: Text(tr('customer_payment_status.payment_status'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    isFailed
                        ? Icons.error_outline_rounded
                        : isRefunded
                            ? Icons.money_off_rounded
                            : isPending
                                ? Icons.hourglass_top_rounded
                                : Icons.check_circle_outline_rounded,
                    size: 64,
                    color: isFailed
                        ? FixKaroDesignSystem.errorRose
                        : isRefunded
                            ? Colors.amber.shade700
                            : isPending
                                ? FixKaroTheme.softFawn
                                : FixKaroDesignSystem.successGreen,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isFailed
                        ? tr('customer_payment_status.failed')
                        : isRefunded
                            ? tr('customer_payment_status.refunded')
                            : isPending
                                ? tr('customer_payment_status.pending')
                                : tr('customer_payment_status.success'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isFailed
                        ? tr('customer_payment_status.failed_desc')
                        : isRefunded
                            ? tr('customer_payment_status.refunded_desc')
                            : isPending
                                ? tr('customer_payment_status.pending_desc')
                                : tr('customer_payment_status.success_desc'),
                    style: const TextStyle(color: FixKaroTheme.mutedText),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr('customer_payment_status.amount', {'totalPrice': booking.totalPrice.toStringAsFixed(2)}),
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  if (booking.paymentMethod.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      tr('customer_payment_status.method', {'paymentMethod': booking.paymentMethodLabel}),
                      style: const TextStyle(color: FixKaroTheme.mutedText),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (isFailed &&
                      FeatureFlagService.instance.offerOnlinePayment &&
                      !CashPaymentRecorder.blocksOnlinePayment(booking.id)) ...[
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      key: const Key('payment_status_retry'),
                      onPressed: _retrying ? null : _retryPayment,
                      icon: _retrying
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh_rounded),
                      label: Text(tr('customer_payment_status.retry_payment')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroTheme.softFawn,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                  if (isSuccess || isRefunded) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                      label: Text(tr('customer_payment_status.back_to_booking')),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
