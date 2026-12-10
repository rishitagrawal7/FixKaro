import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_receipt_dialog.dart';
import 'package:fixkaro_app/features/customer/presentation/customer_invoice_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/real_font.dart';

/// A receipt is a receipt: it says the GST invoice is pending and never shows a GSTIN.
void main() {
  setUpAll(loadRealFont);
  final list = (jsonDecode(File('test/fixtures/customer/bookings.json').readAsStringSync()) as Map)['data'] as List;
  final booking = BookingModel.fromJson(Map<String, dynamic>.from(list.first as Map));

  for (final MapEntry(key: name, value: screen) in {
    'receipt dialog': () => Scaffold(body: SingleChildScrollView(child: BookingReceiptDialog(booking: booking))),
    'receipt page': () => CustomerInvoiceView(booking: booking),
  }.entries) {
    testWidgets('$name marks the GST invoice as pending', (tester) async {
      tester.view.physicalSize = const Size(400, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: screen()));
      await tester.pump();
      expect(find.byKey(const Key('receipt_gst_pending')), findsOneWidget);
      expect(find.text(tr('receipt_gst_pending')), findsOneWidget);
      expect(find.textContaining('GSTIN'), findsNothing);
      expect(find.textContaining('Tax Invoice'), findsNothing);
    });
  }
}
