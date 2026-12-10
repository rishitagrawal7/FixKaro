import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

class ServiceCategory {
  const ServiceCategory({
    required this.id,
    required this.name,
    required this.icon,
    this.imageUrl,
    this.slug,
  });

  final String id;
  final String name;
  final String icon;
  final String? imageUrl;

  /// Slug from the backend (e.g. 'plumbing', 'electrical', 'ac').
  /// Preferred over UUID id for asset path resolution.
  final String? slug;

  /// Returns the asset image path using slug when available, falling back
  /// to id. This ensures category images resolve correctly whether the id
  /// is a short slug (offline fallback) or a UUID (live API response).
  String get assetImagePath {
    final key = (slug != null && slug!.isNotEmpty) ? slug! : id;
    return 'assets/categories/$key.jpg';
  }
}

class PopularService {
  const PopularService({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.rating,
    required this.duration,
    required this.categoryId,
    this.imageUrl,
    this.slug,
    this.categorySlug,
    this.keywords = const [],
    this.tags = const [],
    this.inclusions = const [],
    this.exclusions = const [],
    this.visitingPolicy,
    this.faqs = const [],
    this.reviews = const [],
  });

  final String id;
  final String name;
  final String description;
  final String price;
  final double rating;
  final String duration;
  final String categoryId;
  final String? imageUrl;

  /// Slug from the backend (e.g. 'tap-pipe'). Used for asset resolution
  /// so that UUID-based API responses still resolve to named asset files.
  final String? slug;

  /// Category slug (e.g. 'plumbing'). Used for category-based asset fallback.
  final String? categorySlug;

  /// Returns the asset image path using slug when available, then falls
  /// back to id. Handles both offline (slug id) and live API (UUID id) modes.
  String get assetImagePath {
    final key = (slug != null && slug!.isNotEmpty) ? slug! : id;
    return 'assets/services/$key.jpg';
  }

  final List<String> keywords;
  final List<String> tags;
  final List<String> inclusions;
  final List<String> exclusions;
  final String? visitingPolicy;
  final List<Map<String, dynamic>> faqs;
  final List<Map<String, dynamic>> reviews;

  PopularService copyWith({
    String? id,
    String? name,
    String? description,
    String? price,
    double? rating,
    String? duration,
    String? categoryId,
    String? slug,
    String? categorySlug,
    List<String>? keywords,
    List<String>? tags,
    List<String>? inclusions,
    List<String>? exclusions,
    String? visitingPolicy,
    List<Map<String, dynamic>>? faqs,
    List<Map<String, dynamic>>? reviews,
  }) {
    return PopularService(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      rating: rating ?? this.rating,
      duration: duration ?? this.duration,
      categoryId: categoryId ?? this.categoryId,
      slug: slug ?? this.slug,
      categorySlug: categorySlug ?? this.categorySlug,
      keywords: keywords ?? this.keywords,
      tags: tags ?? this.tags,
      inclusions: inclusions ?? this.inclusions,
      exclusions: exclusions ?? this.exclusions,
      visitingPolicy: visitingPolicy ?? this.visitingPolicy,
      faqs: faqs ?? this.faqs,
      reviews: reviews ?? this.reviews,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'price': price,
      'rating': rating,
      'duration': duration,
      'categoryId': categoryId,
      'slug': slug,
      'categorySlug': categorySlug,
      'keywords': keywords,
      'tags': tags,
      'inclusions': inclusions,
      'exclusions': exclusions,
      'visitingPolicy': visitingPolicy,
      'faqs': faqs,
      'reviews': reviews,
    };
  }

