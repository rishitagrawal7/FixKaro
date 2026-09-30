import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

class ServiceCategory {
  const ServiceCategory({
    required this.id,
    required this.name,
    required this.icon,
  });

  final String id;
  final String name;
  final String icon;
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
    this.keywords = const [],
    this.tags = const [],
  });

  final String id;
  final String name;
  final String description;
  final String price;
  final double rating;
  final String duration;
  final String categoryId;
  final List<String> keywords;
  final List<String> tags;

  PopularService copyWith({
    String? id,
    String? name,
    String? description,
    String? price,
    double? rating,
    String? duration,
    String? categoryId,
    List<String>? keywords,
    List<String>? tags,
  }) {
    return PopularService(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      rating: rating ?? this.rating,
      duration: duration ?? this.duration,
      categoryId: categoryId ?? this.categoryId,
      keywords: keywords ?? this.keywords,
      tags: tags ?? this.tags,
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
      'keywords': keywords,
      'tags': tags,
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
      keywords: (json['keywords'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      tags: (json['tags'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );
  }
}

class HomeRepository {
  const HomeRepository();

  List<ServiceCategory> getCategories() {
    return const [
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
  }

  List<PopularService> getPopularServices() {
    return const [
      PopularService(
        id: 'tap-pipe',
        name: 'Tap & Pipe Repair',
        description: 'Leak fixes, tap replacement, and pipe sealing',
        price: 'Starting ₹299',
        rating: 4.8,
        duration: '45–60 min',
        categoryId: 'plumbing',
        keywords: [
          'plumber',
          'plumbing',
          'plumb',
          'pipe',
          'tap',
          'leak',
          'water',
          'faucet',
          'sink',
          'drain',
          'bathroom',
          'toilet',
        ],
        tags: ['Popular', 'Quick Repair'],
      ),
      PopularService(
        id: 'fan-wiring',
        name: 'Fan & Wiring Care',
        description: 'Ceiling fan mounting, switchboard check & wiring repairs',
        price: 'Starting ₹349',
        rating: 4.7,
        duration: '30–45 min',
        categoryId: 'electrical',
        keywords: [
          'electrician',
          'electrical',
          'electric',
          'wiring',
          'fan',
          'switch',
          'light',
          'short circuit',
          'power',
          'fuse',
          'mcb',
        ],
        tags: ['Safety First', 'Certified'],
      ),
      PopularService(
        id: 'ac-service',
        name: 'AC Service & Tune-up',
        description: 'High-pressure jet cleaning and performance optimization',
        price: 'Starting ₹499',
        rating: 4.9,
        duration: '60–90 min',
        categoryId: 'ac',
        keywords: [
          'ac',
          'air conditioner',
          'cooling',
          'split ac',
          'window ac',
          'ac service',
          'gas refill',
          'freon',
          'filter clean',
          'aircon',
        ],
        tags: ['Bestseller', 'Jet Cleaning'],
      ),
      PopularService(
        id: 'deep-clean',
        name: 'Deep Home Cleaning',
        description: 'Full kitchen, bathroom, living area scrubbing & sanitization',
        price: 'Starting ₹599',
        rating: 4.8,
        duration: '90–120 min',
        categoryId: 'cleaning',
        keywords: [
          'cleaning',
          'clean',
          'deep clean',
          'housekeeping',
          'kitchen clean',
          'bathroom clean',
          'dusting',
          'sanitization',
          'mop',
          'vacuum',
        ],
        tags: ['Eco-friendly', '2-Pro Team'],
      ),
      PopularService(
        id: 'carpentry-fix',
        name: 'Wooden Furniture Repair',
        description: 'Door alignment, lock fitting, drawer & hinge repairs',
        price: 'Starting ₹399',
        rating: 4.7,
        duration: '45–75 min',
        categoryId: 'carpentry',
        keywords: [
          'carpenter',
          'carpentry',
          'wood',
          'wooden',
          'furniture',
          'door',
          'lock',
          'hinge',
          'cabinet',
          'shelf',
          'bed',
          'table',
        ],
        tags: ['Precision', 'Hardware Included'],
      ),
      PopularService(
        id: 'home-painting',
        name: 'Wall Painting & Touch-up',
        description: 'Interior wall painting, patch repair & moisture waterproofing',
        price: 'Starting ₹799',
        rating: 4.6,
        duration: '120–180 min',
        categoryId: 'painting',
        keywords: [
          'painter',
          'painting',
          'paint',
          'wall',
          'texture',
          'waterproofing',
          'whitewash',
          'color',
          'dampness',
          'primer',
        ],
        tags: ['Clean Finish', 'Asian Paints'],
      ),
      PopularService(
        id: 'pest-control',
        name: 'Full Home Pest Control',
        description: 'Odorless treatment for cockroaches, ants, termites & rodents',
        price: 'Starting ₹699',
        rating: 4.8,
        duration: '60–90 min',
        categoryId: 'pest',
        keywords: [
          'pest',
          'pest control',
          'termite',
          'bugs',
          'cockroach',
          'ant',
          'mosquito',
          'rodent',
          'rat',
          'disinfection',
          'insect',
        ],
        tags: ['Odorless', 'Safe for Kids'],
      ),
      PopularService(
        id: 'salon-home',
        name: 'Salon & Spa at Home',
        description: 'Facials, waxing, manicures & pedicures by trained beauticians',
        price: 'Starting ₹499',
        rating: 4.9,
        duration: '60–120 min',
        categoryId: 'beauty',
        keywords: [
          'beauty',
          'salon',
          'facial',
          'waxing',
          'hair',
          'makeup',
          'manicure',
          'pedicure',
          'spa',
          'massage',
          'threading',
          'skin',
        ],
        tags: ['Hygienic', 'Disposable Kits'],
      ),
      PopularService(
        id: 'fridge-washing',
        name: 'Appliance Diagnostics & Repair',
        description: 'Expert inspection for refrigerators, washing machines & ovens',
        price: 'Starting ₹399',
        rating: 4.7,
        duration: '45–60 min',
        categoryId: 'appliance',
        keywords: [
          'appliance',
          'appliance repair',
          'refrigerator',
          'fridge',
          'washing machine',
          'microwave',
          'oven',
          'geyser',
          'water heater',
          'dishwasher',
        ],
        tags: ['Genuine Spare Parts', '90 Days Warranty'],
      ),
      PopularService(
        id: 'home-tutor-academics',
        name: 'Home Tutor (K-12 & Test Prep)',
        description: 'Verified 1-on-1 home tutors for Maths, Science, English & Competitive Exams',
        price: 'Starting ₹499',
        rating: 4.9,
        duration: '60 min / session',
        categoryId: 'tutor',
        keywords: [
          'tutor',
          'home tutor',
          'teacher',
          'coaching',
          'tuition',
          'maths',
          'science',
          'english',
          'physics',
          'chemistry',
          'cbse',
          'icse',
          'exam',
        ],
        tags: ['Verified Educators', 'Demo Available'],
      ),
    ];
  }

  Future<List<ServiceCategory>> fetchCategoriesFromApi({ApiClient? apiClient}) async {
    final client = apiClient ?? ApiClient();
    final data = await client.get(ApiConfig.categories);
    final list = data as List<dynamic>;
    return list.map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      return ServiceCategory(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? '',
        icon: map['iconUrl'] as String? ?? '🛠️',
      );
    }).toList();
  }

  Future<List<PopularService>> fetchServicesFromApi({String? categoryId, ApiClient? apiClient}) async {
    final client = apiClient ?? ApiClient();
    final url = categoryId != null && categoryId.isNotEmpty
        ? '${ApiConfig.services}?categoryId=$categoryId'
        : ApiConfig.services;
    final data = await client.get(url);
    final list = data as List<dynamic>;
    return list.map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      final basePriceRupees = map['basePriceRupees'] as num? ?? 0;
      final durationMinutes = map['durationMinutes'] as num? ?? 45;
      return PopularService(
        id: map['id'] as String? ?? '',
        name: map['title'] as String? ?? map['name'] as String? ?? '',
        description: map['description'] as String? ?? '',
        price: 'Starting ₹$basePriceRupees',
        rating: 4.8,
        duration: '$durationMinutes min',
        categoryId: map['categoryId'] as String? ?? '',
      );
    }).toList();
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
