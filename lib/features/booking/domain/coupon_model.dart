enum CouponType { percentage, flat }

class CouponModel {
  const CouponModel({
    required this.code,
    required this.title,
    required this.description,
    required this.type,
    required this.value,
    this.minOrderAmount = 0.0,
    this.maxDiscountAmount,
    required this.expiryDate,
  });

  final String code;
  final String title;
  final String description;
  final CouponType type;
  final double value; // percentage (e.g. 15 for 15%) or flat amount (e.g. 50 for ₹50 off)
  final double minOrderAmount;
  final double? maxDiscountAmount;
  final DateTime expiryDate;

  bool get isExpired => DateTime.now().isAfter(expiryDate);

  double calculateDiscount(double subtotal) {
    if (subtotal < minOrderAmount || isExpired) {
      return 0.0;
    }

    if (type == CouponType.flat) {
      return value > subtotal ? subtotal : value;
    } else {
      double discount = subtotal * (value / 100.0);
      if (maxDiscountAmount != null && discount > maxDiscountAmount!) {
        discount = maxDiscountAmount!;
      }
      return discount;
    }
  }
}

class CouponValidationResult {
  const CouponValidationResult({
    required this.isValid,
    this.coupon,
    this.discountAmount = 0.0,
    this.message,
  });

  final bool isValid;
  final CouponModel? coupon;
  final double discountAmount;
  final String? message;
}
