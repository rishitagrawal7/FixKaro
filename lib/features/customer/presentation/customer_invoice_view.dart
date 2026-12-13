import 'package:flutter/material.dart';
import '../../../core/services/pdf_receipt_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../booking/domain/booking_model.dart';
import '../../../core/services/localization_service.dart';

class CustomerInvoiceView extends StatelessWidget {
  final BookingModel booking;
  const CustomerInvoiceView({super.key, required this.booking});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('customer_invoice.receipt')),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: tr('customer_invoice.download_share_receipt_pdf'),
            onPressed: () => PdfReceiptService.shareReceipt(context, booking),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('FixKaro', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: FixKaroTheme.softFawn)),
          const SizedBox(height: 4),
          Text(tr('customer_invoice.receipt'), style: TextStyle(fontSize: 14, color: FixKaroTheme.mutedText)),
          Text(tr('receipt_gst_pending'), key: const Key('receipt_gst_pending'), style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
          const Divider(height: 24),
          _item(tr('receipt_label_booking'), booking.displayReference),
          _item(tr('receipt_label_service'), booking.service.name),
          _item(tr('receipt_label_date'), booking.date.toIso8601String().split('T').first),
          _item(tr('receipt_label_price'), '₹${booking.basePrice.toStringAsFixed(2)}'),
          if (booking.lateFee > 0) _item(tr('receipt_label_late_fee'), '₹${booking.lateFee.toStringAsFixed(2)}'),
          if (booking.expressFee > 0) _item(tr('receipt_label_express'), '₹${booking.expressFee.toStringAsFixed(2)}'),
          if (booking.discountAmount > 0) _item(tr('receipt_label_discount'), '-₹${booking.discountAmount.toStringAsFixed(2)}'),
          _item(tr('receipt_label_taxes'), '₹${booking.tax.toStringAsFixed(2)}'),
          if (booking.extraWork > 0) _item(tr('receipt_label_extra_work'), '₹${booking.extraWork.toStringAsFixed(2)}'),
          _item(tr('receipt_label_total'), '₹${booking.totalPrice.toStringAsFixed(2)}'),
          _item(tr('receipt_label_payment'), booking.paymentMethodLabel),
          _item(tr('receipt_label_status'), booking.paymentStatusLabel),
          const SizedBox(height: 12),
          Text(tr('customer_invoice.thank_you_for_choosing_fixkaro'), style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
        ]))),
      ]),
    );
  }

  Widget _item(String l, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(l, style: const TextStyle(fontWeight: FontWeight.w500)), Text(v, style: const TextStyle(fontWeight: FontWeight.bold))]));
}
