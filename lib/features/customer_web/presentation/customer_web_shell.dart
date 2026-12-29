import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_cash_due_view.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/auth_repository.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../core/widgets/fixkaro_logo.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../../features/profile/data/profile_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../../../core/services/storage_service.dart';
import 'views/customer_web_auth_modal.dart';
import '../../../../features/booking/data/booking_repository.dart';
import 'views/customer_web_booking_view.dart' deferred as booking_view;
import 'views/customer_web_cart_modal.dart' deferred as cart_modal;
import '../../cart/domain/cart_item.dart';
import 'views/customer_web_saved_services_modal.dart';
import 'views/customer_web_offers_modal.dart';
import 'views/customer_web_catalog_view.dart';
import 'views/customer_web_chat_view.dart' deferred as chat_view;
import 'views/customer_web_home_view.dart';
import 'views/customer_web_location_modal.dart';
import 'views/customer_web_my_bookings_view.dart' deferred as my_bookings_view;
import 'views/customer_web_payment_view.dart' deferred as payment_view;
import 'views/customer_web_profile_view.dart' deferred as profile_view;
import 'views/customer_web_rating_view.dart' deferred as rating_view;
import 'views/customer_web_tracking_view.dart' deferred as tracking_view;
import 'widgets/customer_web_bottom_nav.dart';
import 'widgets/customer_web_navbar.dart';
import 'widgets/customer_web_responsive_container.dart';
import 'widgets/deferred_view.dart';
import '../../../core/services/localization_service.dart';

class CustomerWebShell extends StatefulWidget {
  final String? initialPath;

  const CustomerWebShell({
    super.key,
    this.initialPath,
  });

  static int indexForPath(String? path) {
    if (path == null || path.isEmpty || path == '/') return 0;
    final clean = path.toLowerCase().replaceAll('#', '').trim();
    if (clean.startsWith('/services') || clean.startsWith('/catalog')) return 1;
    if (clean.startsWith('/bookings') || clean.startsWith('/my-bookings')) return 2;
    if (clean.startsWith('/tracking') || clean.startsWith('/live-tracking')) return 3;
    if (clean.startsWith('/chat')) return 4;
    if (clean.startsWith('/profile') || clean.startsWith('/account')) return 5;
    return -1;
  }

  static String pathForIndex(int index) {
    switch (index) {
      case 1:
        return '/services';
      case 2:
        return '/bookings';
      case 3:
        return '/tracking';
      case 4:
        return '/chat';
      case 5:
        return '/profile';
      case -1:
        return '/404';
      case 0:
      default:
        return '/';
    }
  }

  @override
  State<CustomerWebShell> createState() => _CustomerWebShellState();
}

