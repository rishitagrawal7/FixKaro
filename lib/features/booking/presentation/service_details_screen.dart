import '../../../core/services/analytics_service.dart';
import '../../../core/services/app_config_service.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_service_image.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../cart/data/cart_repository.dart';
import '../../cart/domain/cart_item.dart';
import '../../cart/presentation/cart_screen.dart';
import '../../home/data/home_repository.dart';
import '../../home/data/saved_services_repository.dart';
import '../data/booking_repository.dart';
import '../domain/pricing_engine.dart';

import '../../profile/presentation/customer_auth_gate.dart';
import 'select_address_screen.dart';

class ServiceDetailsScreen extends StatefulWidget {
  const ServiceDetailsScreen({
    super.key,
    required this.service,
  });

  final PopularService service;

  @override
  State<ServiceDetailsScreen> createState() => _ServiceDetailsScreenState();
}

class _ServiceDetailsScreenState extends State<ServiceDetailsScreen> {
  final BookingRepository _repository = BookingRepository.instance;
  final CartRepository _cartRepository = CartRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;

  String _selectedOption = 'Standard Service';
  int _quantity = 1;
  bool _isAddingToCart = false;
  bool _isNavigating = false;

  late PopularService _currentService;

  List<String> get _availableOptions => [
    'Standard Service',
    'Express Service (+₹${AppConfigService.instance.expressSurcharge.toInt()})',
    'Inspection & Consultation',
  ];

  /// Returns the unit price for the currently selected option.
  double _computeUnitPrice() {
    final base = PricingEngine.parsePriceString(_currentService.price);
    if (_selectedOption.startsWith('Express Service')) {
      return base + AppConfigService.instance.expressSurcharge;
    }
    return base; // Standard and Inspection use base price
  }

  /// Formatted total price string for display in the bottom bar.
  String _formattedTotalPrice() {
    final total = _computeUnitPrice() * _quantity;
    return '₹${total.toStringAsFixed(0)}';
  }

