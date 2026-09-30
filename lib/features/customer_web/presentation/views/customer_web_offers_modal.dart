import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';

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

  const OfferCoupon({
    required this.code,
    required this.title,
    required this.description,
    required this.discountTag,
    required this.minOrder,
    required this.expiry,
    required this.badgeColor,
    this.isExpiringSoon = false,
    this.isPersonalized = false,
    this.terms = 'Standard FixKaro promo rules apply. Valid on online payments and pay on completion. Cannot be clubbed with other coupon codes.',
  });
}

class CustomerWebOffersModal extends StatefulWidget {
  final ValueChanged<String>? onApplyCoupon;

  const CustomerWebOffersModal({
    super.key,
    this.onApplyCoupon,
  });

  static const List<OfferCoupon> availableCoupons = [
    OfferCoupon(
      code: 'FIXKARO150',
      title: 'Flat ₹150 Off on Repairs',
      description: 'Get flat ₹150 off on all electrician, plumbing and appliance repair visits.',
      discountTag: 'FLAT ₹150 OFF',
      minOrder: 'Min. order ₹500',
      expiry: 'Valid till 31 Dec 2026',
      badgeColor: FixKaroDesignSystem.successGreen,
      terms: 'Applicable once per customer. Minimum cart value of ₹500 required.',
    ),
    OfferCoupon(
      code: 'FIXKARO50',
      title: 'Instant ₹50 Savings',
      description: 'Save ₹50 instantly on any repair or maintenance service with no minimum order.',
      discountTag: 'FLAT ₹50 OFF',
      minOrder: 'No minimum order',
      expiry: 'Valid all year',
      badgeColor: FixKaroTheme.softFawn,
      terms: 'No minimum order value required. Valid on all domestic home repair categories.',
    ),
    OfferCoupon(
      code: 'LOYALTY20',
      title: 'Exclusive Member Reward: 20% Off',
      description: 'Special perk for FixKaro Club members. Get 20% discount up to ₹300.',
      discountTag: '20% OFF EXCLUSIVE',
      minOrder: 'Min. order ₹400',
      expiry: 'Expires in 3 days',
      badgeColor: Color(0xFF8B5CF6),
      isPersonalized: true,
      isExpiringSoon: true,
      terms: 'Exclusive for FixKaro Club members with 50+ coins. Maximum discount ₹300.',
    ),
    OfferCoupon(
      code: 'WELCOME10',
      title: 'New Customer Special: 10% Off',
      description: 'First time on FixKaro? Enjoy 10% discount up to ₹200 on your first booking.',
      discountTag: '10% OFF',
      minOrder: 'Min. order ₹300',
      expiry: 'For new customers',
      badgeColor: FixKaroDesignSystem.warningAmber,
      terms: 'Valid only on the first confirmed booking for a verified mobile number.',
    ),
    OfferCoupon(
      code: 'REFER100',
      title: 'Referral Bonus Coupon',
      description: 'Reward code from your friend invitation. Flat ₹100 instant discount.',
      discountTag: '₹100 REFERRAL',
      minOrder: 'Min. order ₹350',
      expiry: 'Expires in 5 days',
      badgeColor: FixKaroDesignSystem.successGreen,
      isPersonalized: true,
      isExpiringSoon: true,
      terms: 'Valid on first service visit after successful referral code registration.',
    ),
    OfferCoupon(
      code: 'AMCPRO20',
      title: 'FixKaro Shield AMC 20% Off',
      description: 'Get 20% discount on annual maintenance plans with 2 free inspection visits.',
      discountTag: '20% OFF AMC',
      minOrder: 'Annual plans',
      expiry: 'Limited period offer',
      badgeColor: FixKaroDesignSystem.successGreen,
      terms: 'Valid exclusively on FixKaro Shield Pro and Family annual packages.',
    ),
  ];

