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

class FinancialBreakdown {
  const FinancialBreakdown({
    required this.serviceTotal,
    required this.paymentAmount,
    required this.serviceFee,
    required this.tax,
    required this.discountAmount,
    required this.platformCommission,
    required this.commissionRate,
    required this.workerGross,
    required this.workerNet,
    required this.isCashPayment,
    required this.cashCollectedByWorker,
    required this.platformShareDue,
    required this.workerPayoutDue,
    required this.netSettlementDelta,
  });

  /// The service list price / base price (before platform fee and tax).
  final double serviceTotal;

  /// The total amount paid by customer / charged.
  final double paymentAmount;

  /// The convenience / platform fee charged to customer.
  final double serviceFee;

  /// Applicable GST/tax.
  final double tax;

  /// Promotional discount applied to customer.
  final double discountAmount;

  /// Platform commission fee deducted from service value.
  final double platformCommission;

  /// Commission percentage applied (e.g. 0.15 for 15%).
  final double commissionRate;

  /// Gross earnings credited for the worker's labor.
  final double workerGross;

  /// Worker net earnings after platform commission.
  final double workerNet;

  /// Whether customer paid via Cash on Delivery / Pay on Completion.
  final bool isCashPayment;

  /// Total physical cash collected and held by the worker.
  final double cashCollectedByWorker;

  /// Platform's total entitlement: Platform Commission + Service Fee + Tax.
  final double platformShareDue;

  /// Payout platform owes the worker (applicable on Online / Digital payments).
  final double workerPayoutDue;

  /// Net delta for settlement:
  /// Positive value: Platform transfers payout to Worker.
  /// Negative value: Worker holds surplus cash and must remit commission to Platform.
  final double netSettlementDelta;
}

class PricingEngine {
  PricingEngine._();

  static const double defaultServiceFee = 49.0;
  static const double defaultCommissionRate = 0.15; // 15% Platform Commission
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

  /// Calculates complete end-to-end financial integrity:
  /// Service Total -> Customer Payment -> Platform Commission -> Worker Net -> Cash/Online -> Settlement Delta
  static FinancialBreakdown calculateFinancials({
    required double basePrice,
    double serviceFee = defaultServiceFee,
    double discountAmount = 0.0,
    double commissionRate = defaultCommissionRate,
    bool isCashPayment = false,
  }) {
    final breakdown = calculate(
      basePrice: basePrice,
      serviceFee: serviceFee,
      discountAmount: discountAmount,
    );

    final effectiveCommissionRate = commissionRate.clamp(0.0, 1.0);
    final workerGross = breakdown.basePrice;
    final commission = double.parse((workerGross * effectiveCommissionRate).toStringAsFixed(2));
    final workerNet = double.parse((workerGross - commission).toStringAsFixed(2));
    final platformShare = double.parse((commission + breakdown.serviceFee + breakdown.tax).toStringAsFixed(2));

    final cashCollected = isCashPayment ? breakdown.totalAmount : 0.0;
    final workerPayout = isCashPayment ? 0.0 : workerNet;
    // On cash: worker has cashCollected. Worker earned workerNet.
    // Worker owes platform: cashCollected - workerNet = platformShare (negative delta).
    // On online: platform has totalAmount. Worker earned workerNet.
    // Platform owes worker: workerNet (positive delta).
    final netDelta = isCashPayment
        ? double.parse((workerNet - cashCollected).toStringAsFixed(2))
        : workerNet;

    return FinancialBreakdown(
      serviceTotal: breakdown.basePrice,
      paymentAmount: breakdown.totalAmount,
      serviceFee: breakdown.serviceFee,
      tax: breakdown.tax,
      discountAmount: breakdown.discountAmount,
      platformCommission: commission,
      commissionRate: effectiveCommissionRate,
      workerGross: workerGross,
      workerNet: workerNet,
      isCashPayment: isCashPayment,
      cashCollectedByWorker: cashCollected,
      platformShareDue: platformShare,
      workerPayoutDue: workerPayout,
      netSettlementDelta: netDelta,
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
