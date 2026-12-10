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
          const Divider(height: 24),
          _item('Booking', booking.displayReference),
          _item('Service', booking.service.name),
          _item('Date', booking.date.toIso8601String().split('T').first),
          _item('Price', '₹${booking.basePrice.toStringAsFixed(2)}'),
          if (booking.expressFee > 0) _item('Express fee', '₹${booking.expressFee.toStringAsFixed(2)}'),
          if (booking.discountAmount > 0) _item('Discount', '-₹${booking.discountAmount.toStringAsFixed(2)}'),
          _item('Taxes & GST', '₹${booking.tax.toStringAsFixed(2)}'),
          if (booking.extraWork > 0) _item('Extra work', '₹${booking.extraWork.toStringAsFixed(2)}'),
          _item('Total', '₹${booking.totalPrice.toStringAsFixed(2)}'),
          _item('Payment', booking.paymentMethod),
          _item('Status', booking.paymentStatus),
          const SizedBox(height: 12),
          Text(tr('customer_invoice.thank_you_for_choosing_fixkaro'), style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
        ]))),
      ]),
    );
  }

  Widget _item(String l, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(l, style: const TextStyle(fontWeight: FontWeight.w500)), Text(v, style: const TextStyle(fontWeight: FontWeight.bold))]));
}
