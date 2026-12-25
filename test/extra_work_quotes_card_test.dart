import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'dart:convert';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/coupon_model.dart';
import 'package:fixkaro_app/features/booking/presentation/extra_work_quotes_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Booking extends Fake implements BookingModel {
  @override
  String get id => 'b1';
}

void main() {
  late String status;
  late List<String> answers;

  Future<void> pump(WidgetTester tester) async {
    final client = MockClient((request) async {
      Object data;
      if (request.url.path.endsWith('/respond')) {
        answers.add(request.body);
        status = 'APPROVED';
        data = {'status': status};
      } else if (request.url.path.endsWith('/extra-work-quotes')) {
        data = [
          if (status.isNotEmpty)
            {'id': 'EQ-1', 'title': 'New tap', 'description': '', 'totalAmountPaise': 15000, 'status': status},
        ];
      } else {
        data = {'amountDuePaise': 15000};
      }
      return http.Response(jsonEncode({'success': true, 'data': data}), 200,
          headers: {'content-type': 'application/json'});
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ExtraWorkQuotesCard(booking: _Booking(), apiClient: ApiClient(httpClient: client)),
      ),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() => answers = []);

  testWidgets('shows nothing without extra work', (tester) async {
    status = '';
    await pump(tester);
    expect(find.text('Extra work'), findsNothing);
  });

  testWidgets('customer approves and is offered the balance', (tester) async {
    FeatureFlagService.instance.setForTesting({'online_payments_enabled': true});
    addTearDown(() => FeatureFlagService.instance.setForTesting({}));
    status = 'PENDING_CUSTOMER_APPROVAL';
    await pump(tester);
    expect(find.text('Pay ₹150 online'), findsNothing);
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(answers.single, contains('APPROVE'));
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Pay ₹150 online'), findsOneWidget);
  });

  test('reads server coupons in paise', () {
    final flat = CouponModel.fromJson({'code': 'A', 'type': 'FLAT', 'valuePaise': 5000, 'minOrderPaise': 20000});
    expect(flat.value, 50);
    expect(flat.minOrderAmount, 200);
    final percent = CouponModel.fromJson(
        {'code': 'B', 'type': 'PERCENTAGE', 'valuePaise': 10, 'maxDiscountPaise': 10000});
    expect(percent.calculateDiscount(500), 50);
    expect(percent.maxDiscountAmount, 100);
  });
}
