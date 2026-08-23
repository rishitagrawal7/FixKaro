class PriceBreakdown {
  const PriceBreakdown({
    required this.basePrice,
    required this.serviceFee,
    required this.discountAmount,
    required this.tax,
    required this.totalAmount,
    this.appliedCouponCode,
  });

  final double basePrice;
  final double serviceFee;
  final double discountAmount;
  final double tax;
  final double totalAmount;
  final String? appliedCouponCode;

  double get subtotal => basePrice + serviceFee;
}

class PricingEngine {
  PricingEngine._();

  static const double defaultServiceFee = 49.0;
  static const double gstRate = 0.05; // 5% GST

  static PriceBreakdown calculate({
    required double basePrice,
    double serviceFee = defaultServiceFee,
    double discountAmount = 0.0,
    String? couponCode,
  }) {
    final effectiveBase = basePrice < 0 ? 0.0 : basePrice;
    final effectiveFee = serviceFee < 0 ? 0.0 : serviceFee;
    final subtotal = effectiveBase + effectiveFee;
    final effectiveDiscount = discountAmount > subtotal ? subtotal : discountAmount;
    final taxableAmount = subtotal - effectiveDiscount;
    final tax = double.parse((taxableAmount * gstRate).toStringAsFixed(2));
    final total = double.parse((taxableAmount + tax).toStringAsFixed(2));

    return PriceBreakdown(
      basePrice: effectiveBase,
      serviceFee: effectiveFee,
      discountAmount: effectiveDiscount,
      tax: tax,
      totalAmount: total,
      appliedCouponCode: couponCode,
    );
  }

  static double parsePriceString(String priceString) {
    final priceMatches = RegExp(r'\d+').allMatches(priceString);
    if (priceMatches.isNotEmpty) {
      return double.tryParse(priceMatches.first.group(0)!) ?? 299.0;
    }
    return 299.0;
  }
}
