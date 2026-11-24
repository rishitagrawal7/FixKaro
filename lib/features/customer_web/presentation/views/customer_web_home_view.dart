import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../home/data/location_state.dart';
import '../../../home/data/saved_services_repository.dart';
import '../widgets/dimensional_3d_card.dart';
import '../widgets/dimensional_house_illustration.dart';
import 'customer_web_offers_modal.dart';
import 'customer_web_location_modal.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../../../../core/widgets/fixkaro_service_image.dart';
import '../../../../core/services/app_config_service.dart';

class CustomerWebHomeView extends StatefulWidget {
  final ValueChanged<String>? onCategorySelected;
  final ValueChanged<PopularService>? onServiceSelected;
  final VoidCallback? onBrowseAll;

  const CustomerWebHomeView({
    super.key,
    this.onCategorySelected,
    this.onServiceSelected,
    this.onBrowseAll,
  });

  @override
  State<CustomerWebHomeView> createState() => _CustomerWebHomeViewState();
}

class _CustomerWebHomeViewState extends State<CustomerWebHomeView> {
  final _searchController = TextEditingController();
  final HomeRepository _homeRepository = const HomeRepository();
  int? _openFaqIndex = 0;

  final List<Map<String, dynamic>> _categories = [
    {
      'id': 'electrical',
      'name': 'Electrician',
      'icon': Icons.bolt_rounded,
      'emoji': 'âš¡',
      'count': '18+ services',
    },
    {
      'id': 'plumbing',
      'name': 'Plumber',
      'icon': Icons.water_drop_rounded,
      'emoji': 'ðŸ”§',
      'count': '14+ services',
    },
    {
      'id': 'appliance',
      'name': 'Appliance Repair',
      'icon': Icons.kitchen_rounded,
      'emoji': 'ðŸ ',
      'count': '22+ services',
    },
    {
      'id': 'carpentry',
      'name': 'Carpenter',
      'icon': Icons.handyman_rounded,
      'emoji': 'ðŸªµ',
      'count': '12+ services',
    },
    {
      'id': 'cleaning',
      'name': 'Cleaning & Pest',
      'icon': Icons.cleaning_services_rounded,
      'emoji': 'âœ¨',
      'count': '16+ services',
    },
    {
      'id': 'ac',
      'name': 'AC Service',
      'icon': Icons.ac_unit_rounded,
      'emoji': 'â„ï¸',
      'count': '10+ services',
    },
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    final isDesktop = CustomerWebResponsiveContainer.isDesktop(context);
    final query = _searchController.text.trim().toLowerCase();

    if (query.isNotEmpty) {
      final services = _homeRepository.getPopularServices().where((service) {
        final searchable = <String>[
          service.name,
          service.description,
          service.categoryId,
          ...service.keywords,
          ...service.tags,
        ].join(' ').toLowerCase();
        return searchable.contains(query);
      }).toList();

      return _buildSearchResults(
        context,
        services: services,
        isMobile: isMobile,
        isDesktop: isDesktop,
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. HERO BANNER â€” warm ivory matching mobile app heroSurface
          _buildHeroSection(context, isMobile: isMobile, isDesktop: isDesktop),

          // 2. CATEGORIES
          Container(
            color: FixKaroDesignSystem.ivoryMist,
            child: CustomerWebResponsiveContainer(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    context: context,
                    title: 'Explore Service Categories',
                    subtitle: 'Select a category to find verified repair specialists near you',
                    actionLabel: 'View All',
                    onAction: widget.onBrowseAll,
                  ),
                  const SizedBox(height: 24),
                  _buildCategoryGrid(isMobile: isMobile, isDesktop: isDesktop),
                ],
              ),
            ),
          ),

          _buildOffersBanner(context, isMobile: isMobile),

          _buildExpressHighlightBanner(context, isMobile: isMobile),

