import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../cart/data/cart_repository.dart';
import '../../../home/data/location_state.dart';
import '../../../home/data/saved_services_repository.dart';
import 'customer_web_cart_modal.dart';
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

        return Container(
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
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.add_shopping_cart_outlined, size: 18, color: FixKaroTheme.carbonBlack),
                        tooltip: 'Add to Cart',
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () {
                          CartRepository.instance.addToCart(service);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${service.name} added to cart'),
                              duration: const Duration(seconds: 2),
                              action: SnackBarAction(
                                label: 'View Cart',
                                onPressed: () => CustomerWebCartModal.show(context, onProceedToBooking: widget.onServiceSelected),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 4),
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
            ],
          ),
        );
      },
    );
  }

  Widget _buildTrustBadgesGrid({required bool isMobile, required bool isDesktop}) {
    final items = [
      {
        'icon': Icons.verified_user_rounded,
        'title': '100% Verified Pros',
        'desc': 'Rigorous background checks, identity checks & hands-on skill evaluations.',
      },
      {
        'icon': Icons.currency_rupee_rounded,
        'title': 'Upfront Transparent Pricing',
        'desc': 'No surprise charges or hidden quotes. Pay exactly what you see.',
      },
      {
        'icon': Icons.security_rounded,
        'title': '30-Day FixKaro Guarantee',
        'desc': 'Free rework guarantee if the fix does not meet our high quality standards.',
      },
      {
        'icon': Icons.gps_fixed_rounded,
        'title': 'Live Worker Tracking',
        'desc': 'Real-time status notifications and direct in-app technician communication.',
      },
    ];

    final columns = isMobile ? 1 : (isDesktop ? 4 : 2);

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: isMobile ? 1.7 : (isDesktop ? 1.0 : 1.5),
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.cardSurface,
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
            border: Border.all(color: FixKaroDesignSystem.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                ),
                child: Icon(item['icon'] as IconData, color: FixKaroTheme.carbonBlack, size: 20),
              ),
              const SizedBox(height: 10),
              Text(
                item['title'] as String,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
              ),
              const SizedBox(height: 4),
              Text(
                item['desc'] as String,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText, height: 1.4),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFooter(BuildContext context, {required bool isMobile}) {
    return Container(
      color: FixKaroTheme.carbonBlack,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      child: CustomerWebResponsiveContainer(
        child: isMobile
            ? Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: FixKaroTheme.softFawn,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.home_repair_service_rounded, color: FixKaroTheme.carbonBlack, size: 18),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'FixKaro',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '© 2026 FixKaro Inc. All rights reserved.',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12),
                  ),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: FixKaroTheme.softFawn,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.home_repair_service_rounded, color: FixKaroTheme.carbonBlack, size: 18),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'FixKaro',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ],
                  ),
                  Text(
                    '© 2026 FixKaro Inc. All rights reserved.',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12),
                  ),
                ],
              ),
      ),
    );
  }
}
