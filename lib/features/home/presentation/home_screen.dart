import 'package:fixkaro_app/features/booking/presentation/booking_extras.dart';
import 'package:fixkaro_app/features/booking/presentation/help_cards.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/fixkaro_logo.dart';
import '../../../core/widgets/fixkaro_service_image.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/presentation/bookings_list_view.dart';
import '../../booking/presentation/service_details_screen.dart';
import '../../../core/services/localization_service.dart';
import '../../cart/data/cart_repository.dart';
import '../../cart/domain/cart_item.dart';
import '../../cart/presentation/cart_screen.dart';
import '../../profile/data/notification_repository.dart';
import '../../profile/presentation/notifications_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import '../data/home_repository.dart';
import '../data/location_service.dart';
import '../data/location_state.dart';
import '../data/pin_code_service.dart';
import '../data/saved_services_repository.dart';
import '../data/search_repository.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/app_config_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Hidden for the pilot: the banner promises 60 minutes and nothing backs it. [[DECIDE]]
  static final bool _showExpressPromo = false;

  final HomeRepository _repository = const HomeRepository();
  final FixKaroLocationService _locationService =
      const FixKaroLocationService();
  final SearchRepository _searchRepository = SearchRepository.instance;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _searchDebounceTimer;
  FixKaroLocationState _locationState = const FixKaroLocationState();
  String _selectedCategoryId = '';
  String _searchQuery = '';
  int _currentTabIndex = 0;
  bool _showSearchSuggestions = false;

  bool _isLoadingCatalog = true;
  String? _catalogError;
  List<ServiceCategory> _categories = [];
  List<PopularService> _services = [];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _isLoadingCatalog = true;
      _catalogError = null;
    });

    try {
      final results = await Future.wait([
        _repository.fetchCategoriesFromApi(),
        _repository.fetchServicesFromApi(pincode: _locationState.pincode),
      ]);
      final cats = results[0] as List<ServiceCategory>;
      final servs = results[1] as List<PopularService>;
      final seenServiceNames = <String>{};
      final uniqueServs = servs
          .where((s) => seenServiceNames.add(s.name.trim().toLowerCase()))
          .toList();

      if (mounted) {
        setState(() {
          _categories = cats;
          _services = uniqueServs;
          _isLoadingCatalog = false;
          _catalogError = null;
          if (_selectedCategoryId.isNotEmpty &&
              !_categories.any((c) => c.id == _selectedCategoryId)) {
            _selectedCategoryId = '';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _categories = _repository.getCategories();
          final seenFallback = <String>{};
          _services = _repository
              .getPopularServices()
              .where((s) => seenFallback.add(s.name.trim().toLowerCase()))
              .toList();
          _isLoadingCatalog = false;
          // Nothing kept from before: say the load failed, not that there are no services
          _catalogError = _services.isEmpty ? tr('common.check_internet') : null;
          if (_selectedCategoryId.isNotEmpty &&
              !_categories.any((c) => c.id == _selectedCategoryId)) {
            _selectedCategoryId = '';
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, currentLang, _) {
        final categories = _categories;
        final services = _services;
        final query = _searchQuery.trim().toLowerCase();
        final filteredServices = services.where((service) {
          final category = categories.firstWhere(
            (c) => c.id == service.categoryId,
            orElse: () => const ServiceCategory(id: '', name: '', icon: ''),
          );
          final matchesQuery =
              query.isEmpty ||
              service.name.toLowerCase().contains(query) ||
              service.description.toLowerCase().contains(query) ||
              category.name.toLowerCase().contains(query) ||
              service.keywords.any(
                (kw) =>
                    kw.toLowerCase().contains(query) ||
                    query.contains(kw.toLowerCase()),
              ) ||
              service.tags.any((tag) => tag.toLowerCase().contains(query));
          final matchesCategory =
              _selectedCategoryId.isEmpty ||
              query.isNotEmpty ||
              service.categoryId == _selectedCategoryId;
          return matchesQuery && matchesCategory;
        }).toList();

        return Scaffold(
          appBar: AppBar(
            title: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FixKaroLogo.symbol(height: 26, width: 26),
                SizedBox(width: 8),
                Flexible(child: Text('FixKaro', overflow: TextOverflow.ellipsis)),
              ],
            ),
            actions: [
              const HelpAction(),
              ValueListenableBuilder<Set<String>>(
                valueListenable:
                    SavedServicesRepository.instance.savedServiceIdsNotifier,
                builder: (context, savedIds, _) {
                  final count = savedIds.length;
                  return IconButton(
                    tooltip:
                        tr('home.fmt_saved_services_count', {'saved_services': FixKaroLocalization.tr('saved_services'), 'count': count}),
                    icon: Badge(
                      isLabelVisible: count > 0,
                      label: Text(tr('home.fmt_count', {'count': count})),
                      backgroundColor: FixKaroTheme.softFawn,
                      textColor: FixKaroDesignSystem.cardSurface,
                      child: const Icon(Icons.favorite_border_rounded),
                    ),
                    onPressed: () {
                      _showSavedServicesSheet(context, services);
                    },
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ValueListenableBuilder<List<FixKaroNotification>>(
                  valueListenable: NotificationRepository.instance.notificationsNotifier,
                  builder: (context, notifications, _) {
                    final unread = notifications.where((n) => !n.isRead).length;
                    return Badge(
                      isLabelVisible: unread > 0,
                      label: Text(unread > 9 ? '9+' : '$unread'),
                      child: IconButton(
                        tooltip: FixKaroLocalization.tr('notifications'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const NotificationsScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.notifications_none_rounded),
                      ),
                    );
                  },
                ),
              ),
            ],
            ),
          body: SafeArea(
            child: _currentTabIndex == 1
                ? BookingsListView(
                    onExplorePressed: () {
                      setState(() {
                        _currentTabIndex = 0;
                      });
                    },
                  )
                : _currentTabIndex == 2
                ? CartScreen(onExplorePressed: () => setState(() => _currentTabIndex = 0))
                : _currentTabIndex == 3
                ? ProfileScreen(
                    onNavigateToTab: (index) {
                      setState(() {
                        _currentTabIndex = index;
                      });
                    },
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      // Taller cards when the customer uses a larger system font
                      final textScale = math.max(1.0, MediaQuery.textScalerOf(context).scale(16) / 16);
                      final crossAxisCount = constraints.maxWidth >= 900
                          ? 3
                          : (constraints.maxWidth >= 600 ? 2 : 1);
                      final childAspectRatio = constraints.maxWidth >= 900
                          ? 0.82
                          : (constraints.maxWidth >= 600 ? 1.05 : 0.95);
                      final whyCrossAxisCount = constraints.maxWidth >= 900 ? 4 : 2;
                      final whyChildAspectRatio = constraints.maxWidth >= 900
                          ? 1.85
                          : (constraints.maxWidth >= 600 ? 2.8 : (constraints.maxWidth >= 380 ? 1.35 : 1.05));

                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          FixKaroDesignSystem.spacingMd,
                          FixKaroDesignSystem.spacingMd,
                          FixKaroDesignSystem.spacingMd,
                          56.0,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 960),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FixKaroSectionCard(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      FixKaroDesignSystem.radiusLg,
                                    ),
                                    onTap: _showLocationSheet,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.location_on_rounded,
                                            color: FixKaroTheme.softFawn,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  FixKaroLocalization.tr(
                                                    'your_location',
                                                  ),
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.bodySmall,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  _locationState.displayName,
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.titleLarge,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                          ),
                                        ],
                          ),
                      ),
                                  ),
                                ),
                                const SizedBox(
                                  height: FixKaroDesignSystem.spacingMd,
                                ),
                                Semantics(
                                  label: FixKaroLocalization.tr('search_hint'),
                                  child: Column(
                                    children: [
                                      TextField(
                                        controller: _searchController,
                                        focusNode: _searchFocusNode,
                                        onChanged: (value) {
                                          // Update filter query immediately so
                                          // the GridView re-renders without
                                          // waiting for the debounce timer.
                                          setState(() {
                                            _searchQuery = value.trim();
                                            // Only show suggestions overlay for
                                            // recent searches (empty query).
                                            // When a query is active the
                                            // filtered GridView is the result.
                                            _showSearchSuggestions = value.trim().isEmpty && _searchFocusNode.hasFocus;
                                          });
                                          // Debounce the heavier backend/
                                          // suggestion fetch only.
                                          _searchDebounceTimer?.cancel();
                                          _searchDebounceTimer = Timer(
                                            const Duration(milliseconds: 150),
                                            () {
                                              // Backend suggestion fetch
                                              // would go here if needed.
                                            },
                                          );
                                        },
                                        onTap: () {
                                          setState(() {
                                            // Show overlay only for recent searches (empty query).
                                            _showSearchSuggestions = _searchController.text.trim().isEmpty;
                                          });
                                        },
                                        onSubmitted: (value) {
                                          if (value.trim().isNotEmpty) {
                                            _searchRepository.addRecentSearch(value.trim());
                                            AnalyticsService.instance.logSearch(value.trim());
                                            setState(() {
                                              _searchQuery = value.trim();
                                              _showSearchSuggestions = false;
                                            });
                                            _searchFocusNode.unfocus();
                                          }
                                        },
                                        decoration: InputDecoration(
                                          hintText: FixKaroLocalization.tr(
                                            'search_hint',
                                          ),
                                          prefixIcon: const Icon(
                                            Icons.search_rounded,
                                            color: FixKaroTheme.softFawn,
                                          ),
                                          suffixIcon:
                                              _searchController.text.isNotEmpty
                                              ? IconButton(
                                                  tooltip: tr('home.clear_search'),
                                                  onPressed: () {
                                                    _searchDebounceTimer?.cancel();
                                                    _searchController.clear();
                                                    setState(
                                                      () {
                                                        _searchQuery = '';
                                                        _showSearchSuggestions = false;
                                                      },
                                                    );
                                                  },
                                                  icon: const Icon(
                                                    Icons.clear_rounded,
                                                  ),
                                                )
                                              : null,
                                        ),
                                      ),
                                      if (_showSearchSuggestions) _buildSearchOverlay(services, categories),
                                    ],
                                  ),
                                ),
                                const SizedBox(
                                  height: FixKaroDesignSystem.spacingLg,
                                ),
                                if (query.isEmpty)
                                  ValueListenableBuilder<Map<String, dynamic>?>(
                                    valueListenable: AppConfigService.instance.configNotifier,
                                    builder: (context, _, _) {
                                      final banners = AppConfigService.instance.banners;
                                      if (banners.isEmpty) return const SizedBox.shrink();
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 16),
                                        child: SizedBox(
                                          height: 110,
                                          child: ListView.separated(
                                            scrollDirection: Axis.horizontal,
                                            itemCount: banners.length,
                                            separatorBuilder: (_, _) => const SizedBox(width: 12),
                                            itemBuilder: (ctx, idx) {
                                              final b = banners[idx];
                                              final img = b['imageUrl']?.toString() ?? '';
                                              return Container(
                                                width: 260,
                                                decoration: BoxDecoration(
                                                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                                                  gradient: const LinearGradient(
                                                    colors: [Color(0xFFFFF7ED), Color(0xFFFFEDD5)],
                                                  ),
                                                  border: Border.all(color: const Color(0xFFFDBA74).withValues(alpha: 0.5)),
                                                ),
                                                padding: const EdgeInsets.all(12),
                                                child: Row(
                                                  children: [
                                                    if (img.isNotEmpty)
                                                      ClipRRect(
                                                        borderRadius: BorderRadius.circular(8),
                                                        child: Image.network(
                                                          img,
                                                          width: 50,
                                                          height: 50,
                                                          cacheWidth: (50 * MediaQuery.devicePixelRatioOf(context)).round(),
                                                          fit: BoxFit.cover,
                                                          errorBuilder: (_, _, _) => const Icon(Icons.campaign_rounded, color: FixKaroDesignSystem.brandOrange, size: 30),
                                                        ),
                                                      )
                                                    else
                                                      const Icon(Icons.campaign_rounded, color: FixKaroDesignSystem.brandOrange, size: 30),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        mainAxisAlignment: MainAxisAlignment.center,
                                                        children: [
                                                          Text(b['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                                                          if ((b['subtitle']?.toString() ?? '').isNotEmpty)
                                                            Text(b['subtitle'].toString(), style: const TextStyle(fontSize: 11, color: Colors.black87), maxLines: 2, overflow: TextOverflow.ellipsis),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                if (query.isEmpty)
                                  Text(
                                    FixKaroLocalization.tr('browse_categories'),
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                const SizedBox(height: 12),
                                if (query.isEmpty && _isLoadingCatalog && categories.isEmpty)
                                  const SizedBox(
                                    height: 148,
                                    child: Center(
                                      child: SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    ),
                                  )
                                else if (query.isEmpty && categories.isNotEmpty)
                                  SizedBox(
                                    height: 148,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: categories.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(width: 10),
                                      itemBuilder: (context, index) {
                                        final category = categories[index];
                                        final isSelected =
                                            category.id == _selectedCategoryId;
                                        final assetPath =
                                            FixKaroServiceImage.resolveCategoryAssetPath(
                                          category.id,
                                          category.name,
                                        );
                                        return Semantics(
                                          button: true,
                                          label: category.name,
                                          child: GestureDetector(
                                            onTap: () {
                                              setState(() {
                                                _selectedCategoryId =
                                                    isSelected
                                                        ? ''
                                                        : category.id;
                                              });
                                            },
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                  milliseconds: 160),
                                              width: 118,
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? FixKaroDesignSystem
                                                          .heroSurface
                                                    : FixKaroDesignSystem
                                                          .cardSurface,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  FixKaroDesignSystem.radiusLg,
                                                ),
                                                border: Border.all(
                                                  color: isSelected
                                                      ? FixKaroTheme.softFawn
                                                      : FixKaroDesignSystem
                                                            .cardBorder,
                                                  width:
                                                      isSelected ? 2.0 : 1.0,
                                                ),
                                                boxShadow: isSelected
                                                    ? [
                                                        BoxShadow(
                                                          color: FixKaroTheme
                                                              .softFawn
                                                              .withValues(
                                                                  alpha: 0.25),
                                                          blurRadius: 8,
                                                          offset: const Offset(
                                                              0, 2),
                                                        ),
                                                      ]
                                                    : null,
                                              ),
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  FixKaroDesignSystem.radiusLg,
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    // 3D Illustration — 68% of card
                                                    Expanded(
                                                      flex: 68,
                                                      child: Container(
                                                        color: const Color(0xFFFAF6EE),
                                                        padding: const EdgeInsets.all(6),
                                                        child: Image.asset(
                                                          assetPath,
                                                          fit: BoxFit.contain,
                                                          errorBuilder:
                                                              (_, _, _) =>
                                                                  Container(
                                                            color: FixKaroDesignSystem
                                                                .heroSurface,
                                                            alignment:
                                                                Alignment.center,
                                                            child: Text(
                                                              category.icon
                                                                          .length <=
                                                                      4
                                                                  ? category.icon
                                                                  : '🛠️',
                                                              style:
                                                                  const TextStyle(
                                                                      fontSize:
                                                                          28),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    // Label — 32% of card
                                                    Expanded(
                                                      flex: 32,
                                                      child: Container(
                                                        alignment:
                                                            Alignment.center,
                                                        padding: const EdgeInsets
                                                            .symmetric(
                                                            horizontal: 6,
                                                            vertical: 3),
                                                        color: isSelected
                                                            ? FixKaroDesignSystem
                                                                  .heroSurface
                                                            : FixKaroDesignSystem
                                                                  .cardSurface,
                                                        child: Text(
                                                          category.name,
                                                          textAlign:
                                                              TextAlign.center,
                                                          maxLines: 2,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight: isSelected
                                                                ? FontWeight.w700
                                                                : FontWeight
                                                                      .w600,
                                                            color: FixKaroTheme
                                                                .carbonBlack,
                                                            height: 1.15,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                if (query.isEmpty) ...[
                                  const SizedBox(height: FixKaroDesignSystem.spacingMd),
                                  RebookLastCard(services: services),
                                  const SizedBox(
                                    height: FixKaroDesignSystem.spacingXl,
                                  ),
                                  Container(
                                  width: double.infinity,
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
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              FixKaroLocalization.tr(
                                                'home_hero_title',
                                              ),
                                              style: Theme.of(
                                                context,
                                              ).textTheme.headlineMedium,
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              FixKaroLocalization.tr(
                                                'home_hero_subtitle',
                                              ),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(
                                                    color: FixKaroTheme
                                                        .carbonBlack,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      const Icon(
                                        Icons.home_repair_service_rounded,
                                        size: 64,
                                        color: FixKaroTheme.carbonBlack,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(
                                  height: FixKaroDesignSystem.spacingMd,
                                ),
                                if (_showExpressPromo) LayoutBuilder(
                                  builder: (context, constraints) {
                                    final isNarrow = constraints.maxWidth < 360;
                                    return Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: FixKaroDesignSystem.spacingLg,
                                        vertical: 14,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: FixKaroDesignSystem.hero3DGradient,
                                        borderRadius: BorderRadius.circular(
                                          FixKaroDesignSystem.radiusXl,
                                        ),
                                        boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
                                      ),
                                      child: isNarrow
                                          ? Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Icon(
                                                      Icons.bolt_rounded,
                                                      color: FixKaroDesignSystem.brandOrange,
                                                      size: 20,
                                                    ),
                                                    SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        tr('home.express_repair_60_min_priority'),
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 13,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  tr('home.100_priority_fee_in_serviceable'),
                                                  style: TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 11,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                if (services.isNotEmpty) ...[
                                                  const SizedBox(height: 10),
                                                  GestureDetector(
                                                    onTap: () {
                                                      Navigator.of(context).push(
                                                        MaterialPageRoute(
                                                          builder: (_) => ServiceDetailsScreen(
                                                            service: services.first,
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(
                                                        horizontal: 14,
                                                        vertical: 6,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: FixKaroDesignSystem.brandOrange,
                                                        borderRadius: BorderRadius.circular(
                                                          FixKaroDesignSystem.radiusPill,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        tr('home.book_express'),
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 11,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            )
                                          : Row(
                                              children: [
                                                const Icon(
                                                  Icons.bolt_rounded,
                                                  color: FixKaroDesignSystem.brandOrange,
                                                  size: 22,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        tr('home.express_repair_60_min_priority_2'),
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 13,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                      SizedBox(height: 2),
                                                      Text(
                                                        tr('home.100_priority_fee_in_serviceable'),
                                                        style: TextStyle(
                                                          color: Colors.white70,
                                                          fontSize: 11,
                                                        ),
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (services.isNotEmpty) ...[
                                                  const SizedBox(width: 8),
                                                  GestureDetector(
                                                    onTap: () {
                                                      Navigator.of(context).push(
                                                        MaterialPageRoute(
                                                          builder: (_) => ServiceDetailsScreen(
                                                            service: services.first,
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(
                                                        horizontal: 14,
                                                        vertical: 8,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: FixKaroDesignSystem.brandOrange,
                                                        borderRadius: BorderRadius.circular(
                                                          FixKaroDesignSystem.radiusPill,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        tr('home.book_express'),
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 11,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                    );
                                  },
                                ),
                                ],
                                const SizedBox(
                                  height: FixKaroDesignSystem.spacingXl,
                                ),
                                Text(
                                  FixKaroLocalization.tr('popular_services'),
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 12),
                                if (_isLoadingCatalog && services.isEmpty)
                                  const Center(
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(vertical: 40),
                                      child: CircularProgressIndicator(),
                                    ),
                                  )
                                else if (_catalogError != null && services.isEmpty)
                                  FixKaroEmptyState(
                                    title: tr('home.unable_to_load_services'),
                                    description: _catalogError!,
                                    action: ElevatedButton.icon(
                                      onPressed: _loadCatalog,
                                      icon: const Icon(Icons.refresh_rounded, size: 16),
                                      label: Text(tr('home.retry')),
                                    ),
                                  )
                                else if (services.isEmpty)
                                  FixKaroEmptyState(
                                    title: tr('home.no_services_available'),
                                    description: tr('home.no_active_services'),
                                    action: ElevatedButton.icon(
                                      onPressed: _loadCatalog,
                                      icon: const Icon(Icons.refresh_rounded, size: 16),
                                      label: Text(tr('home.refresh')),
                                    ),
                                  )
                                else if (filteredServices.isEmpty)
                                  FixKaroEmptyState(
                                    title: FixKaroLocalization.tr(
                                      'no_services_found',
                                    ),
                                    description: FixKaroLocalization.tr(
                                      'no_services_desc',
                                    ),
                                    action: ElevatedButton.icon(
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {
                                          _searchQuery = '';
                                          _selectedCategoryId = '';
                                        });
                                      },
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        FixKaroLocalization.tr(
                                          'clear_search_filters',
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  GridView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: crossAxisCount,
                                          crossAxisSpacing: 12,
                                          mainAxisSpacing: 12,
                                          childAspectRatio: childAspectRatio / textScale,
                                        ),
                                    itemCount: filteredServices.length,
                                    itemBuilder: (context, index) {
                                      final service = filteredServices[index];
                                      return _ServiceTile(service: service);
                                    },
                                  ),
                                const SizedBox(
                                  height: FixKaroDesignSystem.spacingLg,
                                ),
                                FixKaroSectionCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        FixKaroLocalization.tr('why_fixkaro'),
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleLarge,
                                        ),
                                      const SizedBox(height: 12),
                                      GridView.count(
                                        crossAxisCount: whyCrossAxisCount,
                                        crossAxisSpacing: 10,
                                        mainAxisSpacing: 10,
                                        childAspectRatio: whyChildAspectRatio / textScale,
                                        shrinkWrap: true,
                                        physics: const NeverScrollableScrollPhysics(),
                                        children: [
                                          _ValuePoint(
                                            icon: Icons.verified_user_rounded,
                                            tag: 'Verified',
                                            title: FixKaroLocalization.tr('verified'),
                                            text: FixKaroLocalization.tr('verified_desc'),
                                          ),
                                          _ValuePoint(
                                            icon: Icons.currency_rupee_rounded,
                                            tag: 'Upfront',
                                            title: FixKaroLocalization.tr('transparent'),
                                            text: FixKaroLocalization.tr('transparent_desc'),
                                          ),
                                          _ValuePoint(
                                            icon: Icons.shield_rounded,
                                            tag: '30-Day',
                                            title: FixKaroLocalization.tr('secure'),
                                            text: FixKaroLocalization.tr('secure_desc'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(
                                  height: FixKaroDesignSystem.spacingLg,
                                ),
                                FixKaroSectionCard(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        FixKaroLocalization.tr(
                                          'fixkaro_promise',
                                        ),
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleLarge,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        FixKaroLocalization.tr(
                                          'fixkaro_promise_desc',
                                        ),
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodyMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentTabIndex,
            onDestinationSelected: (index) {
              setState(() {
                _currentTabIndex = index;
              });
            },
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_rounded),
                label: FixKaroLocalization.tr('home'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.receipt_long_rounded),
                label: FixKaroLocalization.tr('bookings'),
              ),
              NavigationDestination(
                icon: ValueListenableBuilder<List<CartItem>>(
                  valueListenable: CartRepository.instance.itemsNotifier,
                  builder: (context, items, child) {
                    final count = items.fold<int>(
                      0,
                      (sum, i) => sum + i.quantity,
                    );
                    return Badge(
                      isLabelVisible: count > 0,
                      label: Text(tr('home.fmt_count', {'count': count})),
                      backgroundColor: FixKaroTheme.softFawn,
                      textColor: FixKaroDesignSystem.cardSurface,
                      child: const Icon(Icons.shopping_cart_outlined),
                    );
                  },
                ),
                label: FixKaroLocalization.tr('cart'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.person_outline_rounded),
                label: FixKaroLocalization.tr('profile'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSearchOverlay(List<PopularService> services, List<ServiceCategory> categories) {
    final query = _searchController.text.trim().toLowerCase();
    final recentSearches = _searchRepository.getRecentSearches();

    // Generate suggestions based on current input
    final suggestions = <String>[];
    if (query.isNotEmpty) {
      for (final service in services) {
        if (service.name.toLowerCase().contains(query)) {
          suggestions.add(service.name);
        }
        if (suggestions.length >= 5) break;
      }
      if (suggestions.length < 5) {
        for (final category in categories) {
          if (category.name.toLowerCase().contains(query) && !suggestions.contains(category.name)) {
            suggestions.add(category.name);
          }
          if (suggestions.length >= 5) break;
        }
      }
    }

    final showRecent = query.isEmpty && recentSearches.isNotEmpty;
    final showSuggestions = query.isNotEmpty && suggestions.isNotEmpty;

    if (!showRecent && !showSuggestions) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showRecent) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  const Icon(Icons.history_rounded, size: 16, color: FixKaroTheme.mutedText),
                  const SizedBox(width: 8),
                  Text(tr('home.recent_searches'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText)),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      await _searchRepository.clearRecentSearches();
                      setState(() => _showSearchSuggestions = false);
                    },
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 28)),
                    child: Text(tr('home.clear'), style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ),
            ...recentSearches.take(5).map((recent) => ListTile(
              dense: true,
              leading: const Icon(Icons.history_rounded, size: 18, color: FixKaroTheme.softFawn),
              title: Text(recent, style: const TextStyle(fontSize: 14)),
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded, size: 16),
                onPressed: () async {
                  await _searchRepository.removeRecentSearch(recent);
                  setState(() {});
                },
              ),
              onTap: () {
                _searchController.text = recent;
                setState(() {
                  _searchQuery = recent;
                  _showSearchSuggestions = false;
                });
                _searchFocusNode.unfocus();
              },
            )),
          ],
          if (showSuggestions) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline_rounded, size: 16, color: FixKaroTheme.mutedText),
                  SizedBox(width: 8),
                  Text(tr('home.suggestions'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText)),
                ],
              ),
            ),
            ...suggestions.map((suggestion) => ListTile(
              dense: true,
              leading: const Icon(Icons.search_rounded, size: 18, color: FixKaroTheme.softFawn),
              title: Text(suggestion, style: const TextStyle(fontSize: 14)),
              onTap: () {
                _searchController.text = suggestion;
                _searchRepository.addRecentSearch(suggestion);
                setState(() {
                  _searchQuery = suggestion;
                  _showSearchSuggestions = false;
                });
                _searchFocusNode.unfocus();
              },
            )),
          ],
        ],
      ),
    );
  }

  Future<void> _showLocationSheet() async {
    final resultState = await showModalBottomSheet<FixKaroLocationState>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return _LocationSelectionSheet(
          initialState: _locationState,
          locationService: _locationService,
        );
      },
    );

    if (resultState != null && mounted) {
      setState(() {
        _locationState = resultState;
      });
      _loadCatalog();
    }
  }

  void _showSavedServicesSheet(
    BuildContext context,
    List<PopularService> services,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: ValueListenableBuilder<Set<String>>(
              valueListenable:
                  SavedServicesRepository.instance.savedServiceIdsNotifier,
              builder: (context, savedIds, _) {
                final savedServices = SavedServicesRepository.instance
                    .getSavedServices(services);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('home.saved_services', {'savedServices': savedServices.length}),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    if (savedServices.isEmpty)
                      FixKaroEmptyState(
                        title: tr('home.no_saved_services'),
                        description: tr('home.saved_hint'),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: savedServices.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final service = savedServices[index];
                            return ListTile(
                              leading: const Icon(
                                Icons.build_circle_outlined,
                                color: FixKaroTheme.softFawn,
                              ),
                              title: Text(service.name),
                              subtitle: Text(service.price),
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.favorite_rounded,
                                  color: FixKaroDesignSystem.errorRose,
                                ),
                                onPressed: () {
                                  SavedServicesRepository.instance.toggleSave(
                                    service,
                                  );
                                },
                              ),
                              onTap: () {
                                Navigator.of(context).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ServiceDetailsScreen(service: service),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _LocationSelectionSheet extends StatefulWidget {
  const _LocationSelectionSheet({
    required this.initialState,
    required this.locationService,
  });

  final FixKaroLocationState initialState;
  final FixKaroLocationService locationService;

  @override
  State<_LocationSelectionSheet> createState() =>
      _LocationSelectionSheetState();
}

class _LocationSelectionSheetState extends State<_LocationSelectionSheet> {
  final PinCodeLookupService _pinCodeService = const PinCodeLookupService();
  final TextEditingController _pinController = TextEditingController();

  int _selectedTab =
      0; // 0: PIN Code, 1: GPS Location, 2: Popular Cities, 3: Saved Addresses
  PinCodeResult _pinResult = const PinCodeResult();
  bool _isLoadingPin = false;
  bool _isDetectingGps = false;
  FixKaroLocationState? _gpsState;
  String? _selectedLocalityName;
  int _lookupRequestId = 0;

  static const List<String> _popularCities = ['Gwalior'];

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _performPinLookup([String? input]) async {
    final pincode = (input ?? _pinController.text).trim();
    final currentRequestId = ++_lookupRequestId;

    if (pincode.length != 6 || !PinCodeLookupService.isValidPinCode(pincode)) {
      setState(() {
        _isLoadingPin = false;
        _selectedLocalityName = null;
        _pinResult = pincode.length == 6
            ? PinCodeResult(
                status: PinCodeStatus.invalidFormat,
                pincode: pincode,
                errorMessage: tr('address_form.pin_six_digits'),
              )
            : const PinCodeResult();
      });
      return;
    }

    setState(() {
      _isLoadingPin = true;
      _pinResult = const PinCodeResult(status: PinCodeStatus.loading);
      _selectedLocalityName = null;
    });

    final result = await _pinCodeService.lookupPinCode(pincode);

    if (!mounted || currentRequestId != _lookupRequestId) return;

    setState(() {
      _isLoadingPin = false;
      _pinResult = result;
      if (result.status == PinCodeStatus.success &&
          result.localities.isNotEmpty) {
        _selectedLocalityName = result.localities.length == 1
            ? result.localities.first.name
            : null;
      } else if (result.status != PinCodeStatus.success) {
        NotificationRepository.instance.emitEvent(
          PinLookupFailedEvent(pincode, reason: result.errorMessage),
        );
      }
    });
  }

  bool _checkingArea = false;
  String? _unservedPin;

  Future<void> _detectGpsLocation() async {
    setState(() {
      _isDetectingGps = true;
      _gpsState = FixKaroLocationState(
        status: FixKaroLocationStatus.loading,
        source: FixKaroLocationSource.gps,
        message: tr('home.detecting_your_current_location'),
      );
    });

    final detected = await widget.locationService.detectCurrentLocation();

    if (!mounted) return;

    final updated = detected.copyWith(source: FixKaroLocationSource.gps);

    setState(() {
      _isDetectingGps = false;
      _gpsState = updated;
    });

    if (updated.status == FixKaroLocationStatus.ready) {
      Navigator.of(context).pop(updated);
    }
  }

  /// Only a clear "no" from the server stops the PIN; offline browsing still works.
  Future<bool> _isOutsideServiceArea(String pincode) async {
    try {
      final area = await const HomeRepository().checkServiceArea(pincode);
      return area['isServiceable'] == false;
    } catch (e) {
      return e is ApiException && e.statusCode == 404;
    }
  }

  Future<void> _applyPinLocation() async {
    if (_pinResult.status == PinCodeStatus.success && _pinResult.city != null) {
      // A second tap while the server is asked must not close two screens
      if (_checkingArea) return;
      _checkingArea = true;
      final asked = _pinResult.pincode!;
      final outside = await _isOutsideServiceArea(asked);
      _checkingArea = false;
      // The sheet may have been closed, or another PIN typed, while we waited
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true) || _pinResult.pincode != asked) return;
      if (outside) {
        // Said inside the sheet: a SnackBar would sit hidden behind it
        setState(() => _unservedPin = asked);
        return;
      }
      final state = FixKaroLocationState(
        label:
            tr('home.fmt_selectedlocalityname_city', {'_selectedLocalityName': _selectedLocalityName ?? _pinResult.city, 'city': _pinResult.city}),
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.pinCode,
        cityName: _pinResult.city,
        stateName: _pinResult.state,
        localityName: _selectedLocalityName,
        pincode: _pinResult.pincode,
        message: tr('home.location_set_via_pin', {'pincode': _pinResult.pincode}),
      );
      Navigator.of(context).pop(state);
    }
  }

  void _selectCity(String city) {
    final state = FixKaroLocationState(
      label: city,
      status: FixKaroLocationStatus.ready,
      source: FixKaroLocationSource.manualCity,
      cityName: city,
      message: tr('home.location_set_to', {'city': city}),
    );
    Navigator.of(context).pop(state);
  }

  @override
  Widget build(BuildContext context) {
    final viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(
        left: FixKaroDesignSystem.spacingMd,
        right: FixKaroDesignSystem.spacingMd,
        top: FixKaroDesignSystem.spacingMd,
        bottom: viewInsetsBottom + FixKaroDesignSystem.spacingLg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  tr('home.choose_your_location'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tr('home.enter_pin_code_use_current'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: FixKaroDesignSystem.spacingMd),
            Row(
              children: [
                Expanded(
                  child: _SegmentTab(
                    label: tr('home.pin_code'),
                    icon: Icons.pin_drop_rounded,
                    isSelected: _selectedTab == 0,
                    onTap: () => setState(() => _selectedTab = 0),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _SegmentTab(
                    label: tr('home.gps_location'),
                    icon: Icons.my_location_rounded,
                    isSelected: _selectedTab == 1,
                    onTap: () => setState(() => _selectedTab = 1),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _SegmentTab(
                    label: tr('home.cities'),
                    icon: Icons.location_city_rounded,
                    isSelected: _selectedTab == 2,
                    onTap: () => setState(() => _selectedTab = 2),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _SegmentTab(
                    label: tr('home.saved'),
                    icon: Icons.home_work_rounded,
                    isSelected: _selectedTab == 3,
                    onTap: () => setState(() => _selectedTab = 3),
                  ),
                ),
              ],
            ),
            const SizedBox(height: FixKaroDesignSystem.spacingLg),

            if (_selectedTab == 0) ...[
              Semantics(
                label: tr('home.indian_pin_code_input'),
                child: TextField(
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  onChanged: (value) => _performPinLookup(value),
                  decoration: InputDecoration(
                    labelText: tr('home.enter_6_digit_indian_pin'),
                    hintText: tr('home.e_g_600001_chennai_110001'),
                    prefixIcon: const Icon(
                      Icons.tag_rounded,
                      color: FixKaroTheme.softFawn,
                    ),
                    suffixIcon: _isLoadingPin
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton(
                            icon: const Icon(Icons.arrow_forward_rounded),
                            onPressed: _performPinLookup,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_pinResult.status == PinCodeStatus.success) ...[
                FixKaroSectionCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: FixKaroDesignSystem.successGreen,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr('home.location_resolved', {'city': _pinResult.city, 'state': _pinResult.state}),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: FixKaroDesignSystem.successGreen,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      if (_pinResult.localities.length > 1) ...[
                        const SizedBox(height: 12),
                        Text(
                          tr('home.select_locality_post_office'),
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedLocalityName,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: _pinResult.localities.map((loc) {
                            return DropdownMenuItem<String>(
                              value: loc.name,
                              child: Text(
                                loc.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedLocalityName = val);
                            }
                          },
                        ),
                      ],
                      if (_unservedPin == _pinResult.pincode) ...[
                        const SizedBox(height: 8),
                        Text(
                          tr('area.pin_not_served', {'pincode': _unservedPin}),
                          key: const Key('pin_not_served'),
                          style: const TextStyle(color: FixKaroDesignSystem.errorRose),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _applyPinLocation,
                          icon: const Icon(Icons.location_on_rounded),
                          label: Text(tr('home.confirm_location', {'city': _pinResult.city})),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (_pinResult.errorMessage != null &&
                  _pinResult.status != PinCodeStatus.loading) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(
                      FixKaroDesignSystem.radiusMd,
                    ),
                    border: Border.all(
                      color: FixKaroDesignSystem.errorRose.withValues(
                        alpha: 0.3,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: FixKaroDesignSystem.errorRose,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _pinResult.errorMessage!,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: FixKaroDesignSystem.errorRose),
                        ),
                      ),
                      TextButton(
                        onPressed: _performPinLookup,
                        child: Text(tr('home.retry')),
                      ),
                    ],
                  ),
                ),
              ],
            ],

            if (_selectedTab == 1) ...[
              FixKaroSectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.gps_fixed_rounded,
                        color: FixKaroTheme.softFawn,
                        size: 28,
                      ),
                      title: Text(tr('home.use_current_location')),
                      subtitle: Text(
                        tr('home.automatically_detect_city_using_device'),
                      ),
                      trailing: _isDetectingGps
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : null,
                      onTap: _isDetectingGps ? null : _detectGpsLocation,
                    ),
                    if (_gpsState != null && _gpsState!.message != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _gpsState!.message!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),
            ],

            if (_selectedTab == 2) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _popularCities.map((city) {
                  return ActionChip(
                    avatar: const Icon(
                      Icons.location_city_rounded,
                      size: 16,
                      color: FixKaroTheme.softFawn,
                    ),
                    label: Text(city),
                    onPressed: () => _selectCity(city),
                  );
                }).toList(),
              ),
            ],

            if (_selectedTab == 3) ...[
              Builder(
                builder: (context) {
                  final addresses = BookingRepository.instance.getAddresses();
                  if (addresses.isEmpty) {
                    return FixKaroEmptyState(
                      title: tr('home.no_saved_addresses'),
                      description: tr('home.add_address_hint'),
                    );
                  }
                  return Column(
                    children: addresses.map((addr) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: FixKaroSectionCard(
                          padding: const EdgeInsets.all(12),
                          child: InkWell(
                            onTap: () {
                              final state = FixKaroLocationState(
                                label: tr('home.fmt_title_city', {'title': addr.title, 'city': addr.city}),
                                status: FixKaroLocationStatus.ready,
                                source: FixKaroLocationSource.savedAddress,
                                cityName: addr.city,
                                stateName: addr.state,
                                localityName: addr.area,
                                pincode: addr.pincode,
                                message: tr('home.location_set_to_2', {'title': addr.title}),
                              );
                              Navigator.of(context).pop(state);
                            },
                            child: Row(
                              children: [
                                Icon(
                                  addr.title.toLowerCase().contains('home')
                                      ? Icons.home_rounded
                                      : Icons.work_rounded,
                                  color: FixKaroTheme.softFawn,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        addr.title,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.labelLarge,
                                      ),
                                      Text(
                                        addr.fullAddress,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodyMedium,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? FixKaroDesignSystem.heroSurface
              : FixKaroDesignSystem.cardSurface,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
          border: Border.all(
            color: isSelected
                ? FixKaroTheme.softFawn
                : FixKaroDesignSystem.cardBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected
                  ? FixKaroTheme.carbonBlack
                  : FixKaroTheme.mutedText,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: FixKaroTheme.carbonBlack,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceTile extends StatefulWidget {
  const _ServiceTile({required this.service});

  final PopularService service;

  @override
  State<_ServiceTile> createState() => _ServiceTileState();
}

class _ServiceTileState extends State<_ServiceTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final assetPath = FixKaroServiceImage.resolveServiceAssetPath(
      service.id,
      serviceName: service.name,
      categoryId: service.categoryId,
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hovered ? -4 : 0, 0),
        decoration: BoxDecoration(
          color: _hovered ? Colors.white : FixKaroDesignSystem.cardSurface,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          border: Border.all(
            color: _hovered
                ? FixKaroDesignSystem.brandOrange.withValues(alpha: 0.35)
                : FixKaroDesignSystem.cardBorder,
            width: _hovered ? 1.5 : 1.0,
          ),
          boxShadow: _hovered
              ? FixKaroDesignSystem.dimensionalShadow(depth: 1.4)
              : FixKaroDesignSystem.dimensionalShadow(depth: 0.6),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 3D Illustration banner ──────────────────────────────────
              Stack(
                children: [
                  Container(
                    height: 130,
                    width: double.infinity,
                    color: const Color(0xFFFAF6EE),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Image.asset(
                      assetPath,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Container(
                        color: FixKaroDesignSystem.heroSurface,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.home_repair_service_rounded,
                          size: 40,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ),
                  // Rating badge (top-left)
                  if (service.rating > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded,
                                color: FixKaroDesignSystem.warningAmber,
                                size: 12),
                            const SizedBox(width: 3),
                            Text(
                              service.rating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Save button (top-right)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: ValueListenableBuilder<Set<String>>(
                      valueListenable: SavedServicesRepository
                          .instance.savedServiceIdsNotifier,
                      builder: (context, savedIds, _) {
                        final isSaved = savedIds.contains(service.id);
                        return Material(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              SavedServicesRepository.instance
                                  .toggleSave(service);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    isSaved
                                        ? tr('home.removed_saved', {'name': service.name})
                                        : '${service.name} saved!',
                                  ),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                isSaved
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: isSaved
                                    ? FixKaroDesignSystem.errorRose
                                    : Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              // ── Content ───────────────────────────────────────────────
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Name
                      Text(
                        service.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: FixKaroDesignSystem.brandNavy,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              service.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
            const Spacer(),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('home.starting_from'),
                        style: TextStyle(
                          fontSize: 10,
                          color: Color(0xFF94A3B8),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        service.price,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: FixKaroDesignSystem.brandNavy,
                          letterSpacing: -0.3,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 11,
                        color: Color(0xFF64748B),
                      ),
                      const SizedBox(width: 3),
                      Flexible(child: Text(
                        service.duration,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      )),
                    ],
                  ),
                )),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      final added = CartRepository.instance.addToCart(service);
                      if (added) {
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(tr('home.added_to_cart', {'service': service.name})),
                              duration: const Duration(seconds: 2),
                              action: SnackBarAction(
                                label: tr('home.view_cart'),
                                textColor: FixKaroTheme.softFawn,
                                onPressed: () {
                                  ScaffoldMessenger.of(
                                    context,
                                  ).hideCurrentSnackBar();
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const CartScreen(),
                                    ),
                                  );
                                },
                              ),
                            ),
                          );
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      side: BorderSide(
                        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.add_shopping_cart_rounded, size: 15),
                    label: Text(
                      FixKaroLocalization.tr('add'),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ServiceDetailsScreen(service: service),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroDesignSystem.brandOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      FixKaroLocalization.tr('book_now'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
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
      ),
    );
  }
}

class _ValuePoint extends StatelessWidget {
  const _ValuePoint({
    required this.icon,
    required this.title,
    required this.text,
    this.tag,
  });

  final IconData icon;
  final String title;
  final String text;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: FixKaroTheme.carbonBlack, size: 18),
              ),
              if (tag != null)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: FixKaroTheme.softFawn.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      tag!,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: FixKaroTheme.carbonBlack,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: FixKaroTheme.carbonBlack,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: FixKaroTheme.mutedText,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