  factory PopularService.fromJson(Map<String, dynamic> json) {
    return PopularService(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      price: json['price'] as String? ?? '',
      rating: (json['rating'] as num?)?.toDouble() ?? 4.5,
      duration: json['duration'] as String? ?? '',
      categoryId: json['categoryId'] as String? ?? '',
      slug: json['slug'] as String?,
      categorySlug: json['categorySlug'] as String?,
      keywords: (json['keywords'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      tags: (json['tags'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      inclusions: (json['inclusions'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      exclusions: (json['exclusions'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      visitingPolicy: json['visitingPolicy'] as String?,
      faqs: (json['faqs'] as List<dynamic>?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      reviews: (json['reviews'] as List<dynamic>?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
    );
  }
}

class HomeRepository {
  const HomeRepository();

  static const List<ServiceCategory> _fallbackCategories = [
    ServiceCategory(id: 'plumbing', name: 'Plumbing', icon: '💧'),
    ServiceCategory(id: 'electrical', name: 'Electrical', icon: '⚡'),
    ServiceCategory(id: 'ac', name: 'AC & Appliances', icon: '❄️'),
    ServiceCategory(id: 'cleaning', name: 'Cleaning', icon: '🧹'),
    ServiceCategory(id: 'carpentry', name: 'Carpentry', icon: '🪵'),
    ServiceCategory(id: 'painting', name: 'Painting', icon: '🎨'),
    ServiceCategory(id: 'pest', name: 'Pest Control', icon: '🐜'),
    ServiceCategory(id: 'beauty', name: 'Beauty at Home', icon: '✨'),
    ServiceCategory(id: 'appliance', name: 'Appliance Repair', icon: '🛠️'),
    ServiceCategory(id: 'tutor', name: 'Home Tutor', icon: '📚'),
  ];

  static const List<PopularService> _fallbackServices = [
      // 1. PLUMBING (4)
      PopularService(
        id: 'tap-pipe',
        name: 'Tap & Pipe Repair',
        description: 'Leak fixes, tap replacement, and pipe sealing',
        price: 'Starting ₹299',
        rating: 4.8,
        duration: '45–60 min',
        categoryId: 'plumbing',
        keywords: ['plumber', 'plumbing', 'pipe', 'tap', 'leak', 'water', 'faucet', 'sink', 'drain', 'bathroom', 'toilet'],
        tags: ['Popular', 'Quick Repair'],
      ),
      PopularService(
        id: 'toilet-sanitary-fitting',
        name: 'Toilet & Sanitary Ware Fitting',
        description: 'Western toilet commode, flush cistern repair, washbasin install',
        price: 'Starting ₹349',
        rating: 4.7,
        duration: '60–90 min',
        categoryId: 'plumbing',
        keywords: ['toilet', 'commode', 'cistern', 'washbasin', 'flush', 'plumbing', 'jet spray'],
        tags: ['Sanitary', 'Expert Fix'],
      ),
      PopularService(
        id: 'water-tank-cleaning',
        name: 'Overhead Water Tank Cleaning',
        description: 'Multi-stage antibacterial cleaning & sediment slurry removal',
        price: 'Starting ₹799',
        rating: 4.9,
        duration: '90–120 min',
        categoryId: 'plumbing',
        keywords: ['tank', 'water tank', 'tank clean', 'overhead tank', 'sintex', 'slurry'],
        tags: ['Hygiene', 'Deep Clean'],
      ),
      PopularService(
        id: 'ro-water-purifier',
        name: 'RO Water Purifier Service & Filter',
        description: 'Filter membrane replacement, TDS check & complete sanitization',
        price: 'Starting ₹399',
        rating: 4.8,
        duration: '45–60 min',
        categoryId: 'plumbing',
        keywords: ['ro', 'water purifier', 'kent', 'aquaguard', 'pureit', 'tds', 'filter membrane'],
        tags: ['Clean Water', 'Genuine Spares'],
      ),

      // 2. ELECTRICAL (4)
      PopularService(
        id: 'fan-wiring',
        name: 'Fan & Wiring Care',
        description: 'Ceiling fan mounting, switchboard check & wiring repairs',
        price: 'Starting ₹349',
        rating: 4.7,
        duration: '30–45 min',
        categoryId: 'electrical',
        keywords: ['electrician', 'electrical', 'wiring', 'fan', 'switch', 'light', 'short circuit', 'mcb'],
        tags: ['Safety First', 'Certified'],
      ),
      PopularService(
        id: 'switchboard-socket-install',
        name: 'Switchboard & Socket Installation',
        description: 'Modular switch replacement, power socket installation for AC/Geyser',
        price: 'Starting ₹199',
        rating: 4.8,
        duration: '30–45 min',
        categoryId: 'electrical',
        keywords: ['switch', 'socket', 'switchboard', 'modular switch', 'power point', 'electrician'],
        tags: ['Quick Fix', 'Safety'],
      ),
      PopularService(
        id: 'mcb-fuse-box-repair',
        name: 'MCB & Distribution Board Repair',
        description: 'Main line tripping diagnostics, fuse replacement & MCB box fix',
        price: 'Starting ₹449',
        rating: 4.9,
        duration: '45–60 min',
        categoryId: 'electrical',
        keywords: ['mcb', 'fuse', 'tripping', 'distribution board', 'db box', 'short circuit'],
        tags: ['High Voltage', 'Master Pro'],
      ),
      PopularService(
        id: 'inverter-install-repair',
        name: 'Inverter & Battery Wiring',
        description: 'Home inverter setup, battery acid water top-up, wiring sync',
        price: 'Starting ₹499',
        rating: 4.8,
        duration: '60–75 min',
        categoryId: 'electrical',
        keywords: ['inverter', 'battery', 'luminous', 'microtek', 'power backup', 'electrical'],
        tags: ['Power Backup', 'Certified'],
      ),

      // 3. AC & COOLING (3)
      PopularService(
        id: 'ac-service',
        name: 'AC Service & Tune-up',
        description: 'High-pressure jet cleaning and performance optimization',
        price: 'Starting ₹499',
        rating: 4.9,
        duration: '60–90 min',
        categoryId: 'ac',
        keywords: ['ac', 'air conditioner', 'cooling', 'split ac', 'window ac', 'ac service', 'gas refill'],
        tags: ['Bestseller', 'Jet Cleaning'],
      ),
      PopularService(
        id: 'ac-gas-leak-refill',
        name: 'AC Gas Refill & Leak Fix',
        description: 'Fluorocarbon refrigerant gas top-up, pressure test & copper brazing',
        price: 'Starting ₹1499',
        rating: 4.8,
        duration: '60–90 min',
        categoryId: 'ac',
        keywords: ['ac gas', 'gas leak', 'cooling coil', 'freon', 'r32', 'r410', 'brazing'],
        tags: ['Cooling Guaranteed', 'Pressure Tested'],
      ),
      PopularService(
        id: 'ac-installation-uninstallation',
        name: 'AC Installation & Uninstallation',
        description: 'Mounting outdoor unit with heavy-duty brackets and piping',
        price: 'Starting ₹799',
        rating: 4.7,
        duration: '90–120 min',
        categoryId: 'ac',
        keywords: ['ac install', 'ac uninstall', 'ac fitting', 'split ac mounting', 'copper pipe'],
        tags: ['Heavy Duty', 'Precision'],
      ),

      // 4. CLEANING & HYGIENE (4)
      PopularService(
        id: 'deep-clean',
        name: 'Deep Home Cleaning',
        description: 'Full kitchen, bathroom, living area scrubbing & sanitization',
        price: 'Starting ₹599',
        rating: 4.8,
        duration: '90–120 min',
        categoryId: 'cleaning',
        keywords: ['cleaning', 'clean', 'deep clean', 'housekeeping', 'kitchen clean', 'bathroom clean'],
        tags: ['Eco-friendly', '2-Pro Team'],
      ),
      PopularService(
        id: 'bathroom-deep-scrubbing',
        name: 'Intensive Bathroom Cleaning',
        description: 'Tile descaling, hard water stain removal & sanitary disinfection',
        price: 'Starting ₹399',
        rating: 4.8,
        duration: '45–60 min',
        categoryId: 'cleaning',
        keywords: ['bathroom', 'washroom', 'tiles', 'hard water', 'stain removal', 'toilet cleaning'],
        tags: ['Sparkling', 'Antibacterial'],
      ),
      PopularService(
        id: 'kitchen-chimney-cleaning',
        name: 'Kitchen & Chimney Degreasing',
        description: 'Heavy grease scrub, chimney baffle filter cleaning & countertop polish',
        price: 'Starting ₹699',
        rating: 4.7,
        duration: '75–90 min',
        categoryId: 'cleaning',
        keywords: ['kitchen', 'chimney', 'degrease', 'oil stain', 'exhaust fan', 'countertop'],
        tags: ['Zero Grease', 'Deep Scrub'],
      ),
      PopularService(
        id: 'sofa-carpet-shampooing',
        name: 'Sofa & Carpet Shampooing',
        description: 'Wet extraction vacuuming, fabric stain removal & deodorization',
        price: 'Starting ₹499',
        rating: 4.9,
        duration: '60–90 min',
        categoryId: 'cleaning',
        keywords: ['sofa', 'carpet', 'shampoo', 'vacuum', 'fabric', 'stain', 'upholstery'],
        tags: ['Fabric Safe', 'Quick Dry'],
      ),

      // 5. CARPENTRY (3)
      PopularService(
        id: 'carpentry-fix',
        name: 'Wooden Furniture Repair',
        description: 'Door alignment, lock fitting, drawer & hinge repairs',
        price: 'Starting ₹399',
        rating: 4.7,
        duration: '45–75 min',
        categoryId: 'carpentry',
        keywords: ['carpenter', 'carpentry', 'wood', 'wooden', 'furniture', 'door', 'lock', 'hinge'],
        tags: ['Precision', 'Hardware Included'],
      ),
      PopularService(
        id: 'door-lock-fitting',
        name: 'Door Lock & Latch Fitting',
        description: 'Mortise lock installation, cylinder replacement & digital lock fitting',
        price: 'Starting ₹299',
        rating: 4.8,
        duration: '30–45 min',
        categoryId: 'carpentry',
        keywords: ['lock', 'godrej', 'mortise lock', 'handle', 'latch', 'door repair', 'carpenter'],
        tags: ['Secure', 'Same Day'],
      ),
      PopularService(
        id: 'shelf-curtain-mounting',
        name: 'Wall Shelf & Curtain Rod Mounting',
        description: 'Heavy-duty wall drilling, mirror hanging & TV unit assembly',
        price: 'Starting ₹249',
        rating: 4.8,
        duration: '30–60 min',
        categoryId: 'carpentry',
        keywords: ['shelf', 'curtain rod', 'drilling', 'mirror', 'tv mount', 'carpenter', 'wall hanging'],
        tags: ['Laser Levelled', 'No Mess'],
      ),

      // 6. PAINTING & WATERPROOFING (3)
      PopularService(
        id: 'home-painting',
        name: 'Wall Painting & Touch-up',
        description: 'Interior wall painting, patch repair & moisture waterproofing',
        price: 'Starting ₹799',
        rating: 4.6,
        duration: '120–180 min',
        categoryId: 'painting',
        keywords: ['painter', 'painting', 'paint', 'wall', 'texture', 'waterproofing', 'whitewash'],
        tags: ['Clean Finish', 'Asian Paints'],
      ),
      PopularService(
        id: 'waterproofing-dampness-cure',
        name: 'Waterproofing & Damp Cure',
        description: 'Chemical wall crack injection, dampness sealing & wall putty cure',
        price: 'Starting ₹999',
        rating: 4.8,
        duration: '120–150 min',
        categoryId: 'painting',
        keywords: ['waterproofing', 'damp', 'seepage', 'crack fill', 'dr fixit', 'moisture'],
        tags: ['Guaranteed Sealing', '3-Year Warranty'],
      ),
      PopularService(
        id: 'exterior-weatherproof-painting',
        name: 'Exterior Weatherproof Painting',
        description: 'UV & fungal resistant outdoor exterior coating with primer base',
        price: 'Starting ₹1499',
        rating: 4.7,
        duration: '180–240 min',
        categoryId: 'painting',
        keywords: ['exterior', 'weatherproof', 'apex', 'primer', 'fungal resistant', 'painting'],
        tags: ['Weatherproof', 'Durable'],
      ),

      // 7. PEST CONTROL (3)
      PopularService(
        id: 'pest-control',
        name: 'Full Home Pest Control',
        description: 'Odorless treatment for cockroaches, ants, termites & rodents',
        price: 'Starting ₹699',
        rating: 4.8,
        duration: '60–90 min',
        categoryId: 'pest',
        keywords: ['pest', 'pest control', 'termite', 'bugs', 'cockroach', 'ant', 'mosquito', 'rodent'],
        tags: ['Odorless', 'Safe for Kids'],
      ),
      PopularService(
        id: 'termite-drilling-treatment',
        name: 'Drill-and-Fill Termite Control',
        description: 'Subterranean termite chemical barrier injection along skirting walls',
        price: 'Starting ₹1299',
        rating: 4.9,
        duration: '90–150 min',
        categoryId: 'pest',
        keywords: ['termite', 'white ant', 'wood borer', 'drilling', 'chemical barrier', 'pest'],
        tags: ['5-Year Protection', 'Government Approved'],
      ),
      PopularService(
        id: 'cockroach-bedbug-eradication',
        name: 'Cockroach & Bed Bug Eradication',
        description: 'Herbal gel dotting inside kitchen cupboards & bed seam spraying',
        price: 'Starting ₹499',
        rating: 4.7,
        duration: '45–60 min',
        categoryId: 'pest',
        keywords: ['cockroach', 'bed bug', 'gel', 'herbal', 'kitchen pest', 'pest control'],
        tags: ['Non-toxic', 'Instant Relief'],
      ),

      // 8. BEAUTY & WELLNESS (3)
      PopularService(
        id: 'salon-home',
        name: 'Salon & Spa at Home',
        description: 'Facials, waxing, manicures & pedicures by trained beauticians',
        price: 'Starting ₹499',
        rating: 4.9,
        duration: '60–120 min',
        categoryId: 'beauty',
        keywords: ['beauty', 'salon', 'facial', 'waxing', 'hair', 'makeup', 'manicure', 'pedicure', 'spa'],
        tags: ['Hygienic', 'Disposable Kits'],
      ),
      PopularService(
        id: 'bridal-party-makeover',
        name: 'Bridal & Party Makeover',
        description: 'HD party makeup, saree draping & hairstyle styling by makeup artists',
        price: 'Starting ₹1999',
        rating: 4.9,
        duration: '120–180 min',
        categoryId: 'beauty',
        keywords: ['bridal', 'makeup', 'party makeup', 'saree draping', 'hairstyle', 'beauty'],
        tags: ['Premium Products', 'Top Artist'],
      ),
      PopularService(
        id: 'hair-spa-keratin-care',
        name: 'Hair Spa & Keratin Nourishment',
        description: 'Deep conditioning cream bath, steam treatment & hair strengthening',
        price: 'Starting ₹799',
        rating: 4.8,
        duration: '60–90 min',
        categoryId: 'beauty',
        keywords: ['hair spa', 'keratin', 'haircut', 'blow dry', 'loreal', 'beauty'],
        tags: ['Nourishing', 'Salon Grade'],
      ),

      // 9. APPLIANCE REPAIR (3)
      PopularService(
        id: 'fridge-washing',
        name: 'Appliance Diagnostics & Repair',
        description: 'Expert inspection for refrigerators, washing machines & ovens',
        price: 'Starting ₹399',
        rating: 4.7,
        duration: '45–60 min',
        categoryId: 'appliance',
        keywords: ['appliance', 'appliance repair', 'refrigerator', 'fridge', 'washing machine', 'microwave'],
        tags: ['Genuine Spare Parts', '90 Days Warranty'],
      ),
      PopularService(
        id: 'refrigerator-cooling-fix',
        name: 'Refrigerator Compressor & Cooling Fix',
        description: 'No-cooling diagnostics, thermostat replacement & gas top-up',
        price: 'Starting ₹499',
        rating: 4.8,
        duration: '60–75 min',
        categoryId: 'appliance',
        keywords: ['refrigerator', 'fridge', 'compressor', 'cooling', 'defrost', 'appliance'],
        tags: ['Fast Cooling', 'OEM Spares'],
      ),
      PopularService(
        id: 'washing-machine-service',
        name: 'Washing Machine Drum & Motor Repair',
        description: 'Drain pump, spin drum vibration fix, belt change for Front/Top load',
        price: 'Starting ₹449',
        rating: 4.7,
        duration: '60–90 min',
        categoryId: 'appliance',
        keywords: ['washing machine', 'drum', 'motor', 'drain pump', 'top load', 'front load'],
        tags: ['All Brands', 'Fixed at Home'],
      ),

      // 10. HOME TUTOR & COACHING (2)
      PopularService(
        id: 'home-tutor-academics',
        name: 'Home Tutor (K-12 & Test Prep)',
        description: 'Verified 1-on-1 home tutors for Maths, Science, English & Exams',
        price: 'Starting ₹499',
        rating: 4.9,
        duration: '60 min / session',
        categoryId: 'tutor',
        keywords: ['tutor', 'home tutor', 'teacher', 'coaching', 'tuition', 'maths', 'science'],
        tags: ['Verified Educators', 'Demo Available'],
      ),
      PopularService(
        id: 'music-instrument-coaching',
        name: 'Guitar & Keyboard Home Coaching',
        description: 'Personalized beginner-to-advanced lessons by certified musicians',
        price: 'Starting ₹599',
        rating: 4.9,
        duration: '60 min / session',
        categoryId: 'tutor',
        keywords: ['music', 'guitar', 'keyboard', 'piano', 'singing', 'instrument', 'tutor'],
        tags: ['Certified Artists', 'Fun Learning'],
      ),
    ];

  static List<ServiceCategory>? _cachedCategories;
  static List<PopularService>? _cachedServices;

  Future<List<ServiceCategory>> fetchCategoriesFromApi({ApiClient? apiClient}) async {
    final client = apiClient ?? ApiClient();
    final data = await client.get(ApiConfig.categories);
    final list = data as List<dynamic>;
    final categories = list.map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      return ServiceCategory(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? '',
        icon: map['iconUrl'] as String? ?? '🛠️',
        imageUrl: map['imageUrl'] as String?,
        // Capture slug from backend so assetImagePath uses the slug-based
        // filename (e.g. 'plumbing.jpg') instead of the UUID.
        slug: map['slug'] as String?,
      );
    }).toList();
    if (categories.isNotEmpty) {
      _cachedCategories = categories;
    }
    return categories;
  }

  List<ServiceCategory> getCategories() {
    if (_cachedCategories != null && _cachedCategories!.isNotEmpty) {
      return _cachedCategories!;
    }
    return _fallbackCategories;
  }

  List<PopularService> getPopularServices() {
    if (_cachedServices != null && _cachedServices!.isNotEmpty) {
      return _cachedServices!;
    }
    return _fallbackServices;
  }

  Future<List<PopularService>> fetchServicesFromApi({String? categoryId, String? pincode, ApiClient? apiClient}) async {
    final client = apiClient ?? ApiClient();
    final params = <String>[];
    if (categoryId != null && categoryId.isNotEmpty) params.add('categoryId=$categoryId');
    if (pincode != null && pincode.isNotEmpty) params.add('pincode=$pincode');
    final url = params.isNotEmpty ? '${ApiConfig.services}?${params.join('&')}' : ApiConfig.services;
    final data = await client.get(url);
    final list = data as List<dynamic>;
    final services = list.map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      final basePriceRupees = (map['basePriceRupees'] as num?) ??
          ((map['basePricePaise'] as num?) != null ? ((map['basePricePaise'] as num) / 100).round() : 0);
      final durationMinutes = (map['durationMinutes'] as num?) ?? 45;
      final rawKeywords = map['keywords'];
      final List<String> keywords = rawKeywords is List ? rawKeywords.map((e) => e.toString()).toList() : const [];
      final rawInclusions = map['inclusions'];
      final List<String> inclusions = rawInclusions is List ? rawInclusions.map((e) => e.toString()).toList() : const [];
      final rawExclusions = map['exclusions'];
      final List<String> exclusions = rawExclusions is List ? rawExclusions.map((e) => e.toString()).toList() : const [];
      final rawFaqs = map['faqs'];
      final List<Map<String, dynamic>> faqs = rawFaqs is List ? rawFaqs.map((e) => Map<String, dynamic>.from(e as Map)).toList() : const [];

      return PopularService(
        id: map['id'] as String? ?? '',
        name: map['title'] as String? ?? map['name'] as String? ?? '',
        description: map['description'] as String? ?? '',
        price: 'Starting \u20b9$basePriceRupees',
        rating: (map['rating'] as num?)?.toDouble() ??
            (map['averageRating'] as num?)?.toDouble() ??
            4.8,
        duration: '$durationMinutes min',
        categoryId: map['categoryId'] as String? ?? '',
        imageUrl: map['imageUrl'] as String?,
        // Capture slug/categorySlug from API response so asset resolution
        // falls back to named files (e.g. 'tap-pipe.jpg') even when the id
        // is a UUID.
        slug: map['slug'] as String?,
        categorySlug: (map['category'] as Map<String, dynamic>?)?['slug'] as String?,
        keywords: keywords,
        inclusions: inclusions,
        exclusions: exclusions,
        visitingPolicy: map['visitingPolicy'] as String?,
        faqs: faqs,
      );
    }).toList();
    if (services.isNotEmpty && categoryId == null && pincode == null) {
      _cachedServices = services;
    }
    return services;
  }

  Future<Map<String, dynamic>> checkServiceArea(String pincode, {ApiClient? apiClient}) async {
    final client = apiClient ?? ApiClient();
    final data = await client.get(ApiConfig.serviceAreaByPincode(pincode));
    return data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> fetchServiceById(String id, {ApiClient? apiClient}) async {
    final client = apiClient ?? ApiClient();
    try {
      final data = await client.get(ApiConfig.serviceById(id));
      if (data is Map<String, dynamic>) {
        return data;
      }
    } catch (e) {
      debugPrint('HomeRepository.fetchServiceById error: $e');
    }
    return null;
  }
}
