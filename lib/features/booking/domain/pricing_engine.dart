class PriceBreakdown {
  const PriceBreakdown({
    required this.basePrice,
    required this.serviceFee,
    required this.discountAmount,
    required this.tax,
    required this.totalAmount,
    this.appliedCouponCode,
    this.expressFee = 0,
  });

  final double basePrice;
  final double serviceFee;
  final double discountAmount;
  final double tax;
  final double totalAmount;
  final String? appliedCouponCode;
  final double expressFee;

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

  static const double defaultServiceFee = 0;
  static const double defaultCommissionRate = 0.15; // 15% Platform Commission
  /// GST in basis points, as the server is configured (see PricingConfigService).
  static int gstBasisPoints = 1800;
  static double get standardGstRate => gstBasisPoints / 10000;
  static String get gstPercentLabel => (gstBasisPoints / 100).toStringAsFixed(gstBasisPoints % 100 == 0 ? 0 : 1);

  static int toPaise(double rupees) => (rupees * 100).round();
  static double fromPaise(int paise) => paise / 100.0;
  static int roundToRupee(double amount) => amount.round();

  static PriceBreakdown calculate({
    required double basePrice,
    double serviceFee = defaultServiceFee,
    double discountAmount = 0.0,
    String? couponCode,
    double? taxRate,
  }) {
    final effectiveBase = basePrice < 0 ? 0.0 : basePrice;
    final effectiveFee = serviceFee < 0 ? 0.0 : serviceFee;
    final subtotal = effectiveBase + effectiveFee;
    final effectiveDiscount = discountAmount > subtotal ? subtotal : discountAmount;
    final taxableAmount = subtotal - effectiveDiscount;
    final currentTaxRate = taxRate ?? standardGstRate;
    final tax = double.parse((subtotal * currentTaxRate).toStringAsFixed(2));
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

  /// Calculates authoritative statutory pricing in paise (18% GST by default),
  /// matching backend calculation:
  /// itemSubtotalPaise = unitPricePaise * quantity
  /// taxPaise = (itemSubtotalPaise * 1800) / 10000
  /// totalPaise = itemSubtotalPaise - discountPaise + taxPaise
  /// Example: ?199 base -> 19900 paise, 18% GST = 3582 paise (?35.82), total = 23482 paise (?234.82) -> rounded ?235.
  static Map<String, dynamic> calculateAuthoritative({
    required double basePrice,
    int quantity = 1,
    double discountRupees = 0.0,
    double serviceFeeRupees = 0.0,
    int? taxRateBasisPoints,
  }) {
    final rate = taxRateBasisPoints ?? gstBasisPoints;
    final safeQty = quantity < 1 ? 1 : quantity;
    final unitPricePaise = toPaise(basePrice);
    final serviceSubtotalPaise = unitPricePaise * safeQty;
    final feePaise = toPaise(serviceFeeRupees);
    final subtotalPaise = serviceSubtotalPaise + feePaise;

    final discountPaise = toPaise(discountRupees).clamp(0, subtotalPaise);
    final taxablePaise = subtotalPaise - discountPaise;
    final taxPaise = ((taxablePaise * rate) ~/ 10000);
    final totalPaise = taxablePaise + taxPaise;

    final totalRupees = fromPaise(totalPaise);
    final roundedRupees = totalRupees.round();

    return {
      'unitPricePaise': unitPricePaise,
      'unitPriceRupees': fromPaise(unitPricePaise),
      'quantity': safeQty,
      'subtotalPaise': subtotalPaise,
      'subtotalRupees': fromPaise(subtotalPaise),
      'discountPaise': discountPaise,
      'discountRupees': fromPaise(discountPaise),
      'taxBasisPoints': rate,
      'taxPaise': taxPaise,
      'taxRupees': fromPaise(taxPaise),
      'totalPaise': totalPaise,
      'totalRupees': totalRupees,
      'roundedRupees': roundedRupees,
    };
  }

  /// Computes safe final payable amount ensuring wallet and coins deduction
  /// never exceed total and never produce a negative payable amount.
  static Map<String, double> calculateNetPayable({
    required double totalAmount,
    required double walletBalance,
    required bool useWallet,
    required int loyaltyCoinsToRedeem,
  }) {
    final effectiveWallet = useWallet ? walletBalance.clamp(0.0, totalAmount) : 0.0;
    final afterWallet = (totalAmount - effectiveWallet).clamp(0.0, double.infinity);
    final effectiveCoins = loyaltyCoinsToRedeem.toDouble().clamp(0.0, afterWallet);
    final finalPayable = (afterWallet - effectiveCoins).clamp(0.0, double.infinity);

    return {
      'effectiveWallet': effectiveWallet,
      'effectiveCoins': effectiveCoins,
      'finalPayable': finalPayable,
    };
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

  /// Convenience method: calculates a [PriceBreakdown] from an [Iterable] of
  /// items that expose a numeric [itemTotal] getter.
  ///
  /// Used by both the mobile [CartRepository.calculatePricing()] path and
  /// [CustomerWebBookingView._computeBreakdown()] to guarantee identical
  /// platform fee (₹49), GST and coupon calculations on every platform.
  ///
  /// Example
  /// ```dart
  /// final breakdown = PricingEngine.calculateForItems(
  ///   cartItems,
  ///   discountAmount: 50.0,
  ///   couponCode: 'FIXKARO50',
  /// );
  /// ```
  static PriceBreakdown calculateForItems(
    Iterable<({double itemTotal})> items, {
    double serviceFee = defaultServiceFee,
    double discountAmount = 0.0,
    String? couponCode,
    double? taxRate,
  }) {
    final subtotal = items.fold<double>(
      0.0,
      (sum, item) => sum + item.itemTotal,
    );
    return calculate(
      basePrice: subtotal,
      serviceFee: serviceFee,
      discountAmount: discountAmount,
      couponCode: couponCode,
      taxRate: taxRate,
    );
  }

  static double parsePriceString(String priceString) {
    final priceMatches = RegExp(r'\d+').allMatches(priceString);
    if (priceMatches.isNotEmpty) {
      return double.tryParse(priceMatches.first.group(0)!) ?? 0;
    }
    return 0;
  }
}
