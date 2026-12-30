import 'package:flutter/foundation.dart';
import '../network/api_client.dart';
import '../network/api_config.dart';
import '../config/app_version.dart';
import 'store_launcher.dart';

enum AppClientType {
  customerApp('CUSTOMER_APP'),
  customerWeb('CUSTOMER_WEB'),
  workerApp('WORKER_APP');

  final String target;
  const AppClientType(this.target);
}

class AppConfigService {
  AppConfigService._internal();
  static final AppConfigService instance = AppConfigService._internal();
  factory AppConfigService() => instance;

  final ValueNotifier<Map<String, dynamic>?> configNotifier = ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<bool> isForceUpdateRequiredNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isMaintenanceActiveNotifier = ValueNotifier<bool>(false);

  /// A newer version exists but the app is still usable: shows a dismissible banner.
  final ValueNotifier<bool> isUpdateAvailableNotifier = ValueNotifier<bool>(false);
  String _offeredVersion = '';
  String? _dismissedVersion;

  Map<String, dynamic>? get currentConfig => configNotifier.value;

  /// The APK download link published for this app; null hides the update buttons.
  Uri? get updateUrl => parseUpdateUrl(currentConfig?['storeUrl']) ?? parseUpdateUrl(currentConfig?['androidStoreUrl']);

  void dismissUpdateBanner() {
    _dismissedVersion = _offeredVersion;
    isUpdateAvailableNotifier.value = false;
  }

  // Safe offline defaults
  static const Map<String, dynamic> defaultCustomerConfig = {
    'minAppVersion': '1.0.0',
    'forceUpdate': false,
    'maintenanceMode': false,
    'maintenanceMessage': '',
    'support': {
      'phone': '',
      'whatsapp': '',
      'email': 'support@fixkaro.in',
    },
    'banners': [
      {
        'id': 'banner-welcome',
        'title': 'Welcome to FixKaro',
        'subtitle': 'Reliable Home Repairs at Your Doorstep',
        'imageUrl': 'https://images.unsplash.com/photo-1581578731548-c64695cc6952?auto=format&fit=crop&w=1200&q=80',
        'deepLink': '/services',
        'sortOrder': 1,
        'active': true,
        'areas': [],
      },
    ],
    'homeSections': [
      {'key': 'banners', 'title': 'Promotions', 'visible': true, 'order': 1, 'image': ''},
      {'key': 'categories', 'title': 'Top Categories', 'visible': true, 'order': 2, 'image': ''},
      {'key': 'trending', 'title': 'Trending Services', 'visible': true, 'order': 3, 'image': ''},
    ],
    'faqs': [
      {
        'question': 'How do I book a service?',
        'answer': 'Select a category, choose a service, and pick a time slot.',
        'category': 'BOOKINGS',
      },
      {
        'question': 'How do refunds work?',
        'answer': 'Refunds are processed to your original payment method within 3-5 days.',
        'category': 'PAYMENTS',
      },
    ],
    'staticPages': {
      'about': 'FixKaro connects homeowners with verified local home service professionals in Indore.',
      'terms': 'Terms and conditions for using FixKaro services.',
      'privacy': 'FixKaro privacy policy complying with DPDP regulations.',
      'refund': 'FixKaro 100% satisfaction guarantee and refund rules.',
    },
    'uiStrings': {
      'tagline': 'Home Services, Fixed Right',
      'searchPlaceholder': 'Search for plumber, electrician, cleaning...',
      'contactSupportText': 'Need help? Our customer support is available 8 AM to 10 PM daily.',
    },
    'featureToggles': {
      'expressDelivery': true,
      'cashOnDelivery': true,
      'instantRefunds': true,
    },
    'referral': {
      'title': 'Refer & Earn Rs 100',
      'description': 'Invite friends and earn rewards.',
    },
  };

  /// Initialize and fetch config on app launch
  Future<void> initialize({AppClientType clientType = AppClientType.customerApp, String currentVersion = kAppVersion, ApiClient? client}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/app-config/${clientType.target.toLowerCase()}';
      final res = await (client ?? ApiClient()).get(url);

      if (res is Map && res['config'] is Map) {
        final cfg = Map<String, dynamic>.from(res['config'] as Map);
        configNotifier.value = cfg;
        _evaluateGates(cfg, currentVersion);
        return;
      }
    } catch (e) {
      debugPrint('AppConfigService: offline or fetch failed, using safe fallback defaults: $e');
    }

