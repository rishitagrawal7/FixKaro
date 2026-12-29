import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/pdf_receipt_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../customer/presentation/customer_invoice_view.dart';
import '../domain/booking_model.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';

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
                          tr(booking.isPaymentSettled ? 'booking_receipt.fixkaro_official_receipt' : 'booking_receipt.booking_summary_title'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          tr('booking_receipt.receipt_booking_summary'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          tr('receipt_gst_pending'),
                          key: const Key('receipt_gst_pending'),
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
                        Text(tr('booking_receipt.booking_id'), style: Theme.of(context).textTheme.bodySmall),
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
                        Text(tr('booking_receipt.date_time'), style: Theme.of(context).textTheme.bodySmall),
                        Text(
                          tr('booking_receipt.fmt_formatteddate_timeslot', {'formattedDate': booking.formattedDate, 'timeSlot': timeSlotLabel(booking.timeSlot)}),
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
                    Text(tr('booking_receipt.service_requested'), style: Theme.of(context).textTheme.bodySmall),
                    Text(booking.service.name, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(tr('booking_receipt.service_address'), style: Theme.of(context).textTheme.bodySmall),
                    Text(
                      tr('booking_receipt.fmt_title_fulladdress', {'title': booking.address.title, 'fullAddress': booking.address.fullAddress}),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Pricing Breakdown Table
              Text(tr('booking_receipt.payment_breakdown'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _ReceiptRow(
                label: tr('booking_receipt.base_price'),
                value: '₹${booking.basePrice.toStringAsFixed(0)}',
              ),
              const SizedBox(height: 4),
              if (booking.lateFee > 0) ...[
                _ReceiptRow(label: tr('receipt_label_late_fee'), value: '₹${booking.lateFee.toStringAsFixed(2)}'),
                const SizedBox(height: 4),
              ],
              if (booking.expressFee > 0) ...[
                _ReceiptRow(label: tr('booking_receipt.express_fee'), value: '₹${booking.expressFee.toStringAsFixed(2)}'),
                const SizedBox(height: 4),
              ],
              if (booking.discountAmount > 0) ...[
                const SizedBox(height: 4),
                _ReceiptRow(
                  label: tr('booking_receipt.coupon_discount', {'couponCode': booking.couponCode ?? ''}),
                  value: '-₹${booking.discountAmount.toStringAsFixed(0)}',
                  valueColor: FixKaroDesignSystem.successGreen,
                ),
              ],
              const SizedBox(height: 4),
              _ReceiptRow(
                label: tr('booking_receipt.taxes_gst'),
                value: '₹${booking.tax.toStringAsFixed(2)}',
              ),
              if (booking.extraWork > 0) ...[
                const SizedBox(height: 4),
                _ReceiptRow(label: tr('booking_receipt.extra_work'), value: '₹${booking.extraWork.toStringAsFixed(2)}'),
              ],
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('booking_receipt.total_amount'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    tr('booking_receipt.fmt_amount_totalprice', {'totalPrice': booking.totalPrice.toStringAsFixed(2)}),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: FixKaroTheme.carbonBlack,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    tr('booking_receipt.payment_status'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    booking.paymentStatusLabel,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: booking.paymentStatus == 'Paid Online'
                              ? FixKaroDesignSystem.successGreen
                              : FixKaroDesignSystem.warningAmber,
                        ),
                  ),
                  Text(
                    tr('booking_receipt.method', {'paymentMethod': booking.paymentMethodLabel}),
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
                      label: Text(tr('booking_receipt.view_invoice')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => PdfReceiptService.shareReceipt(context, booking),
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: Text(tr('booking_receipt.download_share')),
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
