import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../booking/data/coupon_repository.dart';
import '../../../booking/domain/coupon_model.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/services/localization_service.dart';

class OfferCoupon {
  final String code;
  final String title;
  final String description;
  final String discountTag;
  final String minOrder;
  final String expiry;
  final Color badgeColor;
  final bool isExpiringSoon;
  final bool isPersonalized;
  final String terms;

  OfferCoupon({
    required this.code,
    required this.title,
    required this.description,
    required this.discountTag,
    required this.minOrder,
    required this.expiry,
    required this.badgeColor,
    this.isExpiringSoon = false,
    this.isPersonalized = false,
    this.terms = '',
  });

  factory OfferCoupon.fromCoupon(CouponModel c) {
    final value = c.value.toStringAsFixed(0);
    final cap = c.maxDiscountAmount;
    final days = c.expiryDate.difference(DateTime.now()).inDays;
    return OfferCoupon(
      code: c.code,
      title: c.title,
      description: c.description,
      discountTag: c.type == CouponType.percentage ? tr('web.offers.off', {'value': value}) : tr('web.offers.off_2', {'value': value}),
      minOrder: c.minOrderAmount > 0 ? tr('web.offers.min_order', {'minOrderAmount': c.minOrderAmount.toStringAsFixed(0)}) : tr('web.offers.no_minimum_order'),
      expiry: c.hasExpiry ? tr('web.offers.valid_till', {'day': c.expiryDate.day, 'month': c.expiryDate.month, 'year': c.expiryDate.year}) : tr('web.offers.no_expiry_date'),
      badgeColor: FixKaroDesignSystem.successGreen,
      isExpiringSoon: c.hasExpiry && days <= 3,
      terms: cap == null ? tr('web.offers.one_coupon_per_booking') : tr('web.offers.up_to_off_one_coupon', {'cap': cap.toStringAsFixed(0)}),
    );
  }
}

class CustomerWebOffersModal extends StatefulWidget {
  final ValueChanged<String>? onApplyCoupon;

  const CustomerWebOffersModal({
    super.key,
    this.onApplyCoupon,
  });

  static Future<void> show(
    BuildContext context, {
    ValueChanged<String>? onApplyCoupon,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
          child: CustomerWebOffersModal(onApplyCoupon: onApplyCoupon),
        ),
      ),
    );
  }

  static Future<void> showBottomSheet(
    BuildContext context, {
    ValueChanged<String>? onApplyCoupon,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.85,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: CustomerWebOffersModal(onApplyCoupon: onApplyCoupon),
          ),
        ),
      ),
    );
  }

  @override
  State<CustomerWebOffersModal> createState() => _CustomerWebOffersModalState();
}

class _CustomerWebOffersModalState extends State<CustomerWebOffersModal> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Set<String> _expandedTerms = {};
  List<OfferCoupon> _coupons = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final coupons = await CouponRepository.instance.fetchCoupons();
    if (!mounted) return;
    setState(() {
      _coupons = coupons.map(OfferCoupon.fromCoupon).toList();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<OfferCoupon> get _filteredCoupons {
    if (_searchQuery.trim().isEmpty) {
      return _coupons;
    }
    final q = _searchQuery.toLowerCase();
    return _coupons.where((c) {
      return c.code.toLowerCase().contains(q) ||
          c.title.toLowerCase().contains(q) ||
          c.description.toLowerCase().contains(q) ||
          c.discountTag.toLowerCase().contains(q);
    }).toList();
  }

  void _copyCouponCode(BuildContext context, String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr('web.offers.coupon_code_copied_to_clipboard', {'code': code})),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final coupons = _filteredCoupons;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.local_offer_rounded,
                        color: FixKaroDesignSystem.brandNavy,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('web.offers.offers_coupons_center'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            tr('web.offers.apply_promo_codes_for_instant'),
                            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Search Bar
          TextField(
            controller: _searchController,
            style: TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy),
            decoration: InputDecoration(
              hintText: tr('web.offers.search_promo_code_or_offer'),
              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: FixKaroDesignSystem.brandNavy),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 16, color: Color(0xFF64748B)),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(10)),
                borderSide: BorderSide(color: FixKaroDesignSystem.brandNavy, width: 2),
              ),
            ),
            onChanged: (val) => setState(() => _searchQuery = val),
          ),
          const SizedBox(height: 16),

          // Coupon List
          if (coupons.isEmpty)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.search_off_rounded, size: 48, color: Color(0xFF64748B)),
                    const SizedBox(height: 8),
                    Text(
                      tr('web.offers.no_matching_offers_found'),
                      style: TextStyle(fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                    ),
                  ],
                ),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: coupons.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (ctx, index) {
                  final coupon = coupons[index];
                  final isExpanded = _expandedTerms.contains(coupon.code);

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: coupon.isPersonalized
                            ? FixKaroDesignSystem.brandOrange
                            : const Color(0xFFE2E8F0),
                        width: coupon.isPersonalized ? 1.5 : 1.0,
                      ),
                      boxShadow: FixKaroDesignSystem.dimensionalShadow(
                        elevation: coupon.isPersonalized ? 3 : 2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: coupon.badgeColor.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: coupon.badgeColor.withValues(alpha: 0.3)),
                                    ),
                                    child: Text(
                                      coupon.discountTag,
                                      style: TextStyle(
                                        color: coupon.badgeColor,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                  if (coupon.isExpiringSoon)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.hourglass_bottom_rounded, size: 11, color: FixKaroDesignSystem.errorRose),
                                          SizedBox(width: 3),
                                          Text(tr('web.offers.expiring_soon'), style: TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 10, fontWeight: FontWeight.bold)),
                                        ],
                                      ),
                                    ),
                                  if (coupon.isPersonalized)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(tr('web.offers.for_you'), style: TextStyle(color: FixKaroDesignSystem.brandOrange, fontSize: 10, fontWeight: FontWeight.bold)),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Code & Copy
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  child: Text(
                                    coupon.code,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                      fontSize: 12,
                                      color: FixKaroDesignSystem.brandNavy,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                IconButton(
                                  icon: const Icon(Icons.copy_rounded, size: 16, color: Color(0xFF64748B)),
                                  tooltip: tr('web.offers.copy_code'),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                  onPressed: () => _copyCouponCode(context, coupon.code),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          coupon.title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          coupon.description,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Terms & Apply Row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      tr('web.offers.text', {'minOrder': coupon.minOrder, 'expiry': coupon.expiry}),
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: () => setState(() {
                                      if (isExpanded) {
                                        _expandedTerms.remove(coupon.code);
                                      } else {
                                        _expandedTerms.add(coupon.code);
                                      }
                                    }),
                                    child: Text(
                                      isExpanded ? tr('web.offers.hide_t_c') : 'T&C',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: FixKaroDesignSystem.brandNavy,
                                        decoration: TextDecoration.underline,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onApplyCoupon?.call(coupon.code);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: FixKaroDesignSystem.brandOrange,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                elevation: 2,
                                shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                                visualDensity: VisualDensity.compact,
                              ),
                              child: Text(tr('web.offers.apply'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),

                        // Expanded T&C
                        if (isExpanded) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              coupon.terms,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.3),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