class _CustomerWebShellState extends State<CustomerWebShell> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  int _selectedNavIndex = 0;
  int? _pendingNavIndex;
  String? _selectedCategoryForCatalog;

  // Active sub-views
  PopularService? _bookingService;
  List<CartItem>? _bookingCartItems;
  BookingModel? _activeTrackingBooking;
  BookingModel? _activeChatBooking;
  BookingModel? _activePaymentBooking;
  BookingModel? _activeRatingBooking;

  Timer? _prefetchTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    CustomerWebLocationNotifier.instance.restore();
    _restoreSessionAndRoute();
    AuthRepository.instance.currentUserNotifier.addListener(_onAuthUserChanged);
    ProfileRepository.instance.isLoggedInNotifier.addListener(_onLoginStateChanged);
    // Fetch the other screens' code once the first screen is up, so opening them is instant
    _prefetchTimer = Timer(const Duration(seconds: 4), () => DeferredView.prefetch([
          my_bookings_view.loadLibrary,
          booking_view.loadLibrary,
          tracking_view.loadLibrary,
          profile_view.loadLibrary,
          chat_view.loadLibrary,
          payment_view.loadLibrary,
          rating_view.loadLibrary,
          cart_modal.loadLibrary,
        ]));
  }

  @override
  void didUpdateWidget(CustomerWebShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialPath != widget.initialPath && widget.initialPath != null) {
      _restoreSessionAndRoute();
    }
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final uri = routeInformation.uri;
    final path = uri.fragment.isNotEmpty ? uri.fragment : uri.path;
    _handleExternalPath(path);
    return true;
  }

  @override
  Future<bool> didPopRoute() async {
    if (_bookingService != null) {
      setState(() {
        _bookingService = null;
        _bookingCartItems = null;
      });
      return true;
    }
    if (_activePaymentBooking != null) {
      setState(() {
        _activePaymentBooking = null;
        _selectedNavIndex = 2;
      });
      return true;
    }
    if (_activeRatingBooking != null) {
      setState(() {
        _activeRatingBooking = null;
        _selectedNavIndex = 2;
      });
      return true;
    }
    if (_selectedNavIndex != 0) {
      _navigateToTab(0);
      return true;
    }
    return false;
  }

  void _handleExternalPath(String? path) {
    if (path == null || path.isEmpty) return;
    final targetIndex = CustomerWebShell.indexForPath(path);
    final isAuthenticated = ProfileRepository.instance.isLoggedInNotifier.value ||
        (AuthRepository.instance.isAuthenticated && AuthRepository.instance.currentUserNotifier.value?.role == 'CUSTOMER') ||
        (AuthRepository.instance.currentUserNotifier.value != null && AuthRepository.instance.currentUserNotifier.value?.role == 'CUSTOMER');

    if (targetIndex >= 2 && !isAuthenticated) {
      _pendingNavIndex = targetIndex;
      _navigateToTab(0);
      return;
    }

    if (mounted) {
      setState(() {
        _selectedNavIndex = targetIndex;
        _bookingService = null;
        _bookingCartItems = null;
        _activeTrackingBooking = null;
        _activeChatBooking = null;
        _activePaymentBooking = null;
        _activeRatingBooking = null;
      });
      FixKaroStorageService.instance.setString(
        FixKaroStorageService.keyCustomerWebActiveRoute,
        CustomerWebShell.pathForIndex(targetIndex),
      );
    }
  }

  void _restoreSessionAndRoute() {
    // 1. Session restoration
    final user = AuthRepository.instance.currentUserNotifier.value;
    final hasAuthRole = user != null && user.role == 'CUSTOMER';
    if (AuthRepository.instance.isAuthenticated || hasAuthRole) {
      if (hasAuthRole) {
        if (!ProfileRepository.instance.isLoggedInNotifier.value) {
          ProfileRepository.instance.onLoginSuccess(user.phone);
        }
      } else if (user != null && user.role != 'CUSTOMER') {
        AuthRepository.instance.logout();
      }
    }

    // 2. Route restoration / deep-link
    final storedRoute = FixKaroStorageService.instance.getString(FixKaroStorageService.keyCustomerWebActiveRoute);
    String? resolvedPath = widget.initialPath;

    if (resolvedPath == null && kIsWeb) {
      final fragment = Uri.base.fragment;
      final path = Uri.base.path;
      if (fragment.isNotEmpty && fragment != '/') {
        resolvedPath = fragment;
      } else if (path.isNotEmpty && path != '/') {
        resolvedPath = path;
      }
    }

    resolvedPath ??= storedRoute;

    final targetIndex = CustomerWebShell.indexForPath(resolvedPath);
    final isAuthenticated = ProfileRepository.instance.isLoggedInNotifier.value ||
        (AuthRepository.instance.isAuthenticated && AuthRepository.instance.currentUserNotifier.value?.role == 'CUSTOMER') ||
        (AuthRepository.instance.currentUserNotifier.value != null && AuthRepository.instance.currentUserNotifier.value?.role == 'CUSTOMER');

    if (targetIndex >= 2 && !isAuthenticated) {
      _pendingNavIndex = targetIndex;
    }
    final newIndex = (targetIndex >= 2 && !isAuthenticated) ? 0 : targetIndex;

    if (mounted) {
      setState(() {
        _selectedNavIndex = newIndex;
        _bookingService = null;
        _activeTrackingBooking = null;
        _activeChatBooking = null;
        _activePaymentBooking = null;
        _activeRatingBooking = null;
      });
    } else {
      _selectedNavIndex = newIndex;
    }
  }

  @override
  void dispose() {
    _prefetchTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    AuthRepository.instance.currentUserNotifier.removeListener(_onAuthUserChanged);
    ProfileRepository.instance.isLoggedInNotifier.removeListener(_onLoginStateChanged);
    super.dispose();
  }

  void _onAuthUserChanged() {
    final user = AuthRepository.instance.currentUserNotifier.value;
    if (user != null && user.role != 'CUSTOMER') {
      AuthRepository.instance.logout();
      ProfileRepository.instance.isLoggedInNotifier.value = false;
      _navigateToTab(0);
    }
  }

  void _onLoginStateChanged() {
    if (ProfileRepository.instance.isLoggedInNotifier.value) {
      if (_pendingNavIndex != null) {
        final pending = _pendingNavIndex!;
        _pendingNavIndex = null;
        _navigateToTab(pending);
        return;
      }
    } else {
      if (_selectedNavIndex >= 2 ||
          _activeTrackingBooking != null ||
          _activeChatBooking != null ||
          _activePaymentBooking != null ||
          _activeRatingBooking != null) {
        FixKaroStorageService.instance.remove(FixKaroStorageService.keyCustomerWebActiveRoute);
        _navigateToTab(0);
      }
    }
  }

  void _updatePageTitle(int index) {
    String title;
    switch (index) {
      case 1:
        title = tr('web.shell.fixkaro_all_services_repairs');
        break;
      case 2:
        title = tr('web.shell.fixkaro_my_bookings');
        break;
      case 3:
        title = tr('web.shell.fixkaro_live_tracking');
        break;
      case 4:
        title = tr('web.shell.fixkaro_support_chat');
        break;
      case 5:
        title = tr('web.shell.fixkaro_profile_settings');
        break;
      case -1:
        title = tr('web.shell.fixkaro_404_page_not_found');
        break;
      case 0:
      default:
        title = tr('web.shell.fixkaro_home_services_at_your');
        break;
    }
    SystemChrome.setApplicationSwitcherDescription(
      ApplicationSwitcherDescription(label: title),
    );
  }

  void _navigateToTab(int index) async {
    if (index >= 2 && !ProfileRepository.instance.isLoggedInNotifier.value) {
      _pendingNavIndex = index;
      final loggedIn = await CustomerWebAuthModal.show(context);
      if (loggedIn != true) return;
    }

    if (!mounted) return;
    final path = CustomerWebShell.pathForIndex(index);
    FixKaroStorageService.instance.setString(FixKaroStorageService.keyCustomerWebActiveRoute, path);

    if (kIsWeb) {
      try {
        SystemNavigator.routeInformationUpdated(uri: Uri.parse(path));
      } catch (_) {}
    }

    _updatePageTitle(index);

    setState(() {
      _selectedNavIndex = index;
      _bookingService = null;
      _bookingCartItems = null;
      _activeTrackingBooking = null;
      _activeChatBooking = null;
      _activePaymentBooking = null;
      _activeRatingBooking = null;
    });
  }

  void _startBooking(PopularService service, [List<CartItem>? cartItems]) {
    setState(() {
      _bookingService = service;
      _bookingCartItems = cartItems;
    });
  }

  void _startTracking(BookingModel booking) {
    setState(() {
      _activeTrackingBooking = booking;
      _selectedNavIndex = 3;
    });
  }

  void _startChat(BookingModel booking) {
    setState(() {
      _activeChatBooking = booking;
      _selectedNavIndex = 4;
    });
  }

  void _startPayment(BookingModel booking) {
    // Always use the freshest copy from the notifier so price/status is current
    final fresh = BookingRepository.instance.bookingsNotifier.value
        .firstWhere((b) => b.id == booking.id, orElse: () => booking);
    setState(() {
      _activePaymentBooking = fresh;
    });
  }

  void _startRating(BookingModel booking) {
    setState(() {
      _activeRatingBooking = booking;
    });
  }

  void _openBookingById(String bookingId) {
    final list = BookingRepository.instance.bookingsNotifier.value;
    final match = list.where((b) => b.id == bookingId).toList();
    if (match.isNotEmpty) {
      final b = match.first;
      final status = b.statusEnum;
      if (status == BookingStatus.serviceCompleted && b.paymentStatus != 'Paid Online') {
        _startPayment(b);
      } else if (!status.isTerminal) {
        _startTracking(b);
      } else {
        _navigateToTab(2);
      }
    } else {
      _navigateToTab(2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);

    Widget body;

    if (_bookingService != null) {
      body = DeferredView(load: booking_view.loadLibrary, builder: (_) => booking_view.CustomerWebBookingView(
        service: _bookingService!,
        cartItems: _bookingCartItems,
        onCancel: () => setState(() {
          _bookingService = null;
          _bookingCartItems = null;
        }),
        onBookingConfirmed: (booking) {
          setState(() {
            _bookingService = null;
            _bookingCartItems = null;
            _selectedNavIndex = 2;
          });
        },
        onTrackBooking: (booking) {
          setState(() {
            _bookingService = null;
            _bookingCartItems = null;
            _activeTrackingBooking = booking;
            _selectedNavIndex = 3;
          });
        },
      ));
    } else if (_activePaymentBooking != null) {
      body = DeferredView(load: payment_view.loadLibrary, builder: (_) => !FeatureFlagService.instance.offerOnlinePayment && !_activePaymentBooking!.isPaymentSettled
          // Online payments are off: say how to pay instead of offering a gateway
          ? CustomerWebCashDueView(
              booking: _activePaymentBooking!,
              onBack: () => setState(() {
                _activePaymentBooking = null;
                _selectedNavIndex = 2;
              }),
            )
          : payment_view.CustomerWebPaymentView(
        booking: _activePaymentBooking!,
        onBack: () => setState(() {
          _activePaymentBooking = null;
          _selectedNavIndex = 2;
        }),
        onPaymentSuccess: () {
          // Payment succeeded; stay on receipt screen until user clicks Back
        },
      ));
    } else if (_activeRatingBooking != null) {
      body = DeferredView(load: rating_view.loadLibrary, builder: (_) => rating_view.CustomerWebRatingView(
        booking: _activeRatingBooking!,
        onBack: () => setState(() {
          _activeRatingBooking = null;
          _selectedNavIndex = 2;
        }),
        onSubmitted: () => setState(() {
          _activeRatingBooking = null;
          _selectedNavIndex = 2;
        }),
      ));
    } else {
      switch (_selectedNavIndex) {
        case 0:
          body = CustomerWebHomeView(
            onCategorySelected: (cat) {
              setState(() {
                _selectedCategoryForCatalog = cat;
                _selectedNavIndex = 1;
              });
            },
            onServiceSelected: _startBooking,
            onBrowseAll: () => _navigateToTab(1),
          );
          break;
        case 1:
          body = CustomerWebCatalogView(
            initialCategory: _selectedCategoryForCatalog,
            onBookService: _startBooking,
          );
          break;
        case 2:
          body = DeferredView(load: my_bookings_view.loadLibrary, builder: (_) => my_bookings_view.CustomerWebMyBookingsView(
            onTrackBooking: _startTracking,
            onChatBooking: _startChat,
            onPayBooking: _startPayment,
            onRateBooking: _startRating,
            onRebook: _startBooking,
            onBrowseServices: () => _navigateToTab(1),
          ));
          break;
        case 3:
          body = DeferredView(load: tracking_view.loadLibrary, builder: (_) => tracking_view.CustomerWebTrackingView(
            initialBooking: _activeTrackingBooking,
            onOpenChat: _startChat,
            onBackToBookings: () => _navigateToTab(2),
          ));
          break;
        case 4:
          body = DeferredView(load: chat_view.loadLibrary, builder: (_) => chat_view.CustomerWebChatView(
            booking: _activeChatBooking,
            onBack: () => _navigateToTab(2),
          ));
          break;
        case 5:
          body = DeferredView(load: profile_view.loadLibrary, builder: (_) => profile_view.CustomerWebProfileView(
            onLoggedOut: () => _navigateToTab(0),
            onBookService: _startBooking,
          ));
          break;
        case -1:
        default:
          body = _CustomerWeb404View(
            onGoHome: () => _navigateToTab(0),
          );
      }
    }

    return PopScope(
      canPop: _selectedNavIndex == 0 &&
          _bookingService == null &&
          _activeTrackingBooking == null &&
          _activeChatBooking == null &&
          _activePaymentBooking == null &&
          _activeRatingBooking == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        didPopRoute();
      },
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: FixKaroDesignSystem.ivoryMist,
        drawer: isMobile ? _buildMobileDrawer(context) : null,
        body: SafeArea(
          top: true,
          bottom: !isMobile,
          child: Column(
            children: [
              CustomerWebNavbar(
                selectedIndex: _selectedNavIndex,
                onItemSelected: (idx) {
                  if (_scaffoldKey.currentState?.isDrawerOpen == true) {
                    Navigator.of(context).pop();
                  }
                  _navigateToTab(idx);
                },
                onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
                onOpenCart: () async {
                  await cart_modal.loadLibrary();
                  if (!context.mounted) return;
                  cart_modal.CustomerWebCartModal.show(
                    context,
                    onProceedToBooking: _startBooking,
                  );
                },
                onOpenBooking: _openBookingById,
                onBookService: _startBooking,
              ),
              Expanded(child: body),
            ],
          ),
        ),
        bottomNavigationBar: isMobile
            ? CustomerWebBottomNav(
                selectedIndex: _selectedNavIndex,
                onItemSelected: _navigateToTab,
              )
            : null,
      ),
    );
  }

  Widget _buildMobileDrawer(BuildContext context) {
    return Drawer(
      backgroundColor: FixKaroDesignSystem.cardSurface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  const FixKaroLogo.horizontal(height: 28),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Text(
                      'WEB',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: FixKaroTheme.carbonBlack,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: FixKaroDesignSystem.cardBorder, height: 1),
            _buildDrawerTile(Icons.home_filled, tr('home'), 0),
            _buildDrawerTile(Icons.grid_view_rounded, tr('web.shell.service_catalog'), 1),
            _buildDrawerTile(Icons.receipt_long_rounded, tr('web.shell.my_bookings'), 2),
            _buildDrawerTile(Icons.chat_bubble_outline, tr('web.shell.customer_chat'), 4),
            _buildDrawerTile(Icons.person_outline, tr('web.shell.profile_settings'), 5),
            ListTile(
              leading: const Icon(Icons.favorite_border_rounded, color: FixKaroTheme.mutedText),
              title: Text(tr('saved_services'), style: TextStyle(color: FixKaroTheme.carbonBlack)),
              onTap: () {
                Navigator.of(context).pop();
                CustomerWebSavedServicesModal.show(context, onBookService: _startBooking);
              },
            ),
            ListTile(
              leading: const Icon(Icons.local_offer_outlined, color: FixKaroTheme.mutedText),
              title: Text(tr('web.shell.offers_coupons'), style: TextStyle(color: FixKaroTheme.carbonBlack)),
              onTap: () {
                Navigator.of(context).pop();
                CustomerWebOffersModal.show(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerTile(IconData icon, String title, int index) {
    final isSelected = _selectedNavIndex == index;

    return ListTile(
      leading: Icon(
        icon,
        color: isSelected ? FixKaroTheme.softFawn : FixKaroTheme.mutedText,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isSelected ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSelected,
      selectedTileColor: FixKaroDesignSystem.heroSurface.withValues(alpha: 0.5),
      onTap: () {
        Navigator.of(context).pop();
        _navigateToTab(index);
      },
    );
  }
}

class _CustomerWeb404View extends StatelessWidget {
  const _CustomerWeb404View({required this.onGoHome});

  final VoidCallback onGoHome;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 72,
              color: FixKaroTheme.softFawn,
            ),
            const SizedBox(height: 16),
            Text(
              tr('web.shell.404_page_not_found'),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: FixKaroTheme.carbonBlack,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('web.shell.the_page_you_are_looking'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: FixKaroTheme.mutedText,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onGoHome,
              icon: const Icon(Icons.home_rounded, size: 18),
              label: Text(tr('web.shell.back_to_home')),
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.carbonBlack,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