  @override
  void initState() {
    super.initState();
    _currentService = widget.service;
    AnalyticsService.instance.logServiceView(widget.service.id);
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final backendData = await const HomeRepository().fetchServiceById(widget.service.id);
      if (backendData != null && mounted) {
        final title = backendData['title'] as String? ?? backendData['name'] as String? ?? _currentService.name;
        final description = backendData['description'] as String? ?? _currentService.description;
        final basePriceRupees = backendData['basePriceRupees'] as num?;
        final durationMinutes = backendData['durationMinutes'] as num?;
        final categoryId = backendData['categoryId'] as String? ?? (backendData['category'] is Map ? (backendData['category'] as Map)['id'] as String? : null) ?? _currentService.categoryId;

        final rawInclusions = backendData['inclusions'];
        final inclusions = rawInclusions is List
            ? rawInclusions.map((e) => e.toString()).toList()
            : _currentService.inclusions;
        final rawExclusions = backendData['exclusions'];
        final exclusions = rawExclusions is List
            ? rawExclusions.map((e) => e.toString()).toList()
            : _currentService.exclusions;
        final visitingPolicy = backendData['visitingPolicy'] as String? ?? _currentService.visitingPolicy;
        final rawFaqs = backendData['faqs'];
        final faqs = rawFaqs is List
            ? rawFaqs.map((e) => Map<String, dynamic>.from(e as Map)).toList()
            : _currentService.faqs;
        final rawReviews = backendData['reviews'];
        final reviews = rawReviews is List
            ? rawReviews.map((e) => Map<String, dynamic>.from(e as Map)).toList()
            : _currentService.reviews;

        _currentService = _currentService.copyWith(
          name: title,
          description: description,
          price: basePriceRupees != null ? 'Starting ₹$basePriceRupees' : _currentService.price,
          duration: durationMinutes != null ? '$durationMinutes min' : _currentService.duration,
          categoryId: categoryId,
          inclusions: inclusions,
          exclusions: exclusions,
          visitingPolicy: visitingPolicy,
          faqs: faqs,
          reviews: reviews,
        );
      }
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load service details. Please try again.';
        });
      }
    }
  }

  Future<void> _onAddToCartPressed() async {
    if (_isAddingToCart) return;

    setState(() {
      _isAddingToCart = true;
    });

    try {
      final success = _cartRepository.addToCart(
        _currentService,
        selectedOption: _selectedOption,
        quantity: _quantity,
        customUnitPrice: _computeUnitPrice(),
      );

      if (!mounted) return;

      if (success) {
        AnalyticsService.instance.logAddToCart(_currentService.id);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${_currentService.name} added to cart!'),
              duration: const Duration(seconds: 2),
              action: SnackBarAction(
                label: 'View Cart',
                textColor: FixKaroTheme.softFawn,
                onPressed: () {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CartScreen()),
                  );
                },
              ),
            ),
          );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please wait a moment before adding again.'),
            duration: Duration(seconds: 1),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isAddingToCart = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _repository.getServiceDetails(_currentService);

    return Scaffold(
      appBar: AppBar(
        title: Text(_currentService.name),
        actions: [
          ValueListenableBuilder<Set<String>>(
            valueListenable:
                SavedServicesRepository.instance.savedServiceIdsNotifier,
            builder: (context, savedIds, _) {
              final isSaved = savedIds.contains(_currentService.id);
              return IconButton(
                tooltip: isSaved ? 'Unsave' : 'Save',
                icon: Icon(
                  isSaved
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isSaved ? FixKaroDesignSystem.errorRose : null,
                ),
                onPressed: () {
                  SavedServicesRepository.instance.toggleSave(_currentService);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isSaved
                            ? '${_currentService.name} removed from saved.'
                            : '${_currentService.name} saved!',
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              );
            },
          ),
          ValueListenableBuilder<List<CartItem>>(
            valueListenable: _cartRepository.itemsNotifier,
            builder: (context, items, _) {
              final count = _cartRepository.totalItemCount;
              return IconButton(
                tooltip: 'Cart ($count)',
                icon: Badge(
                  isLabelVisible: count > 0,
                  label: Text('$count'),
                  backgroundColor: FixKaroTheme.softFawn,
                  textColor: FixKaroDesignSystem.cardSurface,
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CartScreen()),
                  );
                },
              );
            },
          ),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Service link copied!')),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const FixKaroLoadingState(message: 'Fetching service details...')
            : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: FixKaroEmptyState(
                        title: 'Something went wrong',
                        description: _errorMessage!,
                        action: ElevatedButton(
                          onPressed: _loadDetails,
                          child: const Text('Retry'),
                        ),
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(
                            FixKaroDesignSystem.spacingMd,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 960),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Service Header Banner
                                  Container(
                                    padding: const EdgeInsets.all(
                                      FixKaroDesignSystem.spacingLg,
                                    ),
                                    decoration: BoxDecoration(
                                      color: FixKaroDesignSystem.heroSurface,
                                      borderRadius: BorderRadius.circular(
                                        FixKaroDesignSystem.radiusXl,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            FixKaroDesignSystem.radiusLg,
                                          ),
                                          child: FixKaroServiceImage.forService(
                                            _currentService,
                                            width: 76,
                                            height: 76,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  FixKaroStatusBadge(
                                                    label:
                                                        '${_currentService.rating.toStringAsFixed(1)} ★',
                                                    color:
                                                        FixKaroDesignSystem.warningAmber,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  FixKaroStatusBadge(
                                                    label:
                                                        _currentService.duration,
                                                    color:
                                                        FixKaroDesignSystem.mutedBrown,
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                _currentService.name,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .headlineMedium,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                _currentService.description,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(
                                    height: FixKaroDesignSystem.spacingLg,
                                  ),

                                  // Service Customization / Options & Quantity Card
                                  FixKaroSectionCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Select Service Option',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                        ),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: _availableOptions.map((opt) {
                                            final isSelected =
                                                opt == _selectedOption;
                                            return ChoiceChip(
                                              label: Text(opt),
                                              selected: isSelected,
                                              selectedColor: FixKaroTheme.softFawn,
                                              labelStyle: TextStyle(
                                                color: isSelected
                                                    ? FixKaroDesignSystem
                                                        .cardSurface
                                                    : FixKaroTheme.carbonBlack,
                                                fontWeight: isSelected
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                              ),
                                              onSelected: (selected) {
                                                if (selected) {
                                                  setState(() {
                                                    _selectedOption = opt;
                                                  });
                                                }
                                              },
                                            );
                                          }).toList(),
                                        ),
                                        const SizedBox(height: 16),
                                        Row(
                                          children: [
                                            Text(
                                              'Quantity:',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                            const Spacer(),
                                            Container(
                                              decoration: BoxDecoration(
                                                color: FixKaroDesignSystem.softSand,
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    icon: const Icon(
                                                        Icons.remove_rounded),
                                                    onPressed: _quantity > 1
                                                        ? () => setState(() {
                                                              _quantity--;
                                                            })
                                                        : null,
                                                  ),
                                                  Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(horizontal: 12),
                                                    child: Text(
                                                      '$_quantity',
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .titleMedium
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.bold,
                                                          ),
                                                    ),
                                                  ),
                                                  IconButton(
                                                    icon: const Icon(
                                                        Icons.add_rounded),
                                                    onPressed: _quantity < 99
                                                        ? () => setState(() {
                                                              _quantity++;
                                                            })
                                                        : null,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(
                                    height: FixKaroDesignSystem.spacingLg,
                                  ),

                                  // Included Items Section (hidden if empty)
                                  if ((_currentService.inclusions.isNotEmpty ? _currentService.inclusions : details.includedItems).isNotEmpty) ...[
                                    FixKaroSectionCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'What\'s Included',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          const SizedBox(height: 12),
                                          ...(_currentService.inclusions.isNotEmpty ? _currentService.inclusions : details.includedItems).map(
                                            (item) => Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 10,
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Icon(
                                                    Icons.check_circle_rounded,
                                                    color: FixKaroDesignSystem
                                                        .successGreen,
                                                    size: 20,
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Text(
                                                      item,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodyLarge,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: FixKaroDesignSystem.spacingLg),
                                  ],

                                  // Excluded Items Section (hidden if empty)
                                  if (_currentService.exclusions.isNotEmpty) ...[
                                    FixKaroSectionCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'What\'s Excluded',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          const SizedBox(height: 12),
                                          ..._currentService.exclusions.map(
                                            (item) => Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 10,
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Icon(
                                                    Icons.remove_circle_outline_rounded,
                                                    color: FixKaroDesignSystem
                                                        .errorRose,
                                                    size: 20,
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Text(
                                                      item,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodyLarge,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: FixKaroDesignSystem.spacingLg),
                                  ],

                                  // Visiting & Extra Charge Policy Section (hidden if empty)
                                  if (_currentService.visitingPolicy != null && _currentService.visitingPolicy!.trim().isNotEmpty) ...[
                                    FixKaroSectionCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Visiting & Extra Charge Policy',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Icon(
                                                Icons.info_outline_rounded,
                                                color: FixKaroTheme.softFawn,
                                                size: 20,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  _currentService.visitingPolicy!,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: FixKaroDesignSystem.spacingLg),
                                  ],

                                  // FAQs Section (hidden if empty)
                                  if (_currentService.faqs.isNotEmpty) ...[
                                    FixKaroSectionCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Frequently Asked Questions',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          const SizedBox(height: 12),
                                          ..._currentService.faqs.map(
                                            (faq) => Padding(
                                              padding: const EdgeInsets.only(bottom: 12),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    faq['question']?.toString() ?? '',
                                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                                          fontWeight: FontWeight.w600,
                                                        ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    faq['answer']?.toString() ?? '',
                                                    style: Theme.of(context).textTheme.bodyMedium,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: FixKaroDesignSystem.spacingLg),
                                  ],

                                  // Customer Reviews Section (real data only, hidden if empty)
                                  if (_currentService.reviews.isNotEmpty) ...[
                                    FixKaroSectionCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Customer Reviews',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          const SizedBox(height: 12),
                                          ..._currentService.reviews.map(
                                            (rev) => Padding(
                                              padding: const EdgeInsets.only(bottom: 12),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Text(
                                                        '${rev['score'] ?? 5} ★',
                                                        style: const TextStyle(
                                                          color: FixKaroDesignSystem.warningAmber,
                                                          fontWeight: FontWeight.bold,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Text(
                                                        rev['customerName']?.toString() ?? 'Verified Customer',
                                                        style: Theme.of(context).textTheme.titleSmall,
                                                      ),
                                                    ],
                                                  ),
                                                  if (rev['reviewText'] != null && rev['reviewText'].toString().isNotEmpty) ...[
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      rev['reviewText'].toString(),
                                                      style: Theme.of(context).textTheme.bodyMedium,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: FixKaroDesignSystem.spacingLg),
                                  ],

                                  // Highlights & Trust Section
                                  FixKaroSectionCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'FixKaro Promise & Warranty',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                        ),
                                        const SizedBox(height: 12),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: FixKaroDesignSystem.softSand,
                                            borderRadius: BorderRadius.circular(
                                              FixKaroDesignSystem.radiusMd,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.verified_rounded,
                                                color: FixKaroTheme.softFawn,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  details.warranty,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelLarge,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        ...details.highlights.map(
                                          (highlight) => Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.shield_outlined,
                                                  color:
                                                      FixKaroTheme.carbonBlack,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  highlight,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(
                                    height: FixKaroDesignSystem.spacingXl,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Sticky Bottom Action Bar
                      Container(
                        padding: const EdgeInsets.all(
                          FixKaroDesignSystem.spacingMd,
                        ),
                        decoration: const BoxDecoration(
                          color: FixKaroDesignSystem.cardSurface,
                          border: Border(
                            top: BorderSide(
                              color: FixKaroDesignSystem.cardBorder,
                            ),
                          ),
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 800),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Price (×$_quantity)',
                                            style: Theme.of(context).textTheme.bodyMedium,
                                          ),
                                          Text(
                                            _formattedTotalPrice(),
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      onPressed: _isAddingToCart ? null : _onAddToCartPressed,
                                      icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                                      label: Text(_isAddingToCart ? 'Adding...' : 'Add to Cart'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: _isNavigating
                                        ? null
                                        : () async {
                                            setState(() => _isNavigating = true);
                                            try {
                                              final authed = await ensureCustomerAuthenticated(context);
                                              if (!authed || !context.mounted) return;

                                              final unitPrice = _computeUnitPrice();
                                              final configuredPrice = _quantity > 1
                                                  ? '₹${(unitPrice * _quantity).toStringAsFixed(0)}'
                                                  : '₹${unitPrice.toStringAsFixed(0)}';
                                              final configuredName = _selectedOption != 'Standard Service'
                                                  ? '${_currentService.name} ($_selectedOption)'
                                                  : _currentService.name;
                                              final serviceToBook = _currentService.copyWith(
                                                price: configuredPrice,
                                                name: configuredName,
                                              );

                                              if (!context.mounted) return;
                                              await Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (_) => SelectAddressScreen(
                                                    service: serviceToBook,
                                                  ),
                                                ),
                                              );
                                            } finally {
                                              if (mounted) {
                                                setState(() => _isNavigating = false);
                                              }
                                            }
                                          },
                                    icon: const Icon(
                                      Icons.flash_on_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Book Now'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
