import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../booking/domain/booking_model.dart';
import '../../booking/presentation/select_payment_screen.dart';

class CustomerPaymentStatusView extends StatelessWidget {
  final BookingModel booking;
  const CustomerPaymentStatusView({super.key, required this.booking});

  @override
  Widget build(BuildContext context) {
    final rawStatus = booking.paymentStatus.toUpperCase();
    final isFailed = rawStatus == 'FAILED' || rawStatus == 'PAYMENT_FAILED';
    final isPending = rawStatus == 'PENDING';
    final isRefunded = rawStatus == 'REFUNDED';
    final isSuccess = rawStatus == 'PAID' ||
        rawStatus == 'PAID_ONLINE' ||
        rawStatus == 'CAPTURED' ||
        rawStatus == 'SUCCESS' ||
        rawStatus == 'SUCCESSFUL';

    return Scaffold(
      appBar: AppBar(title: const Text('Payment Status')),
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
                        ? 'Payment Failed'
                        : isRefunded
                            ? 'Refunded'
                            : isPending
                                ? 'Payment Pending'
                                : 'Payment Successful',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isFailed
                        ? 'Your payment could not be processed. Please try again.'
                        : isRefunded
                            ? 'Your refund has been credited to your account.'
                            : isPending
                                ? 'Payment is being processed.'
                                : 'Your booking is confirmed and payment captured.',
                    style: const TextStyle(color: FixKaroTheme.mutedText),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Amount: ₹${booking.totalPrice.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  if (booking.paymentMethod.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Method: ${booking.paymentMethod}',
                      style: const TextStyle(color: FixKaroTheme.mutedText),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (isFailed) ...[
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () {
                        // Navigate back to payment screen to retry
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => SelectPaymentScreen(
                              service: booking.service,
                              address: booking.address,
                              date: booking.date,
                              timeSlot: booking.timeSlot,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry Payment'),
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
                      label: const Text('Back to Booking'),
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