    configNotifier.value = Map<String, dynamic>.from(defaultCustomerConfig);
    _evaluateGates(defaultCustomerConfig, currentVersion);
  }

  void _evaluateGates(Map<String, dynamic> cfg, String currentVersion) {
    // 1. Maintenance Mode
    final maintenance = cfg['maintenanceMode'] == true;
    isMaintenanceActiveNotifier.value = maintenance;

    // 2. Force Update
    final forceUpdate = cfg['forceUpdate'] == true;
    final minVer = cfg['minAppVersion']?.toString() ?? '';
    final belowMin = _isVersionOlder(currentVersion, minVer);
    // Block only when there is a download link: never lock anyone out without a way to update
    final block = forceUpdate && belowMin && updateUrl != null;
    isForceUpdateRequiredNotifier.value = block;

    // 3. Optional update: below the latest version, or below the minimum without a forced block
    final latestVer = cfg['latestAppVersion']?.toString() ?? '';
    final belowLatest = _isVersionOlder(currentVersion, latestVer);
    _offeredVersion = belowLatest ? latestVer : minVer;
    isUpdateAvailableNotifier.value =
        !block && (belowLatest || belowMin) && _dismissedVersion != _offeredVersion;
  }

  static final RegExp _versionPattern = RegExp(r'^\d+(\.\d+){0,2}$');

  bool _isVersionOlder(String current, String minimum) {
    // Anything that is not a plain version never blocks or nags (fail open)
    if (!_versionPattern.hasMatch(current) || !_versionPattern.hasMatch(minimum)) return false;
    try {
      final curParts = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
      final minParts = minimum.split('.').map((e) => int.tryParse(e) ?? 0).toList();
      for (int i = 0; i < 3; i++) {
        final c = i < curParts.length ? curParts[i] : 0;
        final m = i < minParts.length ? minParts[i] : 0;
        if (c < m) return true;
        if (c > m) return false;
      }
    } catch (_) {}
    return false;
  }

  // Getters for application components
  List<Map<String, dynamic>> get banners {
    final b = currentConfig?['banners'];
    if (b is List) {
      final list = b.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      list.sort((x, y) => ((x['order'] ?? 0) as num).compareTo((y['order'] ?? 0) as num));
      return list.where((item) => item['active'] != false && item['softDeleted'] != true).toList();
    }
    return [];
  }

  List<Map<String, dynamic>> get homeSections {
    final sections = currentConfig?['homeSections'];
    if (sections is List) {
      final list = sections.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      list.sort((a, b) => ((a['order'] ?? 0) as num).compareTo((b['order'] ?? 0) as num));
      return list.where((s) => s['visible'] != false).toList();
    }
    return [];
  }

  Map<String, dynamic> get supportContacts {
    final support = currentConfig?['support'];
    if (support is Map) {
      return Map<String, dynamic>.from(support);
    }
    return defaultCustomerConfig['support'] as Map<String, dynamic>;
  }

  List<Map<String, dynamic>> get faqs {
    final f = currentConfig?['faqs'];
    if (f is List) {
      return f.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return (defaultCustomerConfig['faqs'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Map<String, dynamic> get staticPages {
    final p = currentConfig?['staticPages'];
    if (p is Map) {
      return Map<String, dynamic>.from(p);
    }
    return defaultCustomerConfig['staticPages'] as Map<String, dynamic>;
  }

  Map<String, dynamic> get uiStrings {
    final s = currentConfig?['uiStrings'];
    if (s is Map) {
      return Map<String, dynamic>.from(s);
    }
    return defaultCustomerConfig['uiStrings'] as Map<String, dynamic>;
  }

  Map<String, dynamic> get referralInfo {
    final r = currentConfig?['referral'];
    if (r is Map) {
      return Map<String, dynamic>.from(r);
    }
    return defaultCustomerConfig['referral'] as Map<String, dynamic>;
  }

  bool isFeatureEnabled(String featureKey, {bool defaultValue = true}) {
    final toggles = currentConfig?['featureToggles'];
    if (toggles is Map && toggles.containsKey(featureKey)) {
      return toggles[featureKey] == true;
    }
    return defaultValue;
  }

  /// Starting price or fallback price from config
  String get fallbackServicePrice {
    return currentConfig?['pricing']?['startingServicePrice']?.toString() ?? '₹299';
  }

  /// Express surcharge amount in Rupees
  double get expressSurcharge {
    final v = currentConfig?['pricing']?['expressSurchargeRupees'];
    if (v is num) return v.toDouble();
    return 100.0;
  }

  /// AMC Membership Plans dynamically loaded from config
  List<Map<String, dynamic>> get amcPlans {
    final plans = currentConfig?['amcPlans'];
    if (plans is List && plans.isNotEmpty) {
      return plans.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [
      {
        'id': 'plan_silver_amc',
        'name': 'FixKaro Silver Shield AMC',
        'description': '10% discount on all service visits + 2 free inspection calls per year',
        'price': 999.0,
        'durationMonths': 12,
        'discountPercentage': 10,
        'freeServicesCount': 2,
      },
      {
        'id': 'plan_gold_amc',
        'name': 'FixKaro Gold Care AMC',
        'description': '20% discount on all services + 4 free visits + priority professional dispatch',
        'price': 1999.0,
        'durationMonths': 12,
        'discountPercentage': 20,
        'freeServicesCount': 4,
      },
    ];
  }

  // ── B16 Public App Bundle (Customer App, Customer Web, Worker App) ─────────
  final ValueNotifier<Map<String, dynamic>> bundleNotifier = ValueNotifier<Map<String, dynamic>>({});

  static const Map<String, dynamic> defaultCheckoutRules = {
    'enabledMethods': ['UPI', 'CARD', 'NETBANKING', 'WALLET', 'COD', 'PAY_AFTER_SERVICE'],
    'codMinPaise': 10000,
    'codMaxPaise': 500000,
    'advancePaymentPct': 0,
    'tipOptionsPaise': [2000, 5000, 10000],
    'maxPaymentRetries': 3,
    'feeLabels': {'visitingFee': 'Visiting Fee', 'expressFee': 'Express Fee', 'gst': 'GST (18%)'},
  };

  static const Map<String, dynamic> defaultBookingRules = {
    'leadTimeMinutes': 60,
    'sameDayCutoffHour': 18,
    'maxAdvanceDays': 14,
    'maxBookingsPerDay': 3,
    'minOrderPaise': 19900,
    'slotLengthMinutes': 60,
    'visibleSlotsCount': 8,
    'serviceabilityMessage': 'Serviceable in your area',
    'maxReschedules': 2,
  };

  static const Map<String, dynamic> defaultJobOfferRules = {
    'offerExpirySeconds': 45,
    'dispatchMode': 'SEQUENTIAL',
    'rejectionPenaltyPoints': 5,
    'minAcceptanceRatePct': 75,
    'maxConcurrentJobs': 2,
    'hardJobBonusPaise': 5000,
  };

  static const Map<String, dynamic> defaultWorkerSafetyRules = {
    'geofenceRadiusMeters': 200,
    'requireSelfieCheckIn': true,
    'blockMockLocation': true,
    'sosPhone': '', // never a made-up number: the SOS sheet uses the published support phone
    'liveLocationIntervalSec': 15,
    'lateThresholdMinutes': 15,
    'noShowThresholdMinutes': 30,
  };

  void applyBundleResponse(Map<String, dynamic> raw) {
    final data = raw['data'] is Map ? Map<String, dynamic>.from(raw['data'] as Map) : raw;
    bundleNotifier.value = data;
  }

  Future<void> loadAppBundle({
    AppClientType clientType = AppClientType.customerApp,
    String? userId,
    String appVersion = kAppVersion,
    String? area,
    String lang = 'en',
  }) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/public/app-bundle/${clientType.target.toLowerCase()}?appVersion=$appVersion&lang=$lang';
      if (userId != null) url += '&userId=$userId';
      if (area != null) url += '&area=$area';
      final res = await ApiClient().get(url);
      if (res is Map<String, dynamic>) {
        applyBundleResponse(res);
      }
    } catch (e) {
      debugPrint('AppConfigService: loadAppBundle fallback to offline defaults: $e');
    }
  }

  Future<void> trackAppEvent({
    required String eventName,
    AppClientType clientType = AppClientType.customerApp,
    String appVersion = kAppVersion,
    String? userId,
    Map<String, dynamic>? properties,
  }) async {
    try {
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/public/events', body: {
        'eventName': eventName,
        'appTarget': clientType.target,
        'appVersion': appVersion,
        if (userId != null) 'userId': userId,
        if (properties != null) 'properties': properties,
      });
    } catch (_) {}
  }

  Map<String, dynamic> _section(String key, Map<String, dynamic> fallback) {
    final secs = bundleNotifier.value['sections'];
    if (secs is Map && secs[key] is Map) {
      return Map<String, dynamic>.from(secs[key] as Map);
    }
    return Map<String, dynamic>.from(fallback);
  }

  Map<String, dynamic> get checkoutRules => _section('checkout_rules', defaultCheckoutRules);
  Map<String, dynamic> get bookingRules => _section('booking_rules', defaultBookingRules);
  Map<String, dynamic> get jobOfferRules => _section('job_offer_rules', defaultJobOfferRules);
  Map<String, dynamic> get workerSafetyRules => _section('safety_rules', defaultWorkerSafetyRules);

  bool isBundleFlagEnabled(String flagKey, {bool defaultValue = true}) {
    final flags = bundleNotifier.value['flags'];
    if (flags is Map && flags.containsKey(flagKey)) return flags[flagKey] == true;
    return defaultValue;
  }

  List<Map<String, dynamic>> get activeIncidentBanners {
    final list = bundleNotifier.value['incidents'];
    if (list is List) return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return [];
  }

  List<Map<String, dynamic>> get activeInAppMessages {
    final list = bundleNotifier.value['messages'];
    if (list is List) return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return [];
  }

  String localizedString(String key, String fallback) {
    final strings = bundleNotifier.value['strings'];
    if (strings is Map && strings[key] != null) return strings[key].toString();
    return fallback;
  }

  // B17 Extended Public Config Fetchers (with safe offline defaults)
  Future<List<Map<String, dynamic>>> fetchPublicPaymentRules({String appId = 'CUSTOMER_APP'}) async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/payment-rules/$appId');
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [Map<String, dynamic>.from(defaultCheckoutRules)];
  }

  Future<Map<String, dynamic>> fetchPublicBookingRules({String appId = 'CUSTOMER_APP'}) async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/booking-rules/$appId');
      if (res is Map && res.isNotEmpty) {
        return Map<String, dynamic>.from(res);
      }
    } catch (_) {}
    return Map<String, dynamic>.from(defaultBookingRules);
  }

  Future<Map<String, dynamic>> fetchPublicTrustDisplayRules() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/trust-display-rules');
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
    } catch (_) {}
    return {'show_photo': true, 'show_rating': true, 'show_job_count': true, 'show_badges': true, 'show_kyc_verified': true, 'min_rating_to_display': 3.0};
  }

  Future<Map<String, dynamic>> fetchPublicJobOfferConfig() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/job-offer-config');
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
    } catch (_) {}
    return Map<String, dynamic>.from(defaultJobOfferRules);
  }

  Future<Map<String, dynamic>> fetchPublicWorkerSafetyConfig() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/worker-safety-config');
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
    } catch (_) {}
    return Map<String, dynamic>.from(defaultWorkerSafetyRules);
  }

  Future<Map<String, dynamic>> fetchPublicWorkerContent() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/worker-content');
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
    } catch (_) {}
    return {'announcements': [], 'videos': [], 'sops': [], 'faqs': []};
  }

  Future<Map<String, dynamic>> fetchPublicDiscoveryControl() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/discovery-control');
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
    } catch (_) {}
    return {'popular_searches': ['AC Service', 'Plumber', 'Electrician'], 'trending_searches': []};
  }

  Future<Map<String, bool>> evaluatePublicFeatureFlags({String appId = 'CUSTOMER_APP', String? userId, String? appVersion, String? area, String? cohort}) async {
    try {
      final q = <String>[
        'appId=$appId',
        if (userId != null) 'userId=$userId',
        if (appVersion != null) 'appVersion=$appVersion',
        if (area != null) 'area=$area',
        if (cohort != null) 'cohort=$cohort',
      ].join('&');
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/feature-flags/evaluate?$q');
      if (res is Map) {
        return res.map((k, v) => MapEntry(k.toString(), v == true));
      }
    } catch (_) {}
    return {};
  }
}
