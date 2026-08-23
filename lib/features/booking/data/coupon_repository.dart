import '../domain/coupon_model.dart';

class CouponRepository {
  CouponRepository._internal();

  static final CouponRepository instance = CouponRepository._internal();

  final List<CouponModel> _coupons = [
    CouponModel(
      code: 'FIXKARO50',
      title: '₹50 Flat Discount',
      description: 'Get ₹50 off on all home service bookings above ₹299.',
      type: CouponType.flat,
      value: 50.0,
      minOrderAmount: 299.0,
      expiryDate: DateTime.now().add(const Duration(days: 30)),
    ),
    CouponModel(
      code: 'WELCOME10',
      title: '10% Welcome Offer',
      description: 'Get 10% instant discount up to ₹100 on your first booking.',
      type: CouponType.percentage,
      value: 10.0,
      minOrderAmount: 199.0,
      maxDiscountAmount: 100.0,
      expiryDate: DateTime.now().add(const Duration(days: 60)),
    ),
    CouponModel(
      code: 'MONSOON20',
      title: '20% Monsoon Special',
      description: 'Get 20% off on plumbing & electrical maintenance above ₹499.',
      type: CouponType.percentage,
      value: 20.0,
      minOrderAmount: 499.0,
      maxDiscountAmount: 150.0,
      expiryDate: DateTime.now().add(const Duration(days: 15)),
    ),
  ];

  List<CouponModel> getAvailableCoupons() {
    return List.unmodifiable(_coupons.where((c) => !c.isExpired));
  }

  CouponValidationResult validateCoupon(String code, double subtotal) {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      return const CouponValidationResult(
        isValid: false,
        message: 'Please enter a valid coupon code.',
      );
    }

    final match = _coupons.firstWhere(
      (c) => c.code == cleanCode,
      orElse: () => CouponModel(
        code: '',
        title: '',
        description: '',
        type: CouponType.flat,
        value: 0,
        expiryDate: DateTime.now(),
      ),
    );

    if (match.code.isEmpty) {
      return const CouponValidationResult(
        isValid: false,
        message: 'Invalid coupon code. Try FIXKARO50 or WELCOME10.',
      );
    }

    if (match.isExpired) {
      return CouponValidationResult(
        isValid: false,
        coupon: match,
        message: 'Coupon code $cleanCode has expired.',
      );
    }

    if (subtotal < match.minOrderAmount) {
      return CouponValidationResult(
        isValid: false,
        coupon: match,
        message:
            'Minimum order amount of ₹${match.minOrderAmount.toStringAsFixed(0)} required for this coupon.',
      );
    }

    final discount = match.calculateDiscount(subtotal);
    return CouponValidationResult(
      isValid: true,
      coupon: match,
      discountAmount: discount,
      message: 'Coupon $cleanCode applied! Saved ₹${discount.toStringAsFixed(0)}.',
    );
  }
}
