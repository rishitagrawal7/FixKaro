import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../cart/data/cart_repository.dart';
import '../../../home/data/saved_services_repository.dart';
import 'customer_web_cart_modal.dart';
import '../../../../features/booking/domain/pricing_engine.dart';
import '../widgets/customer_web_responsive_container.dart';

class CustomerWebCatalogView extends StatefulWidget {
  final String? initialCategory;
  final ValueChanged<PopularService>? onBookService;

  const CustomerWebCatalogView({
    super.key,
    this.initialCategory,
    this.onBookService,
  });

  @override
  State<CustomerWebCatalogView> createState() => _CustomerWebCatalogViewState();
}

class _CustomerWebCatalogViewState extends State<CustomerWebCatalogView> {
  final HomeRepository _homeRepository = const HomeRepository();
  final TextEditingController _searchController = TextEditingController();

  late String _selectedCategory;
  String _searchQuery = '';
  String _selectedSort = 'popularity';
  double? _minRating;
  double? _maxPrice;
  String? _durationFilter;

  int _parseDurationMinutes(String raw) {
    final match = RegExp(r'(\d+)').firstMatch(raw);
    if (match != null) {
      var val = int.parse(match.group(1)!);
      if (raw.toLowerCase().contains('hr') || raw.toLowerCase().contains('hour')) val *= 60;
      return val;
    }
    return 60;
  }

  final List<String> _categories = [
    'All Services',
    'Saved Services',
    'Electrician',
    'Plumber',
    'Appliance Repair',
    'Carpenter',
    'Cleaning & Pest',
    'AC Service',
  ];

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory ?? 'All Services';
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PopularService> _getFilteredServices() {
    final all = _homeRepository.getPopularServices();

    return all.where((s) {
      final matchesCategory = _selectedCategory == 'All Services' ||
          (_selectedCategory == 'Saved Services'
              ? SavedServicesRepository.instance.isSaved(s.id)
              : (s.categoryId.toLowerCase().contains(_selectedCategory.toLowerCase().split(' ')[0]) ||
                 s.name.toLowerCase().contains(_selectedCategory.toLowerCase().split(' ')[0])));

      final matchesQuery = _searchQuery.isEmpty ||
          s.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.description.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.categoryId.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.keywords.any((keyword) => keyword.toLowerCase().contains(_searchQuery.toLowerCase())) ||
          s.tags.any((tag) => tag.toLowerCase().contains(_searchQuery.toLowerCase()));

      return matchesCategory && matchesQuery;
    }).toList()
      ..sort((a, b) {
        if (_selectedSort == 'rating') {
          return b.rating.compareTo(a.rating);
        } else if (_selectedSort == 'price_asc') {
          return PricingEngine.parsePriceString(a.price).compareTo(PricingEngine.parsePriceString(b.price));
        } else if (_selectedSort == 'price_desc') {
          return PricingEngine.parsePriceString(b.price).compareTo(PricingEngine.parsePriceString(a.price));
        } else if (_selectedSort == 'fastest') {
          return _parseDurationMinutes(a.duration).compareTo(_parseDurationMinutes(b.duration));
        }
        return 0;
      });
  }

