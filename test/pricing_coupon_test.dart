import 'package:fixkaro_app/features/booking/data/coupon_repository.dart';
import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PricingEngine tests', () {
    test('Calculates standard breakdown correctly', () {
      final breakdown = PricingEngine.calculate(basePrice: 299.0);
      expect(breakdown.basePrice, 299.0);
      expect(breakdown.serviceFee, 49.0);
      expect(breakdown.subtotal, 348.0);
      expect(breakdown.discountAmount, 0.0);
      expect(breakdown.tax, 17.4); // 5% of 348
      expect(breakdown.totalAmount, 365.4);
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
      expect(breakdown.tax, 15.0); // 5% of (350 - 50 = 300)
      expect(breakdown.totalAmount, 315.0);
    });
  });

  group('CouponRepository tests', () {
    final repo = CouponRepository.instance;

    test('Validates FIXKARO50 flat discount', () {
      final result = repo.validateCoupon('FIXKARO50', 350.0);
      expect(result.isValid, isTrue);
      expect(result.discountAmount, 50.0);
    });

    test('Rejects coupon when minimum order requirement is not met', () {
      final result = repo.validateCoupon('MONSOON20', 300.0);
      expect(result.isValid, isFalse);
      expect(result.message, contains('Minimum order amount'));
    });

    test('Rejects invalid coupon code', () {
      final result = repo.validateCoupon('INVALIDCODE', 500.0);
      expect(result.isValid, isFalse);
      expect(result.message, contains('Invalid coupon code'));
    });
  });
}
