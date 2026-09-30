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

  factory CouponModel.fromJson(Map<String, dynamic> json) {
    final typeStr = (json['type'] as String?)?.toLowerCase() ?? 'flat';
    return CouponModel(
      code: json['code'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      type: typeStr == 'percentage' ? CouponType.percentage : CouponType.flat,
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
      minOrderAmount: (json['minOrderAmount'] as num?)?.toDouble() ?? 0.0,
      maxDiscountAmount: (json['maxDiscountAmount'] as num?)?.toDouble(),
      expiryDate: json['expiryDate'] != null
          ? DateTime.tryParse(json['expiryDate'] as String) ??
              DateTime.now().add(const Duration(days: 30))
          : DateTime.now().add(const Duration(days: 30)),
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
