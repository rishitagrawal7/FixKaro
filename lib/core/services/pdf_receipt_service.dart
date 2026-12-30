import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../features/booking/domain/booking_model.dart';
import '../l10n/strings_common.dart';

class PdfReceiptService {
  PdfReceiptService._();

  static Uint8List generateReceiptPdfBytes(BookingModel booking) {
    final buffer = StringBuffer();

    // Standard PDF 1.4 document structure
    final objects = <String>[];

    // Object 1: Catalog
    objects.add('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj');

    // Object 2: Pages
    objects.add('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj');

    // Content stream text elements
    final contentStream = StringBuffer();
    contentStream.writeln('BT');
    
    // Header
    contentStream.writeln('/F2 20 Tf');
    contentStream.writeln('50 780 Td');
    contentStream.writeln('(FixKaro Home Services) Tj');

    contentStream.writeln('/F1 10 Tf');
    contentStream.writeln('0 -18 Td');
    contentStream.writeln('(${booking.isPaymentSettled ? 'Service Receipt' : 'Booking Summary'}) Tj');

    contentStream.writeln('/F1 9 Tf');

    // Horizontal Rule
    contentStream.writeln('0 -14 Td');
    contentStream.writeln('(------------------------------------------------------------------------------------------------------------------------) Tj');

    // Meta details
    contentStream.writeln('/F2 11 Tf');
    contentStream.writeln('0 -22 Td');
    contentStream.writeln('(Booking Details) Tj');

    contentStream.writeln('/F1 9 Tf');
    contentStream.writeln('0 -16 Td');
    final sanitizedId = booking.displayReference.replaceAll('(', '[').replaceAll(')', ']');
    contentStream.writeln('(Booking: $sanitizedId) Tj');

    contentStream.writeln('0 -14 Td');
    final sanitizedDate = '${booking.formattedDate} (${booking.timeSlot})'.replaceAll('(', '[').replaceAll(')', ']');
    contentStream.writeln('(Service Schedule: $sanitizedDate) Tj');

    contentStream.writeln('0 -14 Td');
    final sanitizedStatus = booking.status.replaceAll('(', '[').replaceAll(')', ']');
    contentStream.writeln('(Status: $sanitizedStatus | Payment: ${booking.paymentStatus} via ${booking.paymentMethod}) Tj');

    contentStream.writeln('0 -14 Td');
    final sanitizedAddress = '${booking.address.title}: ${booking.address.fullAddress}'.replaceAll('(', '[').replaceAll(')', ']');
    contentStream.writeln('(Address: $sanitizedAddress) Tj');

    // Breakdown header
    contentStream.writeln('0 -20 Td');
    contentStream.writeln('(------------------------------------------------------------------------------------------------------------------------) Tj');
    contentStream.writeln('/F2 11 Tf');
    contentStream.writeln('0 -18 Td');
    contentStream.writeln('(Itemized Charges & Tax Breakdown) Tj');

    contentStream.writeln('/F1 9 Tf');
    contentStream.writeln('0 -16 Td');
    final sanitizedServiceName = booking.service.name.replaceAll('(', '[').replaceAll(')', ']');
    contentStream.writeln('(Service: $sanitizedServiceName: Rs. ${booking.basePrice.toStringAsFixed(2)}) Tj');

    for (final (label, amount) in [
      ('Express fee', booking.expressFee),
      ('Earlier late-cancellation fee', booking.lateFee),
      ('Discount', -booking.discountAmount),
      ('Taxes & GST', booking.tax),
      ('Extra work', booking.extraWork),
    ]) {
      if (amount == 0) continue;
      contentStream.writeln('0 -14 Td');
      contentStream.writeln('($label: ${amount < 0 ? '-' : ''}Rs. ${amount.abs().toStringAsFixed(2)}) Tj');
    }

    contentStream.writeln('0 -18 Td');
    contentStream.writeln('/F2 13 Tf');
    contentStream.writeln('(Total: Rs. ${booking.totalPrice.toStringAsFixed(2)}) Tj');

    contentStream.writeln('0 -14 Td');
    contentStream.writeln('/F1 9 Tf');
    contentStream.writeln('(${booking.isPaymentSettled ? 'This is not a GST invoice.' : 'Booking summary, not paid yet. This is not a receipt or a GST invoice.'}) Tj');

    // Policy & Warranty Note
    contentStream.writeln('0 -24 Td');
    contentStream.writeln('/F2 10 Tf');
    // The PDF font is Latin only, so the receipt stays in English
    contentStream.writeln('(${commonStrings['en']!['receipt.warranty_title']}) Tj');

    contentStream.writeln('0 -14 Td');
    contentStream.writeln('/F1 8.5 Tf');
    contentStream.writeln('(Every completed service includes a 30-day warranty. Free professional rework if issue recurs.) Tj');

    contentStream.writeln('0 -14 Td');
    contentStream.writeln('(Authorized Digital Computer-Generated Receipt. No physical signature required.) Tj');

    contentStream.writeln('ET');

    final contentStr = contentStream.toString();
    final contentBytes = utf8.encode(contentStr);

    // Object 4: Content Stream
    objects.add('4 0 obj\n<< /Length ${contentBytes.length} >>\nstream\n$contentStr\nendstream\nendobj');

    // Object 5: Font F1 (Helvetica)
    objects.add('5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj');

    // Object 6: Font F2 (Helvetica-Bold)
    objects.add('6 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj');

    // Object 3: Page (references Object 4, 5, 6)
    objects.add('3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R /F2 6 0 R >> >> >>\nendobj');

    // Assemble final PDF
    buffer.write('%PDF-1.4\n');
    final offsets = <int>[];
    for (final obj in objects) {
      offsets.add(buffer.length);
      buffer.write('$obj\n');
    }

    final xrefOffset = buffer.length;
    buffer.write('xref\n0 ${objects.length + 1}\n');
    buffer.write('0000000000 65535 f \n');
    for (final offset in offsets) {
      buffer.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }

    buffer.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n');
    buffer.write('startxref\n$xrefOffset\n%%EOF\n');

    return Uint8List.fromList(utf8.encode(buffer.toString()));
  }

  static Future<void> shareReceipt(BuildContext context, BookingModel booking) async {
    try {
      final pdfBytes = generateReceiptPdfBytes(booking);
      final filename = 'FixKaro_Receipt_${booking.id}.pdf';

      final file = XFile.fromData(
        pdfBytes,
        mimeType: 'application/pdf',
        name: filename,
      );

      await SharePlus.instance.share(
        ShareParams(
          files: [file],
          subject: commonStrings['en']!['receipt.share_subject']!.replaceAll('{id}', booking.id),
          text: 'Here is your official FixKaro service receipt for ${booking.service.name}.',
        ),
      );
    } catch (e) {
      debugPrint('PdfReceiptService: shareReceipt error: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to share receipt: $e')),
        );
      }
    }
  }
}
