import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../home/data/saved_services_repository.dart';
import '../../../../features/booking/domain/pricing_engine.dart';
import '../widgets/dimensional_3d_card.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../widgets/service_appliance_graphic.dart';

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

class _ShowcaseItem {
  final String title;
  final ServiceGraphicType type;
  final String price;
  final String targetFilter;
  final bool isCategory;

  const _ShowcaseItem({
    required this.title,
    required this.type,
    required this.price,
    required this.targetFilter,
    this.isCategory = false,
  });
}

class _CustomerWebCatalogViewState extends State<CustomerWebCatalogView> {
  final HomeRepository _homeRepository = const HomeRepository();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _showcaseScrollController = ScrollController();

  late String _selectedCategory;
  String _searchQuery = '';
  String _selectedSort = 'popularity';
  double? _minRating;
  double? _maxPrice;
  String? _durationFilter;
  List<PopularService> _remoteServices = [];

  int _parseDurationMinutes(String raw) {
    final match = RegExp(r'(\d+)').firstMatch(raw);
    if (match != null) {
      var val = int.parse(match.group(1)!);
      if (raw.toLowerCase().contains('hr') || raw.toLowerCase().contains('hour')) val *= 60;
      return val;
    }
    return 60;
  }

  final List<String> _categories = const [
    'All Services',
    'Saved Services',
    'Electrician',
    'Plumber',
    'Appliance Repair',
    'Carpenter',
    'Cleaning & Pest',
    'AC Service',
    'Painting',
    'Beauty & Salon',
    'Home Tutor',
  ];

  final List<String> _popularSuggestions = const [
    'Fan & Wiring',
    'Tap Leak',
    'AC Service',
    'Water Tank',
    'Deep Cleaning',
    'Switchboard',
  ];

  final List<_ShowcaseItem> _applianceShowcase = const [
    _ShowcaseItem(
      title: 'AC',
      type: ServiceGraphicType.ac,
      price: 'From \u20b9499',
      targetFilter: 'AC Service',
      isCategory: true,
    ),
    _ShowcaseItem(
      title: 'Washing Machine Repair',
      type: ServiceGraphicType.washingMachine,
      price: 'From \u20b9449',
      targetFilter: 'washing machine',
    ),
    _ShowcaseItem(
      title: 'Refrigerator',
      type: ServiceGraphicType.refrigerator,
      price: 'From \u20b9499',
      targetFilter: 'refrigerator',
    ),
    _ShowcaseItem(
      title: 'Geyser Service & Repair',
      type: ServiceGraphicType.geyser,
      price: 'From \u20b9399',
      targetFilter: 'geyser',
    ),
    _ShowcaseItem(
      title: 'Television Repair',
      type: ServiceGraphicType.television,
      price: 'From \u20b9349',
      targetFilter: 'tv',
    ),
    _ShowcaseItem(
      title: 'RO Water Purifier',
      type: ServiceGraphicType.waterPurifier,
      price: 'From \u20b9399',
      targetFilter: 'ro',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory ?? 'All Services';
    _fetchServicesCatalog();
  }

  Future<void> _fetchServicesCatalog() async {
    try {
      final s = await _homeRepository.fetchServicesFromApi();
      if (mounted && s.isNotEmpty) {
        setState(() {
          _remoteServices = s;
                  });
        return;
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _remoteServices = _homeRepository.getPopularServices();
              });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _showcaseScrollController.dispose();
    super.dispose();
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'All Services':
        return Icons.dashboard_rounded;
      case 'Saved Services':
        return Icons.favorite_rounded;
      case 'Electrician':
        return Icons.bolt_rounded;
      case 'Plumber':
        return Icons.water_drop_rounded;
      case 'Appliance Repair':
        return Icons.build_rounded;
      case 'Carpenter':
        return Icons.carpenter_rounded;
      case 'Cleaning & Pest':
        return Icons.cleaning_services_rounded;
      case 'AC Service':
        return Icons.ac_unit_rounded;
      case 'Painting':
        return Icons.format_paint_rounded;
      case 'Beauty & Salon':
        return Icons.spa_rounded;
      case 'Home Tutor':
        return Icons.school_rounded;
      default:
        return Icons.handyman_rounded;
    }
  }