          // 3. POPULAR SERVICES â€” cardSurface section with warm border
          Container(
            decoration: const BoxDecoration(
              color: FixKaroDesignSystem.cardSurface,
              border: Border.symmetric(
                horizontal: BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
            ),
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: CustomerWebResponsiveContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    context: context,
                    title: 'Most Popular Home Repairs',
                    subtitle: 'Top-rated, guaranteed repairs booked by hundreds of customers daily',
                    actionLabel: 'Explore Catalog',
                    onAction: widget.onBrowseAll,
                  ),
                  const SizedBox(height: 28),
                  _buildPopularServicesGrid(isMobile: isMobile, isDesktop: isDesktop),
                ],
              ),
            ),
          ),

          // 4. HOW IT WORKS
          _buildHowItWorksSection(context, isMobile: isMobile, isDesktop: isDesktop),

          // 5. VALUE PROPOSITION â€” heroSurface warm cream
          Container(
            decoration: const BoxDecoration(
              color: FixKaroDesignSystem.heroSurface,
              border: Border(
                bottom: BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
            ),
            child: CustomerWebResponsiveContainer(
              padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.15)),
                    ),
                    child: const Text(
                      'WHY CHOOSE FIXKARO?',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: FixKaroDesignSystem.brandNavy,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'The Trusted Standard for Home Services',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: FixKaroDesignSystem.brandNavy,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 36),
                  _buildTrustBadgesGrid(isMobile: isMobile, isDesktop: isDesktop),
                ],
              ),
            ),
          ),

          // 6. VERIFIED PROS & SAFETY SPOTLIGHT
          _buildVerifiedProsSafetySection(context, isMobile: isMobile, isDesktop: isDesktop),

          // 7. FREQUENTLY ASKED QUESTIONS
          _buildFaqSection(context, isMobile: isMobile, isDesktop: isDesktop),

          // 9. FOOTER
          _buildFooter(context, isMobile: isMobile),
        ],
      ),
    );
  }

  Widget _buildHeroSection(BuildContext context, {required bool isMobile, required bool isDesktop}) {
    return Container(
      decoration: const BoxDecoration(
        color: FixKaroDesignSystem.heroSurface,
        border: Border(
          bottom: BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
      ),
      padding: EdgeInsets.symmetric(vertical: isMobile ? 36 : 56),
      child: CustomerWebResponsiveContainer(
        child: isDesktop
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Left Column: Text & Search
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHeroBadge(),
                        const SizedBox(height: 20),
                        const Text(
                          'Expert Home Repairs.\nDelivered On-Demand.',
                          style: TextStyle(
                            fontSize: 48,
                            fontWeight: FontWeight.w900,
                            color: FixKaroDesignSystem.brandNavy,
                            letterSpacing: -1.2,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Book trusted electricians, plumbers, appliance technicians, and carpenters in minutes with upfront pricing and transparent tracking.',
                          style: TextStyle(
                            fontSize: 16,
                            color: Color(0xFF4A5568),
                            height: 1.55,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _buildLocationPill(context),
                        const SizedBox(height: 24),
                        _buildHeroSearchBar(isMobile: isMobile),
                      ],
                    ),
                  ),
                  const SizedBox(width: 48),
                  // Right Column: Isometric 3D House Studio Illustration
                  Expanded(
                    flex: 5,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: FixKaroDesignSystem.dimensionalShadow(depth: 1.5),
                        ),
                        child: const DimensionalHouseIllustration(width: 400, height: 320),
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildHeroBadge(),
                  const SizedBox(height: 18),
                  Text(
                    'Expert Home Repairs.\nDelivered On-Demand.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isMobile ? 30 : 38,
                      fontWeight: FontWeight.w900,
                      color: FixKaroDesignSystem.brandNavy,
                      letterSpacing: -0.8,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: const Text(
                      'Book verified repair technicians with upfront pricing and live tracking.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF4A5568),
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _buildLocationPill(context),
                  const SizedBox(height: 20),
                  // Center miniature 3D house illustration on mobile/tablet
                  Container(
                    margin: const EdgeInsets.only(bottom: 24),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                      border: Border.all(color: Colors.white, width: 1.5),
                      boxShadow: FixKaroDesignSystem.dimensionalShadow(depth: 1.0),
                    ),
                    child: DimensionalHouseIllustration(
                      width: isMobile ? 260 : 320,
                      height: isMobile ? 180 : 220,
                    ),
                  ),
                  _buildHeroSearchBar(isMobile: isMobile),
                ],
              ),
      ),
    );
  }

  Widget _buildHeroBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.15)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.verified_rounded, color: FixKaroDesignSystem.brandNavy, size: 16),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '100% Background-Checked Professionals',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.9),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationPill(BuildContext context) {
    return ValueListenableBuilder<FixKaroLocationState>(
      valueListenable: CustomerWebLocationNotifier.instance.locationNotifier,
      builder: (ctx, loc, _) {
        return InkWell(
          onTap: () => CustomerWebLocationModal.show(context),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFCBD5E1)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0A1B2D).withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.location_on_rounded, size: 14, color: FixKaroDesignSystem.brandOrange),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Service Location: ${loc.displayName} (${loc.pincode ?? "110070"})',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'â€¢ Change',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: FixKaroDesignSystem.brandOrange,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroSearchBar({required bool isMobile}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
          boxShadow: FixKaroDesignSystem.dimensionalShadow(depth: 1.2),
        ),
        child: Row(
          children: [
            const SizedBox(width: 12),
            const Icon(Icons.search_rounded, color: FixKaroDesignSystem.brandOrange, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: FixKaroDesignSystem.brandNavy),
                decoration: InputDecoration(
                  hintText: 'Search "Fan Repair", "Leak Fix", "AC Gas"...',
                  hintStyle: TextStyle(
                    color: const Color(0xFF64748B).withValues(alpha: 0.8),
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {},
              ),
            ),
            ElevatedButton(
              onPressed: () => widget.onBrowseAll?.call(),
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.brandOrange,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(
                  horizontal: isMobile ? 16 : 24,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: const Text('Search', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }


  void _showServiceDetails(BuildContext context, PopularService service) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);

    Widget sheet = SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: FixKaroServiceImage.forService(
                service,
                width: double.infinity,
                height: 180,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    service.categoryId.toUpperCase(),
                    style: const TextStyle(
                      color: FixKaroDesignSystem.brandOrange,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              service.name,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: FixKaroDesignSystem.brandNavy,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.star_rounded, color: FixKaroDesignSystem.warningAmber, size: 18),
                const SizedBox(width: 4),
                Text(
                  '${service.rating.toStringAsFixed(1)} (120+ verified reviews)',
                  style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 14),
                const Icon(Icons.schedule, color: Color(0xFF64748B), size: 16),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    service.duration,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Service Overview',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
            ),
            const SizedBox(height: 6),
            Text(
              service.description,
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 20),
            const Text(
              "What's Included in FixKaro Visit",
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
            ),
            const SizedBox(height: 8),
            _buildIncludedBullet('Multi-point diagnostics & complete physical inspection'),
            _buildIncludedBullet('Professional service execution by verified specialist'),
            _buildIncludedBullet('30-Day FixKaro rework & satisfaction guarantee'),
            _buildIncludedBullet('Post-service cleanup and safety operation check'),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Standard Estimate', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                    Text(
                      service.price,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: FixKaroDesignSystem.brandNavy,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onServiceSelected?.call(service);
                      },
                      icon: const Icon(Icons.flash_on_rounded, size: 18),
                      label: const Text('Book This Service'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandNavy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (isMobile) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: FixKaroDesignSystem.cardSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => sheet,
      );
    } else {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: FixKaroDesignSystem.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: sheet,
          ),
        ),
      );
    }
  }

  Widget _buildIncludedBullet(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOffersBanner(BuildContext context, {required bool isMobile}) {
    final dynBanners = AppConfigService.instance.banners;
    final bannerTitle = dynBanners.isNotEmpty ? (dynBanners.first['title']?.toString() ?? 'Exclusive Offers & Coupons Available') : 'Exclusive Offers & Coupons Available';
    final bannerSub = dynBanners.isNotEmpty ? (dynBanners.first['subtitle']?.toString() ?? 'Save up to Flat ₹100-₹150 OFF on your bookings.') : 'Save up to Flat ₹100-₹150 OFF on your bookings.';

    return Container(
      margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            FixKaroDesignSystem.brandOrange.withValues(alpha: 0.12),
            Colors.white,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3)),
        boxShadow: FixKaroDesignSystem.dimensionalShadow(depth: 1.0),
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFF7ED),
                  Color(0xFFFFEDD5),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFDBA74).withValues(alpha: 0.5)),
            ),
            child: const Icon(Icons.local_offer_rounded, color: FixKaroDesignSystem.brandOrange, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bannerTitle,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: FixKaroDesignSystem.brandNavy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  bannerSub,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton(
            onPressed: () => CustomerWebOffersModal.show(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroDesignSystem.brandOrange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 1.5,
            ),
            child: const Text('View Deals', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults(
    BuildContext context, {
    required List<PopularService> services,
    required bool isMobile,
    required bool isDesktop,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      child: CustomerWebResponsiveContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search services...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {});
                  },
                ),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Search results',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: FixKaroDesignSystem.brandNavy),
            ),
            const SizedBox(height: 20),
            if (services.isEmpty)
              Center(
                child: Column(
                  children: [
                    const SizedBox(height: 60),
                    const Icon(Icons.search_off_rounded, size: 56, color: Color(0xFF64748B)),
                    const SizedBox(height: 12),
                    const Text('No services found', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      child: const Text('Clear search'),
                    ),
                  ],
                ),
              )
            else
              _buildPopularServicesGrid(
                isMobile: isMobile,
                isDesktop: isDesktop,
                servicesOverride: services,
                showAll: true,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required BuildContext context,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: FixKaroDesignSystem.brandNavy,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(foregroundColor: FixKaroDesignSystem.brandOrange),
            child: Row(
              children: [
                Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_rounded, size: 16),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCategoryGrid({required bool isMobile, required bool isDesktop}) {
    final columns = isMobile ? 2 : (isDesktop ? 6 : 3);

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: isMobile ? 0.74 : (isDesktop ? 0.88 : 0.87),
      ),
      itemCount: _categories.length,
      itemBuilder: (context, index) {
        final cat = _categories[index];
        final assetPath = FixKaroServiceImage.resolveCategoryAssetPath(
          cat['id'] as String,
          cat['name'] as String?,
        );

        return Dimensional3DCard(
          onTap: () => widget.onCategorySelected?.call(cat['name'] as String),
          elevation: 0.8,
          hoverTranslateY: -5.0,
          backgroundColor: Colors.white,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 3D Illustration â€” 68% of card
                Expanded(
                  flex: 68,
                  child: Container(
                    color: const Color(0xFFFAF6EE),
                    padding: const EdgeInsets.all(6),
                    child: Image.asset(
                      assetPath,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Container(
                        color: const Color(0xFFF1F5F9),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.home_repair_service_rounded,
                          size: 32,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ),
                ),
                // Label â€” 32% of card
                Expanded(
                  flex: 32,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 4, vertical: 2),
                    color: Colors.white,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            cat['name'] as String,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: FixKaroDesignSystem.brandNavy,
                              height: 1.15,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          cat['count'] as String,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPopularServicesGrid({
    required bool isMobile,
    required bool isDesktop,
    List<PopularService>? servicesOverride,
    bool showAll = false,
  }) {
    final services = servicesOverride ?? _homeRepository.getPopularServices();
    final columns = isMobile ? 1 : (isDesktop ? 3 : 2);

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: isMobile ? 0.90 : (isDesktop ? 0.82 : 0.86),
      ),
      itemCount: showAll ? services.length : services.length.clamp(0, 6),
      itemBuilder: (context, index) {
        final service = services[index];
        final assetPath = FixKaroServiceImage.resolveServiceAssetPath(
          service.id,
          serviceName: service.name,
          categoryId: service.categoryId,
        );

        return Dimensional3DCard(
          onTap: () => _showServiceDetails(context, service),
          elevation: 1.0,
          hoverTranslateY: -4.0,
          backgroundColor: Colors.white,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // â”€â”€ 3D Illustration banner â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                Stack(
                  children: [
                    Container(
                      height: isMobile ? 130 : 150,
                      width: double.infinity,
                      color: const Color(0xFFFAF6EE),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Image.asset(
                        assetPath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => Container(
                          color: const Color(0xFFF1F5F9),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.home_repair_service_rounded,
                            size: 44,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ),
                    // Rating badge
                    if (service.rating > 0)
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded,
                                  color: FixKaroDesignSystem.brandGold,
                                  size: 13),
                              const SizedBox(width: 4),
                              Text(
                                service.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    // Duration chip
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.schedule,
                                color: Colors.white, size: 12),
                            const SizedBox(width: 4),
                            Text(
                              service.duration,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Save button
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: ValueListenableBuilder<Set<String>>(
                        valueListenable: SavedServicesRepository
                            .instance.savedServiceIdsNotifier,
                        builder: (ctx, savedIds, _) {
                          final isSaved = savedIds.contains(service.id);
                          return Material(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => SavedServicesRepository.instance
                                  .toggleSave(service),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(
                                  isSaved
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  size: 18,
                                  color: isSaved
                                      ? FixKaroDesignSystem.errorRose
                                      : Colors.white,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                // â”€â”€ Content â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          service.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          service.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 12,
                              height: 1.4),
                        ),
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Starting from',
                                    style: TextStyle(
                                        color: Color(0xFF64748B), fontSize: 10),
                                  ),
                                  Text(
                                    service.price,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      color: FixKaroDesignSystem.brandNavy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: () =>
                                  widget.onServiceSelected?.call(service),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: FixKaroDesignSystem.brandNavy,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 8),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                elevation: 0,
                              ),
                              child: const Text('Book Now',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTrustBadgesGrid({required bool isMobile, required bool isDesktop}) {
    final items = [
      {
        'icon': Icons.verified_user_rounded,
        'tag': 'Police Verified',
        'title': '100% Verified Specialists',
        'desc': 'Rigorous 3-stage background checks, Aadhaar verification, and hands-on skill assessment before onboarding.',
      },
      {
        'icon': Icons.currency_rupee_rounded,
        'tag': 'Zero Hidden Fees',
        'title': 'Upfront Transparent Pricing',
        'desc': 'Authoritative itemized rate cards with GST transparency. What you see is exactly what you payâ€”no surprise quotes.',
      },
      {
        'icon': Icons.verified_rounded,
        'tag': 'Guaranteed Rework',
        'title': '30-Day FixKaro Assurance',
        'desc': 'Complete peace of mind. If any repair fails to meet our quality standards, we provide complimentary re-service within 30 days.',
      },
      {
        'icon': Icons.fmd_good_rounded,
        'tag': 'Live GPS Tracking',
        'title': 'Live Tracking & ETA',
        'desc': 'Real-time status notifications, live arrival map, direct in-app technician contact, and secure OTP job start.',
      },
    ];

    if (isMobile) {
      return Column(
        children: items.map((item) {
          return Dimensional3DCard(
            elevation: 1.0,
            hoverTranslateY: -3.0,
            backgroundColor: FixKaroDesignSystem.cardSurface,
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
            border: Border.all(color: FixKaroDesignSystem.cardBorder),
            padding: const EdgeInsets.all(18),
            margin: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.25)),
                      ),
                      child: Icon(item['icon'] as IconData, color: FixKaroDesignSystem.brandOrange, size: 22),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item['tag'] as String,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.brandNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  item['title'] as String,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: FixKaroDesignSystem.brandNavy,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item['desc'] as String,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      );
    }

    final columns = isDesktop ? 4 : 2;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 18,
        mainAxisSpacing: 18,
        mainAxisExtent: 290,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];

        return Dimensional3DCard(
          elevation: 1.0,
          hoverTranslateY: -4.0,
          backgroundColor: FixKaroDesignSystem.cardSurface,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
          border: Border.all(color: FixKaroDesignSystem.cardBorder),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.25)),
                      ),
                      child: Icon(item['icon'] as IconData, color: FixKaroDesignSystem.brandOrange, size: 24),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item['tag'] as String,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.brandNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['title'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: FixKaroDesignSystem.brandNavy,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item['desc'] as String,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildExpressHighlightBanner(BuildContext context, {required bool isMobile}) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 800;
          return Dimensional3DCard(
            elevation: 1.2,
            backgroundColor: FixKaroDesignSystem.brandNavy,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4), width: 1.5),
            padding: EdgeInsets.all(isCompact ? 14 : 24),
            child: isCompact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.brandOrange,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.bolt_rounded, color: Colors.white, size: 13),
                                SizedBox(width: 3),
                                Text(
                                  '60-MIN EXPRESS',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'â‚¹100 Fee â€¢ Priority',
                              style: TextStyle(
                                color: FixKaroDesignSystem.brandGold,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Urgent Breakdown? Pro at Doorstep in 60 Mins',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Short circuit, pipe burst, water motor failure, or AC breakdown? Priority technician dispatched instantly.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.75),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '*Express dispatch in select serviceable zones; turnaround subject to specialist availability.',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.white.withValues(alpha: 0.65),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        onPressed: widget.onBrowseAll,
                        icon: const Icon(Icons.flash_on_rounded, size: 15),
                        label: const Text('Book Express Repair', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.brandOrange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3)),
                        ),
                        child: const Icon(Icons.electric_bolt_rounded, color: FixKaroDesignSystem.brandOrange, size: 36),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: FixKaroDesignSystem.brandOrange,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.bolt_rounded, color: Colors.white, size: 14),
                                      SizedBox(width: 4),
                                      Text(
                                        '60-MIN EXPRESS DISPATCH',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'â‚¹100 Express Fee â€¢ Priority Dispatch',
                                    style: TextStyle(
                                      color: FixKaroDesignSystem.brandGold,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Urgent Breakdown? Pro at Your Doorstep in Under 60 Minutes',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Short circuit, burst pipe, water pump malfunction, or AC failure? Priority background-verified technicians ready for rapid deployment.',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.75),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '*Express dispatch in select serviceable zones; turnaround subject to specialist availability.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.65),
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      ElevatedButton.icon(
                        onPressed: widget.onBrowseAll,
                        icon: const Icon(Icons.flash_on_rounded, size: 18),
                        label: const Text('Book Express Repair', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.brandOrange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 2,
                        ),
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }

  Widget _buildHowItWorksSection(BuildContext context, {required bool isMobile, required bool isDesktop}) {
    final steps = [
      {
        'step': '01',
        'icon': Icons.touch_app_rounded,
        'title': 'Select Service & Slot',
        'desc': 'Choose your service with transparent upfront pricing. Select a preferred date & time slot, or opt for 60-min express dispatch.',
      },
      {
        'step': '02',
        'icon': Icons.engineering_rounded,
        'title': 'Verified Specialist Arrives',
        'desc': 'A background-checked, uniformed technician arrives with genuine parts, tools, and live GPS arrival tracking right to your door.',
      },
      {
        'step': '03',
        'icon': Icons.verified_rounded,
        'title': 'Pay Post-Work with Warranty',
        'desc': 'Inspect the completed work, share your secret 4-digit completion PIN, pay securely via UPI/Card, and enjoy our 30-Day Guarantee.',
      },
    ];

    return Container(
      color: Colors.white,
      padding: EdgeInsets.symmetric(vertical: isMobile ? 44 : 64, horizontal: 20),
      child: CustomerWebResponsiveContainer(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.2)),
              ),
              child: const Text(
                'SIMPLE 3-STEP PROCESS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: FixKaroDesignSystem.brandOrange,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'How FixKaro Works',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: FixKaroDesignSystem.brandNavy,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Stress-free home repairs executed by India\'s top certified technicians',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 36),
            LayoutBuilder(
              builder: (context, constraints) {
                final isStacked = constraints.maxWidth < 800;
                if (isStacked) {
                  return Column(
                    children: steps.map((s) => _buildStepCard(s, isMobile: true)).toList(),
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: steps.map((s) => Expanded(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: _buildStepCard(s, isMobile: false),
                  ))).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepCard(Map<String, dynamic> step, {required bool isMobile}) {
    return Dimensional3DCard(
      elevation: 0.8,
      hoverTranslateY: -4.0,
      backgroundColor: FixKaroDesignSystem.cardSurface,
      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
      border: Border.all(color: FixKaroDesignSystem.cardBorder),
      padding: const EdgeInsets.all(22),
      margin: EdgeInsets.only(bottom: isMobile ? 16 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFF7ED), Color(0xFFFFEDD5)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFDBA74).withValues(alpha: 0.4)),
                ),
                child: Icon(step['icon'] as IconData, color: FixKaroDesignSystem.brandOrange, size: 26),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'STEP ${step['step']}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: FixKaroDesignSystem.brandNavy,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            step['title'] as String,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: FixKaroDesignSystem.brandNavy,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            step['desc'] as String,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF64748B),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifiedProsSafetySection(BuildContext context, {required bool isMobile, required bool isDesktop}) {
    final pillars = [
      {
        'icon': Icons.fingerprint_rounded,
        'title': 'Government ID & KYC Verified',
        'desc': 'Government Aadhaar identity validation, address verification, and trade skill assessments before any technician is onboarded.',
      },
      {
        'icon': Icons.shield_rounded,
        'title': '48-Hour Service Warranty',
        'desc': 'If the same issue recurs within 48 hours of service completion, a senior technician revisits your home at no extra labor charge.',
      },
      {
        'icon': Icons.qr_code_scanner_rounded,
        'title': 'Secure Completion PIN',
        'desc': 'Your booking concludes and payment is settled only when you share your private 4-digit PIN after verifying complete satisfaction.',
      },
      {
        'icon': Icons.auto_awesome_rounded,
        'title': 'Quality Sourced Parts',
        'desc': 'We only use authentic, brand-approved spare parts with official warranty slips and transparent itemized billing receipts.',
      },
    ];


    return Container(
      color: FixKaroDesignSystem.ivoryMist,
      padding: EdgeInsets.symmetric(vertical: isMobile ? 48 : 64, horizontal: 20),
      child: CustomerWebResponsiveContainer(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.25)),
              ),
              child: const Text(
                'TRUST & SAFETY SPOTLIGHT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: FixKaroDesignSystem.successGreen,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Your Home Safety is Our Highest Priority',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: FixKaroDesignSystem.brandNavy,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Every technician, tool, and replacement part is audited to the strictest national standards',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 36),
            LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final cols = w < 600 ? 1 : (w < 1000 ? 2 : 4);
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    mainAxisExtent: 220,
                  ),
                  itemCount: pillars.length,
                  itemBuilder: (context, i) {
                    final p = pillars[i];
                    return Dimensional3DCard(
                      elevation: 0.8,
                      hoverTranslateY: -3.0,
                      backgroundColor: Colors.white,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      padding: const EdgeInsets.all(18),
                      child: SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.2)),
                              ),
                              child: Icon(p['icon'] as IconData, color: FixKaroDesignSystem.successGreen, size: 22),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              p['title'] as String,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: FixKaroDesignSystem.brandNavy,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              p['desc'] as String,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFaqSection(BuildContext context, {required bool isMobile, required bool isDesktop}) {
    final faqs = [
      {
        'q': 'What is the FixKaro 30-Day Service Guarantee?',
        'a': 'If you experience any issues or recurrence of the repaired problem within 30 days of service completion, a senior technician will revisit your home and fix it completely free of charge. No questions asked.',
      },
      {
        'q': 'How does the â‚¹100 Express Service dispatch work?',
        'a': 'When you opt for Express Service, our automated dispatch algorithm assigns the nearest top-rated technician within 5 km. The technician is dispatched immediately with an ETA of under 60 minutes for a nominal â‚¹100 express fee.',
      },
      {
        'q': 'How are FixKaro technicians vetted and background-verified?',
        'a': 'Every technician undergoes mandatory government ID (Aadhaar/PAN) verification, criminal background checks with local authorities, in-person trade skill tests, and customer etiquette training before accepting jobs.',
      },
      {
        'q': 'Are replacement spare parts included in the visit quote?',
        'a': 'The standard booking fee covers labor and multi-point diagnostic inspection. If new spare parts are required, the technician will provide an authoritative itemized rate card from FixKaro before installing. You only approve if you agree.',
      },
      {
        'q': 'Can I reschedule or cancel my appointment for free?',
        'a': 'Yes! You can reschedule or cancel your appointment free of charge at any time before the technician is en route directly from the "My Bookings" screen.',
      },
    ];

    return Container(
      color: FixKaroDesignSystem.cardSurface,
      padding: EdgeInsets.symmetric(vertical: isMobile ? 48 : 64, horizontal: 20),
      child: CustomerWebResponsiveContainer(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.15)),
              ),
              child: const Text(
                'FREQUENTLY ASKED QUESTIONS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: FixKaroDesignSystem.brandNavy,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Got Questions? We\'ve Got Answers.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: FixKaroDesignSystem.brandNavy,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Everything you need to know about our services, guarantees, and pricing',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 36),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: faqs.length,
              itemBuilder: (context, i) {
                final faq = faqs[i];
                final isOpen = _openFaqIndex == i;

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    border: Border.all(
                      color: isOpen ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.cardBorder,
                      width: isOpen ? 1.5 : 1.0,
                    ),
                    boxShadow: isOpen
                        ? FixKaroDesignSystem.dimensionalShadow(depth: 0.6)
                        : null,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    onTap: () {
                      setState(() {
                        _openFaqIndex = isOpen ? null : i;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  faq['q']!,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: isOpen ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.brandNavy,
                                  ),
                                ),
                              ),
                              Icon(
                                isOpen ? Icons.remove_circle_outline_rounded : Icons.add_circle_outline_rounded,
                                color: isOpen ? FixKaroDesignSystem.brandOrange : const Color(0xFF94A3B8),
                                size: 22,
                              ),
                            ],
                          ),
                          if (isOpen) ...[
                            const SizedBox(height: 12),
                            const Divider(height: 1, color: Color(0xFFF1F5F9)),
                            const SizedBox(height: 12),
                            Text(
                              faq['a']!,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: Color(0xFF475569),
                                height: 1.55,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context, {required bool isMobile}) {
    return Container(
      color: FixKaroDesignSystem.brandNavy,
      padding: EdgeInsets.symmetric(vertical: isMobile ? 40 : 56, horizontal: 24),
      child: CustomerWebResponsiveContainer(
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = isMobile || constraints.maxWidth < 960;
                if (isNarrow) {
                  return Column(
                    children: [
              // Brand & Intro
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.brandOrange,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.home_repair_service_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'FixKaro',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: -0.5),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'India\'s trusted on-demand home repair & maintenance marketplace. Verified technicians at your doorstep in under 30 minutes.',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
              const Divider(color: Colors.white12),
              const SizedBox(height: 20),

              // Mobile Columns
              Wrap(
                spacing: 32,
                runSpacing: 24,
                children: [
                  SizedBox(
                    width: 140,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Services', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                        const SizedBox(height: 10),
                        _footerLink('Plumbing Repair'),
                        _footerLink('Electrical Care'),
                        _footerLink('AC Jet Service'),
                        _footerLink('Deep Cleaning'),
                        _footerLink('Carpentry'),
                        _footerLink('Appliance Fix'),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 140,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Cities Covered', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                        const SizedBox(height: 10),
                        _footerLink('Delhi NCR'),
                        _footerLink('Gwalior (MP)'),
                        _footerLink('Bengaluru'),
                        _footerLink('Mumbai'),
                        _footerLink('Noida / Gurugram'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(color: Colors.white12),
              const SizedBox(height: 20),

              // Helpline & Trust Box
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Icon(Icons.headset_mic_rounded, color: FixKaroDesignSystem.brandOrange, size: 20),
                        Text('24Ã—7 Customer Helpline', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text('+91 98250 84623', style: TextStyle(color: FixKaroDesignSystem.brandOrange, fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('support@fixkaro.com â€¢ Response in 15 mins', style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11)),
                  ],
                ),
              ),
                    ],
                  );
                }

                // Desktop 4-Column Layout
                return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Col 1: Brand & Description
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: FixKaroDesignSystem.brandOrange,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.home_repair_service_rounded, color: Colors.white, size: 22),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'FixKaro',
                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: -0.5),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'The modern, dependable standard for home services across India. Transparent pricing, background-verified professionals, and guaranteed quality rework.',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13, height: 1.55),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.shield_rounded, color: FixKaroDesignSystem.brandOrange, size: 14),
                                  SizedBox(width: 6),
                                  Text('256-bit SSL Encrypted', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified_rounded, color: FixKaroDesignSystem.brandOrange, size: 14),
                                  SizedBox(width: 6),
                                  Text('ISO 9001:2015 Process', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 48),

                  // Col 2: Services
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Our Services', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 14),
                        _footerLink('Plumbing Leak Fix & Sanitary'),
                        _footerLink('Electrical Wiring & MCB Care'),
                        _footerLink('AC Power Saver Jet Cleaning'),
                        _footerLink('Full House Deep Sanitization'),
                        _footerLink('Wooden Furniture Repair'),
                        _footerLink('Home Appliance Diagnostics'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 32),

                  // Col 3: Cities Covered
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Serviceable Cities', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 14),
                        _footerLink('Delhi NCR (All 11 Districts)'),
                        _footerLink('Gwalior (Morar, Lashkar, Central)'),
                        _footerLink('Bengaluru (Urban & Suburbs)'),
                        _footerLink('Mumbai (Central & Western)'),
                        _footerLink('Noida & Greater Noida'),
                        _footerLink('Gurugram / Millennium City'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 32),

                  // Col 4: Help & Assurance
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Safety & Support', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                children: [
                                  Icon(Icons.headset_mic_rounded, color: FixKaroDesignSystem.brandOrange, size: 18),
                                  Text('24Ã—7 Customer Care', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              const Text('+91 98250 84623', style: TextStyle(color: FixKaroDesignSystem.brandOrange, fontSize: 16, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text('support@fixkaro.com', style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _footerLink('30-Day Service Guarantee'),
                        _footerLink('Terms of Service & Privacy Policy'),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),

            const SizedBox(height: 36),
            const Divider(color: Colors.white12),
            const SizedBox(height: 20),

            // Bottom Bar
            LayoutBuilder(
              builder: (context, bConstraints) {
                final isSmall = bConstraints.maxWidth < 800;
                if (isSmall) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        'Â© 2026 FixKaro Inc. Handcrafted with pride for Indian Homes.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: FixKaroDesignSystem.successGreen,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Text(
                            'All Systems Operational',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  );
                }
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Â© 2026 FixKaro Inc. Handcrafted with pride for Indian Homes.',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: FixKaroDesignSystem.successGreen,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(
                          'All Systems Operational',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _footerLink(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.7),
          fontSize: 12.5,
          height: 1.3,
        ),
      ),
    );
  }
}

