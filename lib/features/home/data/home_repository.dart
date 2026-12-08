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
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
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

  @visibleForTesting
  static void seedCatalog(List<ServiceCategory> categories, List<PopularService> services) {
    _cachedCategories = categories;
    _cachedServices = services;
  }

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
    return const [];
  }

  List<PopularService> getPopularServices() {
    if (_cachedServices != null && _cachedServices!.isNotEmpty) {
      return _cachedServices!;
    }
    return const [];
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
        price: '\u20b9${basePriceRupees.round()}',
        rating: (map['rating'] as num?)?.toDouble() ??
            (map['averageRating'] as num?)?.toDouble() ??
            0,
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
    if (services.isNotEmpty && categoryId == null) {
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
