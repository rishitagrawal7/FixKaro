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
    this.hasExpiry = true,
  });

  final String code;
  final String title;
  final String description;
  final CouponType type;
  final double value; // percentage (e.g. 15 for 15%) or flat amount (e.g. 50 for ₹50 off)
  final double minOrderAmount;
  final double? maxDiscountAmount;
  final DateTime expiryDate;
  final bool hasExpiry;

  factory CouponModel.fromJson(Map<String, dynamic> json) {
    final typeStr = (json['type'] as String?)?.toLowerCase() ?? 'flat';
    // The server's coupons use paise; a percentage is a plain number in both formats
    double? rupees(String key) {
      final paise = json[key] as num?;
      return paise == null ? null : paise / 100;
    }

    final isPercentage = typeStr == 'percentage';
    final expiry = json['expiryDate'] ?? json['validUntil'];
    return CouponModel(
      code: json['code'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      type: isPercentage ? CouponType.percentage : CouponType.flat,
      value: (json['value'] as num?)?.toDouble() ??
          (isPercentage ? (json['valuePaise'] as num?)?.toDouble() : rupees('valuePaise')) ??
          0.0,
      minOrderAmount: (json['minOrderAmount'] as num?)?.toDouble() ?? rupees('minOrderPaise') ?? 0.0,
      maxDiscountAmount: (json['maxDiscountAmount'] as num?)?.toDouble() ?? rupees('maxDiscountPaise'),
      // Most coupons run until admin switches them off
      expiryDate: (expiry is String ? DateTime.tryParse(expiry) : null) ?? DateTime(2100),
      hasExpiry: expiry is String,
    );
  }

  Map<String, dynamic> toJson() => {
    'code': code,
    'title': title,
    'description': description,
    'type': type == CouponType.percentage ? 'percentage' : 'flat',
    'value': value,
    'minOrderAmount': minOrderAmount,
    'maxDiscountAmount': maxDiscountAmount,
    'expiryDate': expiryDate.toIso8601String(),
  };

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
