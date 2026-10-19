import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../home/data/location_state.dart';
import '../../../home/data/saved_services_repository.dart';
import 'customer_web_offers_modal.dart';
import 'customer_web_location_modal.dart';
import '../widgets/customer_web_responsive_container.dart';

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

  final List<Map<String, dynamic>> _categories = [
    {
      'id': 'electrician',
      'name': 'Electrician',
      'icon': Icons.bolt_rounded,
      'emoji': '⚡',
      'count': '18+ services',
    },
    {
      'id': 'plumber',
      'name': 'Plumber',
      'icon': Icons.water_drop_rounded,
      'emoji': '🔧',
      'count': '14+ services',
    },
    {
      'id': 'appliance',
      'name': 'Appliance Repair',
      'icon': Icons.kitchen_rounded,
      'emoji': '🏠',
      'count': '22+ services',
    },
    {
      'id': 'carpenter',
      'name': 'Carpenter',
      'icon': Icons.handyman_rounded,
      'emoji': '🪵',
      'count': '12+ services',
    },
    {
      'id': 'cleaning',
      'name': 'Cleaning & Pest',
      'icon': Icons.cleaning_services_rounded,
      'emoji': '✨',
      'count': '16+ services',
    },
    {
      'id': 'ac_repair',
      'name': 'AC Service',
      'icon': Icons.ac_unit_rounded,
      'emoji': '❄️',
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
          // 1. HERO BANNER — warm ivory matching mobile app heroSurface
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

          // 3. POPULAR SERVICES — cardSurface section with warm border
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

          // 4. VALUE PROPOSITION — heroSurface warm cream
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
                      color: FixKaroTheme.softFawn.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Text(
                      'WHY CHOOSE FIXKARO?',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: FixKaroTheme.carbonBlack,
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
                      color: FixKaroTheme.carbonBlack,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 36),
                  _buildTrustBadgesGrid(isMobile: isMobile, isDesktop: isDesktop),
                ],
              ),
            ),
          ),

          // 5. FOOTER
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
      padding: EdgeInsets.symmetric(vertical: isMobile ? 40 : 64),
      child: CustomerWebResponsiveContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Trust Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: FixKaroTheme.softFawn.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified, color: FixKaroTheme.carbonBlack, size: 16),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '100% Background-Checked Professionals',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: FixKaroTheme.carbonBlack,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Headline — matching mobile app headlineMedium style
            Text(
              'Expert Home Repairs.\nDelivered On-Demand.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isMobile ? 30 : (isDesktop ? 48 : 38),
                fontWeight: FontWeight.w900,
                color: FixKaroTheme.carbonBlack,
                letterSpacing: -1,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 16),

            // Subtitle
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Text(
                'Book trusted electricians, plumbers, appliance technicians, and carpenters in minutes with upfront pricing and transparent tracking.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isMobile ? 14 : 16,
                  color: FixKaroTheme.mutedText,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 18),

            ValueListenableBuilder<FixKaroLocationState>(
              valueListenable: CustomerWebLocationNotifier.instance.locationNotifier,
              builder: (ctx, loc, _) {
                return InkWell(
                  onTap: () => CustomerWebLocationModal.show(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on_rounded, size: 14, color: FixKaroTheme.carbonBlack),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Service Location: ${loc.displayName} (${loc.pincode ?? "110070"})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: FixKaroTheme.carbonBlack,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          '• Change',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: FixKaroTheme.softFawn,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),

            // Search Bar
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.cardSurface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: FixKaroTheme.carbonBlack.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    const Icon(Icons.search_rounded, color: FixKaroTheme.softFawn, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        style: const TextStyle(color: FixKaroTheme.carbonBlack),
                        decoration: InputDecoration(
                          hintText: 'Search "Fan Repair", "Leak Fix", "AC Gas"...',
                          hintStyle: TextStyle(
                            color: FixKaroTheme.mutedText.withValues(alpha: 0.6),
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
                        backgroundColor: FixKaroTheme.carbonBlack,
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Text(
                    service.categoryId.toUpperCase(),
                    style: const TextStyle(
                      color: FixKaroTheme.carbonBlack,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: FixKaroTheme.mutedText),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              service.name,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: FixKaroTheme.carbonBlack,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.star_rounded, color: FixKaroDesignSystem.warningAmber, size: 18),
                const SizedBox(width: 4),
                Text(
                  '${service.rating.toStringAsFixed(1)} (120+ verified reviews)',
                  style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 14),
                const Icon(Icons.schedule, color: FixKaroTheme.mutedText, size: 16),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    service.duration,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Service Overview',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
            ),
            const SizedBox(height: 6),
            Text(
              service.description,
              style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 20),
            const Text(
              "What's Included in FixKaro Visit",
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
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
                    const Text('Standard Estimate', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                    Text(
                      service.price,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: FixKaroTheme.carbonBlack,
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
                        backgroundColor: FixKaroTheme.carbonBlack,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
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
              style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOffersBanner(BuildContext context, {required bool isMobile}) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            FixKaroTheme.softFawn.withValues(alpha: 0.35),
            FixKaroDesignSystem.heroSurface,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.5)),
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: FixKaroTheme.softFawn,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.local_offer_rounded, color: FixKaroTheme.carbonBlack, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Exclusive Offers & Coupons Available',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: FixKaroTheme.carbonBlack,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Save up to ₹150 with FIXKARO150 or get 10% off with WELCOME10 on all services.',
                  style: TextStyle(
                    fontSize: 12,
                    color: FixKaroTheme.mutedText.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton(
            onPressed: () => CustomerWebOffersModal.show(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroTheme.carbonBlack,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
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
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: FixKaroTheme.carbonBlack),
            ),
            const SizedBox(height: 20),
            if (services.isEmpty)
              Center(
                child: Column(
                  children: [
                    const SizedBox(height: 60),
                    const Icon(Icons.search_off_rounded, size: 56, color: FixKaroTheme.mutedText),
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
                  color: FixKaroTheme.carbonBlack,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: FixKaroTheme.mutedText,
                ),
              ),
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(foregroundColor: FixKaroTheme.softFawn),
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
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: isMobile ? 1.0 : (isDesktop ? 1.1 : 1.05),
      ),
      itemCount: _categories.length,
      itemBuilder: (context, index) {
        final cat = _categories[index];

        return InkWell(
          onTap: () => widget.onCategorySelected?.call(cat['name'] as String),
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.cardSurface,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
              boxShadow: [
                BoxShadow(
                  color: FixKaroTheme.carbonBlack.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.heroSurface,
                    shape: BoxShape.circle,
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Icon(
                    cat['icon'] as IconData,
                    color: FixKaroTheme.carbonBlack,
                    size: 20,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  cat['name'] as String,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: FixKaroTheme.carbonBlack,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  cat['count'] as String,
                  style: const TextStyle(
                    fontSize: 10,
                    color: FixKaroTheme.mutedText,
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
        childAspectRatio: isMobile ? 1.4 : 1.2,
      ),
      itemCount: showAll ? services.length : services.length.clamp(0, 6),
      itemBuilder: (context, index) {
        final service = services[index];

        return InkWell(
          onTap: () => _showServiceDetails(context, service),
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          child: Container(
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.ivoryMist,
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
            border: Border.all(color: FixKaroDesignSystem.cardBorder),
            boxShadow: [
              BoxShadow(
                color: FixKaroTheme.carbonBlack.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Icon(Icons.handyman_rounded, color: FixKaroTheme.carbonBlack, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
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
                            color: FixKaroTheme.carbonBlack,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.star_rounded, color: FixKaroDesignSystem.warningAmber, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              service.rating.toStringAsFixed(1),
                              style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.schedule, color: FixKaroTheme.mutedText, size: 13),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                service.duration,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ValueListenableBuilder<Set<String>>(
                    valueListenable: SavedServicesRepository.instance.savedServiceIdsNotifier,
                    builder: (ctx, savedIds, _) {
                      final isSaved = savedIds.contains(service.id);
                      return IconButton(
                        icon: Icon(
                          isSaved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 18,
                          color: isSaved ? FixKaroDesignSystem.errorRose : FixKaroTheme.mutedText,
                        ),
                        tooltip: isSaved ? 'Remove from Saved' : 'Save for Later',
                        onPressed: () => SavedServicesRepository.instance.toggleSave(service),
                        splashRadius: 18,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      );
                    },
                  ),
                ],
              ),
              Text(
                service.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12, height: 1.4),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Starting from',
                          style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 10),
                        ),
                        Text(
                          service.price,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: FixKaroTheme.carbonBlack,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => widget.onServiceSelected?.call(service),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroTheme.softFawn,
                      foregroundColor: FixKaroTheme.carbonBlack,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                    child: const Text('Book Now', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ));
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
        'desc': 'Authoritative itemized rate cards with GST transparency. What you see is exactly what you pay—no surprise quotes.',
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
          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.cardSurface,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Icon(item['icon'] as IconData, color: FixKaroTheme.carbonBlack, size: 22),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item['tag'] as String,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.carbonBlack,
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
                    color: FixKaroTheme.carbonBlack,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item['desc'] as String,
                  style: const TextStyle(
                    fontSize: 12,
                    color: FixKaroTheme.mutedText,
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

        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.cardSurface,
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
            border: Border.all(color: FixKaroDesignSystem.cardBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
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
                      color: FixKaroTheme.softFawn.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: Icon(item['icon'] as IconData, color: FixKaroTheme.carbonBlack, size: 24),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: FixKaroTheme.softFawn.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      item['tag'] as String,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: FixKaroTheme.carbonBlack,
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
                      color: FixKaroTheme.carbonBlack,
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
                      color: FixKaroTheme.mutedText,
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

  Widget _buildFooter(BuildContext context, {required bool isMobile}) {
    return Container(
      color: FixKaroTheme.carbonBlack,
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
                          color: FixKaroTheme.softFawn,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.home_repair_service_rounded, color: FixKaroTheme.carbonBlack, size: 22),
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
                        Icon(Icons.headset_mic_rounded, color: FixKaroTheme.softFawn, size: 20),
                        Text('24×7 Customer Helpline', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text('+91 98250 84623', style: TextStyle(color: FixKaroTheme.softFawn, fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('support@fixkaro.com • Response in 15 mins', style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11)),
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
                                color: FixKaroTheme.softFawn,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.home_repair_service_rounded, color: FixKaroTheme.carbonBlack, size: 22),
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
                                  Icon(Icons.shield_rounded, color: FixKaroTheme.softFawn, size: 14),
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
                                  Icon(Icons.verified_rounded, color: FixKaroTheme.softFawn, size: 14),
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
                                  Icon(Icons.headset_mic_rounded, color: FixKaroTheme.softFawn, size: 18),
                                  Text('24×7 Customer Care', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              const Text('+91 98250 84623', style: TextStyle(color: FixKaroTheme.softFawn, fontSize: 16, fontWeight: FontWeight.bold)),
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
                        '© 2026 FixKaro Inc. Handcrafted with pride for Indian Homes.',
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
                        '© 2026 FixKaro Inc. Handcrafted with pride for Indian Homes.',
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
