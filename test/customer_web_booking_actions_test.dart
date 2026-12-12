import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_booking_details_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The booking popup offers only what the server allows at each stage: cancel and reschedule
/// before the specialist sets off, cancel until work starts, and neither once work has started.
void main() {
  final list = (jsonDecode(File('test/fixtures/customer/bookings.json').readAsStringSync()) as Map)['data'] as List;
  BookingModel withStatus(String status) =>
      BookingModel.fromJson({...Map<String, dynamic>.from(list.first as Map), 'status': status});

  Future<void> show(WidgetTester tester, String status) async {
    tester.view.physicalSize = const Size(1366, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SizedBox(width: 640, height: 2300, child: CustomerWebBookingDetailsModal(booking: withStatus(status)))),
    ));
    await tester.pump();
  }

  for (final (status, cancel, reschedule, code) in [
    ('CONFIRMED', true, true, true),
    ('WORKER_EN_ROUTE', true, false, true),
    ('WORK_IN_PROGRESS', false, false, false),
  ]) {
    testWidgets('$status: cancel $cancel, reschedule $reschedule, arrival code $code', (tester) async {
      await show(tester, status);
      expect(find.text(tr('cancel_booking')), cancel ? findsWidgets : findsNothing);
      expect(find.text(tr('web.booking_details.reschedule')), reschedule ? findsOneWidget : findsNothing);
      expect(find.text(tr('web.booking_details.doorstep_verification_pin')), code ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('the cancel dialog states the fee rule and the booking reference, readable by screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, 'CONFIRMED');
    await tester.tap(find.text(tr('cancel_booking')).last);
    await tester.pumpAndSettle();
    final booking = withStatus('CONFIRMED');
    expect(find.bySemanticsLabel(RegExp(RegExp.escape(booking.cancellationNotice))), findsOneWidget);
    expect(find.textContaining(booking.bookingReference!), findsWidgets);
    expect(find.textContaining(booking.id), findsNothing);
    handle.dispose();
  });

  // The web app had no way to say the professional never came
  for (final (status, hoursFromNow, offered) in [('ASSIGNED', -1, true), ('WORKER_EN_ROUTE', -1, true), ('ASSIGNED', 2, false), ('CONFIRMED', -1, false), ('COMPLETED', -1, false)]) {
    testWidgets('no-show report for $status, slot ${hoursFromNow}h from now: $offered', (tester) async {
      tester.view.physicalSize = const Size(1366, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final booking = withStatus(status).copyWith(date: DateTime.now().add(Duration(hours: hoursFromNow)));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SizedBox(width: 640, height: 2900, child: CustomerWebBookingDetailsModal(booking: booking))),
      ));
      await tester.pump();
      expect(find.byKey(const Key('report_worker_no_show')), offered ? findsOneWidget : findsNothing);
    });
  }
}