  void _showServiceDetails(BuildContext context, PopularService service) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);

    if (isMobile) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: FixKaroDesignSystem.cardSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => _buildServiceDetailsSheet(ctx, service),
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
            child: _buildServiceDetailsSheet(ctx, service),
          ),
        ),
      );
    }
  }

  Widget _buildServiceDetailsSheet(BuildContext context, PopularService service) {
    return SingleChildScrollView(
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
                '${service.rating.toStringAsFixed(1)} (120+ reviews)',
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
            'What\'s Included',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
          ),
          const SizedBox(height: 8),
          _buildIncludedItem('Diagnostic check & comprehensive inspection'),
          _buildIncludedItem('Expert repair using genuine standard parts'),
          _buildIncludedItem('30-Day FixKaro post-service rework warranty'),
          _buildIncludedItem('Post-service cleanup and safety check'),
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
                  const Text('Total Estimate', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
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
                  OutlinedButton.icon(
                    onPressed: () {
                      CartRepository.instance.addToCart(service);
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('${service.name} added to cart'),
                          duration: const Duration(seconds: 2),
                          action: SnackBarAction(
                            label: 'View Cart',
                            onPressed: () => CustomerWebCartModal.show(context, onProceedToBooking: widget.onBookService),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_shopping_cart_rounded, size: 16),
                    label: const Text('Add to Cart'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FixKaroTheme.carbonBlack,
                      side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onBookService?.call(service);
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
}

  Widget _buildIncludedItem(String text) {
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

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    final isDesktop = CustomerWebResponsiveContainer.isDesktop(context);
    final services = _getFilteredServices();
    final columns = isMobile ? 1 : (isDesktop ? 3 : 2);

    return SingleChildScrollView(
      child: CustomerWebResponsiveContainer(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header & Search
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Flexible(
                  child: Text(
                    'Service Catalog',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: FixKaroTheme.carbonBlack,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.cardSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedSort,
                      dropdownColor: FixKaroDesignSystem.cardSurface,
                      style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13),
                      items: const [
                        DropdownMenuItem(value: 'popularity', child: Text('Most Popular')),
                        DropdownMenuItem(value: 'rating', child: Text('Highest Rated')),
                        DropdownMenuItem(value: 'price_asc', child: Text('Price: Low to High')),
                        DropdownMenuItem(value: 'price_desc', child: Text('Price: High to Low')),
                        DropdownMenuItem(value: 'fastest', child: Text('Fastest Service')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedSort = val);
                      },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Search Bar
            TextField(
              controller: _searchController,
              style: const TextStyle(color: FixKaroTheme.carbonBlack),
              decoration: InputDecoration(
                hintText: 'Search by service name or description...',
                hintStyle: TextStyle(color: FixKaroTheme.mutedText.withValues(alpha: 0.6), fontSize: 14),
                prefixIcon: const Icon(Icons.search_rounded, color: FixKaroTheme.softFawn),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: FixKaroTheme.mutedText),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: FixKaroDesignSystem.cardSurface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: FixKaroTheme.softFawn, width: 2),
                ),
              ),
              onChanged: (query) => setState(() => _searchQuery = query),
            ),
            const SizedBox(height: 16),

            // Category Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories.map((cat) {
                  final isSelected = _selectedCategory == cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(cat),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) setState(() => _selectedCategory = cat);
                      },
                      selectedColor: FixKaroTheme.softFawn,
                      backgroundColor: FixKaroDesignSystem.cardSurface,
                      labelStyle: TextStyle(
                        color: isSelected ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 13,
                      ),
                      side: BorderSide(
                        color: isSelected ? FixKaroTheme.softFawn : FixKaroDesignSystem.cardBorder,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // ── Feature 19: Filter Options Row ──────────────────────
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text('Filters:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText)),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('★ 4.5+', style: TextStyle(fontSize: 11)),
                    selected: _minRating == 4.5,
                    onSelected: (val) => setState(() => _minRating = val ? 4.5 : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('★ 4.0+', style: TextStyle(fontSize: 11)),
                    selected: _minRating == 4.0,
                    onSelected: (val) => setState(() => _minRating = val ? 4.0 : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Under ₹500', style: TextStyle(fontSize: 11)),
                    selected: _maxPrice == 500,
                    onSelected: (val) => setState(() => _maxPrice = val ? 500 : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Under ₹1000', style: TextStyle(fontSize: 11)),
                    selected: _maxPrice == 1000,
                    onSelected: (val) => setState(() => _maxPrice = val ? 1000 : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('< 1 Hour', style: TextStyle(fontSize: 11)),
                    selected: _durationFilter == '< 60m',
                    onSelected: (val) => setState(() => _durationFilter = val ? '< 60m' : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  if (_minRating != null || _maxPrice != null || _durationFilter != null) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _minRating = null;
                        _maxPrice = null;
                        _durationFilter = null;
                      }),
                      icon: const Icon(Icons.clear_all_rounded, size: 14, color: FixKaroDesignSystem.errorRose),
                      label: const Text('Reset', style: TextStyle(fontSize: 11, color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Services Grid or Empty
            if (services.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 60),
                  child: Column(
                    children: [
                      Icon(Icons.search_off_rounded, size: 64, color: FixKaroTheme.mutedText.withValues(alpha: 0.4)),
                      const SizedBox(height: 16),
                      const Text(
                        'No services found matching your criteria',
                        style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Try resetting filters or searching for another repair type.',
                        style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: isMobile ? 1.4 : 1.35,
                ),
                itemCount: services.length,
                itemBuilder: (context, index) {
                  final service = services[index];

                  return InkWell(
                    onTap: () => _showServiceDetails(context, service),
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                    child: Container(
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
                                    const Text('Estimated', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 10)),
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
                                            onPressed: () => CustomerWebCartModal.show(context, onProceedToBooking: widget.onBookService),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 4),
                                  ElevatedButton(
                                    onPressed: () => widget.onBookService?.call(service),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: FixKaroTheme.softFawn,
                                      foregroundColor: FixKaroTheme.carbonBlack,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      elevation: 0,
                                    ),
                                    child: const Text('Book', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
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
}