  static Future<void> show(
    BuildContext context, {
    ValueChanged<String>? onApplyCoupon,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: FixKaroDesignSystem.cardSurface,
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

  @override
  State<CustomerWebOffersModal> createState() => _CustomerWebOffersModalState();
}

class _CustomerWebOffersModalState extends State<CustomerWebOffersModal> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Set<String> _expandedTerms = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<OfferCoupon> get _filteredCoupons {
    if (_searchQuery.trim().isEmpty) {
      return CustomerWebOffersModal.availableCoupons;
    }
    final q = _searchQuery.toLowerCase();
    return CustomerWebOffersModal.availableCoupons.where((c) {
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
        content: Text('Coupon code $code copied to clipboard!'),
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
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.local_offer_rounded,
                      color: FixKaroTheme.carbonBlack,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Offers & Coupons Center',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.carbonBlack,
                        ),
                      ),
                      Text(
                        'Apply promo codes for instant savings',
                        style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                      ),
                    ],
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close, color: FixKaroTheme.mutedText),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Search Bar
          TextField(
            controller: _searchController,
            style: const TextStyle(fontSize: 13, color: FixKaroTheme.carbonBlack),
            decoration: InputDecoration(
              hintText: 'Search promo code or offer...',
              hintStyle: TextStyle(color: FixKaroTheme.mutedText.withValues(alpha: 0.6), fontSize: 13),
              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: FixKaroTheme.softFawn),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 16, color: FixKaroTheme.mutedText),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: FixKaroDesignSystem.heroSurface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: FixKaroTheme.softFawn, width: 2),
              ),
            ),
            onChanged: (val) => setState(() => _searchQuery = val),
          ),
          const SizedBox(height: 16),

          // Coupon List
          if (coupons.isEmpty)
            const Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_off_rounded, size: 48, color: FixKaroTheme.mutedText),
                    SizedBox(height: 8),
                    Text(
                      'No matching offers found',
                      style: TextStyle(fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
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
                      color: FixKaroDesignSystem.heroSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: coupon.isPersonalized
                            ? FixKaroTheme.softFawn.withValues(alpha: 0.6)
                            : FixKaroDesignSystem.cardBorder,
                        width: coupon.isPersonalized ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Wrap(
                              spacing: 6,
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
                                      color: coupon.badgeColor == FixKaroTheme.softFawn
                                          ? FixKaroTheme.carbonBlack
                                          : coupon.badgeColor,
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
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.hourglass_bottom_rounded, size: 11, color: FixKaroDesignSystem.errorRose),
                                        SizedBox(width: 3),
                                        Text('Expiring Soon', style: TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 10, fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                  ),
                                if (coupon.isPersonalized)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text('For You', style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 10, fontWeight: FontWeight.bold)),
                                  ),
                              ],
                            ),
                            // Code & Copy
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: FixKaroDesignSystem.cardSurface,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: FixKaroTheme.carbonBlack.withValues(alpha: 0.2),
                                    ),
                                  ),
                                  child: Text(
                                    coupon.code,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                      fontSize: 12,
                                      color: FixKaroTheme.carbonBlack,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                IconButton(
                                  icon: const Icon(Icons.copy_rounded, size: 16, color: FixKaroTheme.mutedText),
                                  tooltip: 'Copy Code',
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
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: FixKaroTheme.carbonBlack,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          coupon.description,
                          style: const TextStyle(
                            fontSize: 12,
                            color: FixKaroTheme.mutedText,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Terms & Apply Row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '${coupon.minOrder} • ${coupon.expiry}',
                                  style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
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
                                    isExpanded ? 'Hide T&C' : 'T&C',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: FixKaroTheme.carbonBlack,
                                      decoration: TextDecoration.underline,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            ElevatedButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onApplyCoupon?.call(coupon.code);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: FixKaroTheme.carbonBlack,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                elevation: 0,
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const Text('Apply', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),

                        // Expanded T&C
                        if (isExpanded) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.ivoryMist,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              coupon.terms,
                              style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText, height: 1.3),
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
