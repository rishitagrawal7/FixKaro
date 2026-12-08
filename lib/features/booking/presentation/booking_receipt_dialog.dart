import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/pdf_receipt_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../customer/presentation/customer_invoice_view.dart';
import '../domain/booking_model.dart';

class BookingReceiptDialog extends StatelessWidget {
  const BookingReceiptDialog({
    super.key,
    required this.booking,
  });

  final BookingModel booking;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Receipt Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: FixKaroTheme.softFawn,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.receipt_rounded,
                      color: FixKaroTheme.carbonBlack,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FixKaro Official Receipt',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'Receipt & Booking Summary',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Booking & Payment Meta
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Booking ID', style: Theme.of(context).textTheme.bodySmall),
                        Text(
                          booking.displayReference,
                          style: Theme.of(context).textTheme.labelLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Date & Time', style: Theme.of(context).textTheme.bodySmall),
                        Text(
                          '${booking.formattedDate} (${booking.timeSlot})',
                          style: Theme.of(context).textTheme.labelLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Address & Service Info
              FixKaroSectionCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Service Requested', style: Theme.of(context).textTheme.bodySmall),
                    Text(booking.service.name, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text('Service Address', style: Theme.of(context).textTheme.bodySmall),
                    Text(
                      '${booking.address.title}: ${booking.address.fullAddress}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Pricing Breakdown Table
              Text('Payment Breakdown', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _ReceiptRow(
                label: 'Base Price',
                value: '₹${booking.basePrice.toStringAsFixed(0)}',
              ),
              const SizedBox(height: 4),
              if (booking.expressFee > 0) ...[
                _ReceiptRow(label: 'Express fee', value: '₹${booking.expressFee.toStringAsFixed(2)}'),
                const SizedBox(height: 4),
              ],
              if (booking.discountAmount > 0) ...[
                const SizedBox(height: 4),
                _ReceiptRow(
                  label: 'Coupon Discount (${booking.couponCode ?? ''})',
                  value: '-₹${booking.discountAmount.toStringAsFixed(0)}',
                  valueColor: FixKaroDesignSystem.successGreen,
                ),
              ],
              const SizedBox(height: 4),
              _ReceiptRow(
                label: 'Taxes & GST',
                value: '₹${booking.tax.toStringAsFixed(2)}',
              ),
              if (booking.extraWork > 0) ...[
                const SizedBox(height: 4),
                _ReceiptRow(label: 'Extra work', value: '₹${booking.extraWork.toStringAsFixed(2)}'),
              ],
              const Divider(height: 20),
              Row(
                children: [
                  Text(
                    'Total Amount',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Spacer(),
                  Text(
                    '₹${booking.totalPrice.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: FixKaroTheme.carbonBlack,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    'Payment Status: ',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    booking.paymentStatus,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: booking.paymentStatus == 'Paid Online'
                              ? FixKaroDesignSystem.successGreen
                              : FixKaroDesignSystem.warningAmber,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    'Method: ${booking.paymentMethod}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Actions
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CustomerInvoiceView(booking: booking),
                          ),
                        );
                      },
                      icon: const Icon(Icons.description_outlined, size: 18),
                      label: const Text('View Invoice'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => PdfReceiptService.shareReceipt(context, booking),
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Download / Share'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: valueColor,
              ),
        ),
      ],
    );
  }
}