  List<PopularService> _getFilteredServices() {
    final all = _remoteServices.isNotEmpty ? _remoteServices : _homeRepository.getPopularServices();

    return all.where((s) {
      final bool matchesCategory;
      if (_selectedCategory == 'All Services') {
        matchesCategory = true;
      } else if (_selectedCategory == 'Saved Services') {
        matchesCategory = SavedServicesRepository.instance.isSaved(s.id);
      } else {
        final catLower = _selectedCategory.toLowerCase();
        final firstWord = catLower.split(' ')[0];
        final rootWord = firstWord.length > 5 ? firstWord.substring(0, 5) : firstWord;
        matchesCategory = s.categoryId.toLowerCase().contains(rootWord) ||
            s.name.toLowerCase().contains(rootWord) ||
            catLower.contains(s.categoryId.toLowerCase()) ||
            s.categoryId.toLowerCase().contains(firstWord);
      }

      final matchesQuery = _searchQuery.isEmpty ||
          s.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.description.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.categoryId.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.keywords.any((keyword) => keyword.toLowerCase().contains(_searchQuery.toLowerCase())) ||
          s.tags.any((tag) => tag.toLowerCase().contains(_searchQuery.toLowerCase()));

      final matchesRating = _minRating == null || s.rating >= _minRating!;
      final matchesPrice = _maxPrice == null || PricingEngine.parsePriceString(s.price) <= _maxPrice!;
      final matchesDuration = _durationFilter == null || _parseDurationMinutes(s.duration) < 60;

      return matchesCategory && matchesQuery && matchesRating && matchesPrice && matchesDuration;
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

  void _scrollShowcase(double delta) {
    if (!_showcaseScrollController.hasClients) return;
    final target = (_showcaseScrollController.offset + delta).clamp(
      0.0,
      _showcaseScrollController.position.maxScrollExtent,
    );
    _showcaseScrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _showServiceDetails(BuildContext context, PopularService service) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);

    if (isMobile) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => _buildServiceDetailsSheet(ctx, service),
      );
    } else {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: _buildServiceDetailsSheet(ctx, service),
          ),
        ),
      );
    }
  }

  Widget _buildServiceDetailsSheet(BuildContext context, PopularService service) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24),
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
                    color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    service.categoryId.toUpperCase(),
                    style: const TextStyle(
                      color: FixKaroDesignSystem.brandOrange,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service.name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: FixKaroDesignSystem.brandNavy,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.star_rounded, color: FixKaroDesignSystem.brandGold, size: 18),
                          const SizedBox(width: 4),
                          Text(
                            '${service.rating.toStringAsFixed(1)} (120+ reviews)',
                            style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 12),
                          const Icon(Icons.schedule_rounded, color: Color(0xFF64748B), size: 15),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              service.duration,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                ServiceApplianceGraphic.forService(
                  service,
                  width: 80,
                  height: 80,
                  withBackground: true,
                  backgroundColor: const Color(0xFFF8FAFC),
                ),
              ],
            ),
            if (service.tags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: service.tags.map((tag) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.1)),
                    ),
                    child: Text(
                      tag,
                      style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 18),
            const Text(
              'Service Overview',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
            ),
            const SizedBox(height: 6),
            Text(
              service.description,
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 18),
            const Text(
              'What\'s Included',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
            ),
            const SizedBox(height: 8),
            _buildIncludedItem('Diagnostic check & comprehensive inspection'),
            _buildIncludedItem('Expert repair using genuine standard parts'),
            _buildIncludedItem('30-Day FixKaro post-service rework warranty'),
            _buildIncludedItem('Post-service cleanup and safety check'),
            const SizedBox(height: 16),

            // Assurance banner
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.verified_user_rounded, color: FixKaroDesignSystem.brandOrange, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FixKaro 30-Day Rework Guarantee',
                          style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Verified technicians, transparent billing, and zero surprise fees.',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Total Estimate', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                    Text(
                      service.price,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: FixKaroDesignSystem.brandNavy,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onBookService?.call(service);
                  },
                  icon: const Icon(Icons.flash_on_rounded, size: 18),
                  label: const Text('Book This Service'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FixKaroDesignSystem.brandNavy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 2,
                    shadowColor: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3),
                  ),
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
          const Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 15),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Visual Appliance Showcase Section (inspired by reference screenshot)
  // ---------------------------------------------------------------------------
  Widget _buildApplianceShowcaseSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Flexible(
              child: Text(
                'Appliance repair & service',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: FixKaroDesignSystem.brandNavy,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _selectedCategory = 'Appliance Repair';
                  _searchController.clear();
                  _searchQuery = '';
                });
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: FixKaroDesignSystem.brandNavy,
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text(
                'See all',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Scrollable carousel row with forward arrow
        Stack(
          alignment: Alignment.centerRight,
          clipBehavior: Clip.none,
          children: [
            SingleChildScrollView(
              controller: _showcaseScrollController,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Padding(
                padding: const EdgeInsets.only(right: 36, bottom: 4),
                child: Row(
                  children: _applianceShowcase.map((item) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _buildShowcaseCard(item),
                    );
                  }).toList(),
                ),
              ),
            ),

            // Arrow button to scroll forward
            Positioned(
              right: -4,
              child: Material(
                color: Colors.white,
                elevation: 3,
                shadowColor: Colors.black.withValues(alpha: 0.14),
                shape: const CircleBorder(side: BorderSide(color: Color(0xFFE2E8F0))),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _scrollShowcase(200),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Thin divider before main grid
        Container(height: 1, color: const Color(0xFFE2E8F0)),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildShowcaseCard(_ShowcaseItem item) {
    return Dimensional3DCard(
      onTap: () {
        setState(() {
          if (item.isCategory) {
            _selectedCategory = item.targetFilter;
            _searchController.clear();
            _searchQuery = '';
          } else {
            _selectedCategory = 'All Services';
            _searchController.text = item.targetFilter;
            _searchQuery = item.targetFilter;
          }
        });
      },
      elevation: 0.7,
      hoverTranslateY: -4.0,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE8EEF4), width: 1.0),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFF5F9FC),
          Color(0xFFEBF3F8),
        ],
        stops: [0.0, 0.55, 1.0],
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: SizedBox(
        width: 164,
        height: 186,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: FixKaroDesignSystem.brandNavy,
                    letterSpacing: -0.15,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.price,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  item.type == ServiceGraphicType.ac
                      ? 'assets/services/ac-service.webp'
                      : (item.type == ServiceGraphicType.washingMachine
                          ? 'assets/services/washing-machine-service.jpg'
                          : (item.type == ServiceGraphicType.refrigerator
                              ? 'assets/services/refrigerator-cooling-fix.jpg'
                              : (item.type == ServiceGraphicType.waterPurifier
                                  ? 'assets/services/ro-water-purifier.jpg'
                                  : (item.type == ServiceGraphicType.geyser
                                      ? 'assets/services/tap-pipe.jpg'
                                      : 'assets/services/switchboard-socket-install.jpg')))),
                  width: 130,
                  height: 100,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ServiceApplianceGraphic(
                    type: item.type,
                    width: 130,
                    height: 100,
                    withBackground: false,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Compact Horizontal Service Card for Grid
  // ---------------------------------------------------------------------------
  Widget _buildCompactServiceCard(BuildContext context, PopularService service) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    final thumbSize = isMobile ? 62.0 : 64.0;

    return Dimensional3DCard(
      onTap: () => _showServiceDetails(context, service),
      elevation: 0.8,
      hoverTranslateY: -3.0,
      backgroundColor: Colors.white,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left: Appliance/Service Visual Thumbnail
          ServiceApplianceGraphic.forService(
            service,
            width: thumbSize,
            height: thumbSize,
            withBackground: true,
            backgroundColor: const Color(0xFFF8FAFC),
          ),
          const SizedBox(width: 10),

          // Right: Details (uses Expanded to fill remaining width)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top row: category badge + heart
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          service.categoryId.toUpperCase(),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: FixKaroDesignSystem.brandNavy,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ),
                    ValueListenableBuilder<Set<String>>(
                      valueListenable: SavedServicesRepository.instance.savedServiceIdsNotifier,
                      builder: (ctx, savedIds, _) {
                        final isSaved = savedIds.contains(service.id);
                        return GestureDetector(
                          onTap: () => SavedServicesRepository.instance.toggleSave(service),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(
                              isSaved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              size: 15,
                              color: isSaved ? FixKaroDesignSystem.errorRose : const Color(0xFF94A3B8),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),

                // Service name
                Text(
                  service.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: FixKaroDesignSystem.brandNavy,
                    letterSpacing: -0.2,
                    height: 1.3,
                  ),
                ),

                // Rating & duration
                Row(
                  children: [
                    const Icon(Icons.star_rounded, color: FixKaroDesignSystem.brandGold, size: 12),
                    const SizedBox(width: 2),
                    Text(
                      service.rating.toStringAsFixed(1),
                      style: const TextStyle(
                        color: FixKaroDesignSystem.brandNavy,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.schedule_rounded, color: Color(0xFF94A3B8), size: 10),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Text(
                        service.duration,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 10),
                      ),
                    ),
                  ],
                ),

                // Price + Book button
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        service.price,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: FixKaroDesignSystem.brandNavy,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton(
                      onPressed: () => widget.onBookService?.call(service),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandNavy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                        minimumSize: const Size(46, 24),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                        elevation: 0,
                      ),
                      child: const Text('Book', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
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
    final screenWidth = MediaQuery.sizeOf(context).width;

    final services = _getFilteredServices();
    final columns = isMobile ? 1 : (isDesktop ? 3 : 2);

    // Responsive aspect ratio for compact horizontal card layout
    final double cardAspectRatio;
    if (isMobile) {
      cardAspectRatio = screenWidth < 350 ? 2.3 : 2.55;
    } else if (isDesktop) {
      cardAspectRatio = 2.65;
    } else {
      cardAspectRatio = 2.55;
    }

    final showApplianceShowcase = _searchQuery.isEmpty &&
        (_selectedCategory == 'All Services' || _selectedCategory == 'Appliance Repair');

    return SingleChildScrollView(
      child: CustomerWebResponsiveContainer(
        padding: EdgeInsets.symmetric(
          vertical: isMobile ? 18 : 26,
          horizontal: isMobile ? 16 : 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 1. Header + Sort ──────────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: Row(
                    children: [
                      const Flexible(
                        child: Text(
                          'Service Catalog',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                            color: FixKaroDesignSystem.brandNavy,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${services.length} available',
                          style: const TextStyle(
                            color: FixKaroDesignSystem.brandNavy,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.04),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedSort,
                      dropdownColor: Colors.white,
                      style: const TextStyle(
                        color: FixKaroDesignSystem.brandNavy,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: FixKaroDesignSystem.brandNavy, size: 18),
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
            const SizedBox(height: 14),

            // ── 2. Search Bar ─────────────────────────────────────────────────
            TextField(
              controller: _searchController,
              style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w500, fontSize: 14),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                hintText: 'Search by service name, keywords, or repairs...',
                hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
                prefixIcon: const Icon(Icons.search_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Color(0xFF64748B), size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: FixKaroDesignSystem.brandOrange, width: 1.8),
                ),
              ),
              onChanged: (query) => setState(() => _searchQuery = query),
            ),

            // ── 3. Trending Suggestions ───────────────────────────────────────
            if (_searchQuery.isEmpty) ...[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    const Text(
                      'Trending:',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(width: 8),
                    ..._popularSuggestions.map((suggestion) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          onTap: () {
                            _searchController.text = suggestion;
                            setState(() => _searchQuery = suggestion);
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.trending_up_rounded, size: 12, color: FixKaroDesignSystem.brandOrange),
                                const SizedBox(width: 4),
                                Text(
                                  suggestion,
                                  style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),

            // ── 4. Category Chips ─────────────────────────────────────────────
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories.map((cat) {
                  final isSelected = _selectedCategory == cat;
                  final icon = _getCategoryIcon(cat);
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        icon,
                        size: 14,
                        color: isSelected ? FixKaroDesignSystem.brandOrange : const Color(0xFF64748B),
                      ),
                      label: Text(cat),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) setState(() => _selectedCategory = cat);
                      },
                      selectedColor: FixKaroDesignSystem.brandNavy,
                      backgroundColor: Colors.white,
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : const Color(0xFF475569),
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        fontSize: 12,
                      ),
                      side: BorderSide(
                        color: isSelected ? FixKaroDesignSystem.brandNavy : const Color(0xFFE2E8F0),
                      ),
                      elevation: isSelected ? 1.5 : 0,
                      shadowColor: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.25),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),

            // ── 5. Filter Chips ───────────────────────────────────────────────
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text('Filters:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                  const SizedBox(width: 8),
                  _filterChip(
                    label: '\u2605 4.5+',
                    selected: _minRating == 4.5,
                    onSelected: (val) => setState(() => _minRating = val ? 4.5 : null),
                  ),
                  const SizedBox(width: 6),
                  _filterChip(
                    label: '\u2605 4.0+',
                    selected: _minRating == 4.0,
                    onSelected: (val) => setState(() => _minRating = val ? 4.0 : null),
                  ),
                  const SizedBox(width: 6),
                  _filterChip(
                    label: 'Under \u20b9500',
                    selected: _maxPrice == 500,
                    onSelected: (val) => setState(() => _maxPrice = val ? 500 : null),
                  ),
                  const SizedBox(width: 6),
                  _filterChip(
                    label: 'Under \u20b91000',
                    selected: _maxPrice == 1000,
                    onSelected: (val) => setState(() => _maxPrice = val ? 1000 : null),
                  ),
                  const SizedBox(width: 6),
                  _filterChip(
                    label: '< 1 Hour',
                    selected: _durationFilter == '< 60m',
                    onSelected: (val) => setState(() => _durationFilter = val ? '< 60m' : null),
                  ),
                  if (_minRating != null || _maxPrice != null || _durationFilter != null) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _minRating = null;
                        _maxPrice = null;
                        _durationFilter = null;
                      }),
                      icon: const Icon(Icons.clear_all_rounded, size: 13, color: FixKaroDesignSystem.errorRose),
                      label: const Text('Reset', style: TextStyle(fontSize: 11, color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── 6. Appliance Showcase (conditional) ───────────────────────────
            if (showApplianceShowcase) _buildApplianceShowcaseSection(context),

            // ── 7. Section Sub-heading ────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _selectedCategory == 'All Services'
                      ? (_searchQuery.isNotEmpty ? 'Search Results' : 'All Repair Services')
                      : _selectedCategory,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: FixKaroDesignSystem.brandNavy,
                    letterSpacing: -0.2,
                  ),
                ),
                Text(
                  '${services.length} ${services.length == 1 ? 'service' : 'services'}',
                  style: const TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ── 8. Grid or Empty State ────────────────────────────────────────
            if (services.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      Icon(Icons.search_off_rounded, size: 52, color: const Color(0xFF94A3B8).withValues(alpha: 0.6)),
                      const SizedBox(height: 14),
                      const Text(
                        'No services found matching your criteria',
                        style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Try resetting filters or searching for another repair type.',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _selectedCategory = 'All Services';
                            _minRating = null;
                            _maxPrice = null;
                            _durationFilter = null;
                          });
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Show All Services'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.brandNavy,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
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
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 12,
                  childAspectRatio: cardAspectRatio,
                ),
                itemCount: services.length,
                itemBuilder: (context, index) {
                  return _buildCompactServiceCard(context, services[index]);
                },
              ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required ValueChanged<bool> onSelected,
  }) {
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: selected,
      onSelected: onSelected,
      selectedColor: FixKaroDesignSystem.brandOrange,
      backgroundColor: Colors.white,
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? Colors.white : const Color(0xFF475569),
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
      ),
      side: BorderSide(color: selected ? FixKaroDesignSystem.brandOrange : const Color(0xFFE2E8F0)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }
}
