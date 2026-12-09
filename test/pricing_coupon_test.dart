import 'package:fixkaro_app/core/services/localization_service.dart';
import 'dart:convert';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/features/booking/data/coupon_repository.dart';
import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('PricingEngine tests', () {
    test('Calculates standard breakdown correctly', () {
      final breakdown = PricingEngine.calculate(basePrice: 299.0);
      expect(breakdown.basePrice, 299.0);
      expect(breakdown.serviceFee, 0);
      expect(breakdown.subtotal, 299.0);
      expect(breakdown.discountAmount, 0.0);
      expect(breakdown.tax, 53.82); // 18% of 299, as the server charges
      expect(breakdown.totalAmount, 352.82);
    });

    test('Calculates discount breakdown correctly with flat coupon', () {
      final breakdown = PricingEngine.calculate(
        basePrice: 300.0,
        serviceFee: 50.0,
        discountAmount: 50.0,
        couponCode: 'FIXKARO50',
      );

      expect(breakdown.subtotal, 350.0);
      expect(breakdown.discountAmount, 50.0);
      expect(breakdown.tax, 63.0); // 18% of 350: GST is on the price before discount
      expect(breakdown.totalAmount, 363.0);
    });
  });

  group('CouponRepository tests', () {
    final repo = CouponRepository.instance;

    test('Validates FIXKARO50 flat discount via server API', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path.contains('/coupons/validate')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'isValid': true,
                'discountAmount': 50.0,
                'discountPaise': 5000,
                'message': 'Coupon FIXKARO50 applied! Saved ₹50.',
                'coupon': {
                  'code': 'FIXKARO50',
                  'title': '₹50 Flat Discount',
                  'description': 'Flat ₹50 off',
                  'type': 'flat',
                  'value': 50.0,
                  'minOrderAmount': 299.0,
                  'expiryDate': '2026-12-31T23:59:59.000Z'
                }
              }
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{"error": "not found"}', 404);
      });

      final apiClient = ApiClient(httpClient: mockClient);
      final result = await repo.validateCoupon('FIXKARO50', 350.0, apiClient: apiClient);
      expect(result.isValid, isTrue);
      expect(result.discountAmount, 50.0);
      expect(result.coupon?.code, 'FIXKARO50');
    });

    test('Rejects coupon when minimum order requirement is not met', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'error': {
              'code': 'MIN_ORDER_NOT_MET',
              'message': 'Minimum booking amount of ₹499 required for this coupon.'
            }
          }),
          400,
          headers: {'content-type': 'application/json'},
        );
      });

      final apiClient = ApiClient(httpClient: mockClient);
      final result = await repo.validateCoupon('MONSOON20', 300.0, apiClient: apiClient);
      expect(result.isValid, isFalse);
      expect(result.message, tr('err_coupon_min_order'));
    });

    test('Rejects invalid coupon code', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'error': {
              'code': 'COUPON_NOT_FOUND',
              'message': 'Coupon code \'INVALIDCODE\' is invalid or does not exist.'
            }
          }),
          404,
          headers: {'content-type': 'application/json'},
        );
      });

      final apiClient = ApiClient(httpClient: mockClient);
      final result = await repo.validateCoupon('INVALIDCODE', 500.0, apiClient: apiClient);
      expect(result.isValid, isFalse);
      expect(result.message, tr('err_coupon_invalid'));
    });
  });
}
