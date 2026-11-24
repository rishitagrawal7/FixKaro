import 'package:flutter/foundation.dart';
import '../network/api_client.dart';
import '../network/api_config.dart';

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

  Map<String, dynamic>? get currentConfig => configNotifier.value;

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
  Future<void> initialize({AppClientType clientType = AppClientType.customerApp, String currentVersion = '1.0.0'}) async {
    try {
      final url = '${ApiConfig.baseUrl}/api/v1/app-config/${clientType.target.toLowerCase()}';
      final res = await ApiClient().get(url);

      if (res is Map && res['data'] is Map && res['data']['config'] is Map) {
        final cfg = Map<String, dynamic>.from(res['data']['config'] as Map);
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
    final minVer = cfg['minAppVersion']?.toString() ?? '1.0.0';
    if (forceUpdate && _isVersionOlder(currentVersion, minVer)) {
      isForceUpdateRequiredNotifier.value = true;
    } else {
      isForceUpdateRequiredNotifier.value = false;
    }
  }

  bool _isVersionOlder(String current, String minimum) {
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
        'description': '20% discount on all services + 4 free visits + priority technician dispatch',
        'price': 1999.0,
        'durationMonths': 12,
        'discountPercentage': 20,
        'freeServicesCount': 4,
      },
    ];
  }
}
