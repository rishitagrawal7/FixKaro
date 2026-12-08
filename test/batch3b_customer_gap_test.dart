import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/presentation/service_details_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/data/saved_services_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockFavoritesApiClient extends ApiClient {
  _MockFavoritesApiClient({required this.favoritesResponse});

  final List<dynamic> favoritesResponse;
  final List<String> postedFavorites = [];
  final List<String> deletedFavorites = [];

  @override
  Future<dynamic> get(String url, {Map<String, String>? headers}) async {
    return favoritesResponse;
  }

  @override
  Future<dynamic> post(String url, {Map<String, String>? headers, Object? body}) async {
    final serviceId = url.split('/').last;
    postedFavorites.add(serviceId);
    return {'success': true, 'data': {'serviceId': serviceId, 'saved': true}};
  }

  @override
  Future<dynamic> delete(String url, {Map<String, String>? headers, Object? body}) async {
    final serviceId = url.split('/').last;
    deletedFavorites.add(serviceId);
    return {'success': true, 'data': {'serviceId': serviceId, 'saved': false}};
  }
}

class _MockCatalogApiClient extends ApiClient {
  String? lastRequestedUrl;

  @override
  Future<dynamic> get(String url, {Map<String, String>? headers}) async {
    lastRequestedUrl = url;
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  group('Batch 3B: PopularService Enriched Serialization (3.2)', () {
    test('PopularService parses inclusions, exclusions, visitingPolicy, faqs, reviews', () {
      final json = {
        'id': 'srv_ac_deep_clean',
        'name': 'AC Foam Jet Cleaning',
        'description': 'Deep high-pressure cleaning',
        'price': 'Starting ₹499',
        'rating': 4.9,
        'duration': '60 min',
        'categoryId': 'ac',
        'inclusions': ['Indoor foam wash', 'Outdoor filter spray', 'TDS & air vent sanitization'],
        'exclusions': ['Gas leak repair', 'Capacitor replacement'],
        'visitingPolicy': '₹99 visiting charge applies if cancelled on site.',
        'faqs': [
          {'question': 'How long does the service take?', 'answer': 'Approx 45-60 minutes per AC unit.'}
        ],
        'reviews': [
          {'score': 5, 'customerName': 'Aarav Mehta', 'reviewText': 'Superb service, fast and neat.'}
        ],
      };

      final service = PopularService.fromJson(json);
      expect(service.inclusions, hasLength(3));
      expect(service.exclusions, hasLength(2));
      expect(service.visitingPolicy, contains('₹99'));
      expect(service.faqs, hasLength(1));
      expect(service.faqs.first['question'], 'How long does the service take?');
      expect(service.reviews, hasLength(1));
      expect(service.reviews.first['score'], 5);
      expect(service.reviews.first['customerName'], 'Aarav Mehta');
    });

    test('PopularService defaults gracefully when enrichment fields are missing', () {
      final json = {
        'id': 'srv_basic',
        'name': 'Basic Pipe Fix',
        'description': 'Minor plumbing',
        'price': 'Starting ₹199',
        'rating': 4.5,
        'duration': '30 min',
        'categoryId': 'plumbing',
      };

      final service = PopularService.fromJson(json);
      expect(service.inclusions, isEmpty);
      expect(service.exclusions, isEmpty);
      expect(service.visitingPolicy, isNull);
      expect(service.faqs, isEmpty);
      expect(service.reviews, isEmpty);
    });
  });

  group('Batch 3B: Location / Zone-based Catalog Filtering (2.3)', () {
    test('HomeRepository.fetchServicesFromApi includes pincode query parameter when provided', () async {
      final mockClient = _MockCatalogApiClient();
      final repo = const HomeRepository();

      await repo.fetchServicesFromApi(pincode: '110001', apiClient: mockClient);

      expect(mockClient.lastRequestedUrl, contains('pincode=110001'));
    });
  });

  group('Batch 3B: Server-side Favorites Sync (3.3)', () {
    test('SavedServicesRepository.syncOnLogin merges local favorites with server favorites', () async {
      final repo = SavedServicesRepository.instance;
      repo.clearSaved();

      const localService = PopularService(
        id: 'srv_local_1',
        name: 'Local Service',
        description: 'Local desc',
        price: '₹299',
        rating: 4.8,
        duration: '45 min',
        categoryId: 'plumbing',
      );
      repo.saveService(localService);

      final mockClient = _MockFavoritesApiClient(
        favoritesResponse: [
          {'serviceId': 'srv_server_1', 'createdAt': '2026-01-01T00:00:00Z'},
          {'serviceId': 'srv_server_2', 'createdAt': '2026-01-02T00:00:00Z'},
        ],
      );

      await repo.syncOnLogin(apiClient: mockClient);

      final saved = repo.savedServiceIdsNotifier.value;
      expect(saved.contains('srv_local_1'), isTrue);
      expect(saved.contains('srv_server_1'), isTrue);
      expect(saved.contains('srv_server_2'), isTrue);
      expect(mockClient.postedFavorites, contains('srv_local_1'));
    });
  });

  group('Batch 3B: Service Details Screen Enriched View (3.2)', () {
    testWidgets('Renders Inclusions, Exclusions, Visiting Policy, FAQs, and Reviews when provided', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const service = PopularService(
        id: 'srv_enriched',
        name: 'Chimney Deep Degrease',
        description: 'Baffle filter and motor cleaning',
        price: 'Starting ₹699',
        rating: 4.9,
        duration: '75 min',
        categoryId: 'cleaning',
        inclusions: ['Baffle filter caustic soda wash', 'Blower unit scrub'],
        exclusions: ['Carbon motor winding replacement'],
        visitingPolicy: '₹99 visitation applies if client cancels at doorstep.',
        faqs: [
          {'question': 'Do I need to supply hot water?', 'answer': 'Yes, warm water is required.'}
        ],
        reviews: [
          {'score': 5, 'customerName': 'Priya S.', 'reviewText': 'Cleaned like brand new.'}
        ],
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: ServiceDetailsScreen(service: service),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text("What's Included"), findsOneWidget);
      expect(find.text('Baffle filter caustic soda wash'), findsOneWidget);

      expect(find.text("What's Excluded"), findsOneWidget);
      expect(find.text('Carbon motor winding replacement'), findsOneWidget);

      expect(find.text('Visiting & Extra Charge Policy'), findsOneWidget);
      expect(find.text('₹99 visitation applies if client cancels at doorstep.'), findsOneWidget);

      expect(find.text('Frequently Asked Questions'), findsOneWidget);
      expect(find.text('Do I need to supply hot water?'), findsOneWidget);

      expect(find.text('Customer Reviews'), findsOneWidget);
      expect(find.text('Priya S.'), findsOneWidget);
    });
  });
}
