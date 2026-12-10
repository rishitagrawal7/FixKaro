import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/design_system/admin_editorial_theme.dart';
import 'package:fixkaro_app/features/admin/data/admin_app_config_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_content_manager_view.dart';

class MockAdminAppConfigRepo extends AdminAppConfigRepository {
  Map<String, dynamic> draftData;
  int publishCallCount = 0;
  int rollbackCallCount = 0;
  int resetCallCount = 0;

  MockAdminAppConfigRepo({Map<String, dynamic>? initial})
      : draftData = initial ?? {
          'minAppVersion': '1.0.0',
          'forceUpdate': false,
          'support': {'phone': '', 'whatsapp': '', 'email': 'support@fixkaro.in'},
          'banners': [
            {
              'id': 'b1',
              'title': 'Diwali Deep Clean',
              'subtitle': '20% off verified services',
              'imageUrl': '',
              'deepLink': '/services/cleaning',
              'ctaText': 'Book Now',
              'placement': 'home_top',
              'audience': 'all',
              'startDate': '2026-11-01',
              'endDate': '2026-12-31',
              'order': 1,
              'active': true,
              'softDeleted': false,
            },
            {
              'id': 'b2',
              'title': 'Expired Promo',
              'subtitle': 'Summer special',
              'imageUrl': '',
              'deepLink': '/services/ac',
              'startDate': '2020-01-01',
              'endDate': '2020-06-01',
              'order': 2,
              'active': true,
              'softDeleted': false,
            },
            {
              'id': 'b3',
              'title': 'Future Holiday Promo',
              'subtitle': 'New Year discount',
              'imageUrl': '',
              'deepLink': '/services/painting',
              'startDate': '2099-01-01',
              'order': 3,
              'active': true,
              'softDeleted': false,
            },
            {
              'id': 'b4',
              'title': 'Disabled Inactive Banner',
              'subtitle': 'Paused for winter season',
              'imageUrl': '',
              'deepLink': '/services/electrician',
              'order': 4,
              'active': false,
              'softDeleted': false,
            },
          ],
          'homeSections': [
            {'key': 'banners', 'title': 'Hero Promotions', 'visible': true, 'order': 1},
            {'key': 'categories', 'title': 'All Categories', 'visible': true, 'order': 2},
          ],
          'faqs': [
            {'question': 'How to book?', 'answer': 'Pick a service and slot.', 'category': 'BOOKINGS'},
          ],
          'staticPages': {
            'about': 'FixKaro verified services in Indore.',
            'terms': 'Terms of use.',
          },
          'featureToggles': {
            'expressDelivery': true,
            'cashOnDelivery': true,
          },
        };

  @override
  Future<Map<String, dynamic>?> fetchAppConfig(String appTarget) async {
    return {
      'app': appTarget,
      'version': 3,
      'draftConfig': draftData,
      'publishedConfig': draftData,
      'histories': [
        {
          'version': 2,
          'reason': 'Previous release',
          'actorName': 'Super Admin',
          'createdAt': '2026-11-10T10:00:00Z',
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> saveDraftConfig({
    required String appTarget,
    required Map<String, dynamic> draftConfig,
    required String reason,
  }) async {
    draftData = draftConfig;
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>> publishConfig({
    required String appTarget,
    required String reason,
  }) async {
    publishCallCount++;
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>> rollbackConfig({
    required String appTarget,
    required int targetVersion,
    required String reason,
  }) async {
    rollbackCallCount++;
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>> resetDefaults({
    required String reason,
  }) async {
    resetCallCount++;
    return {'success': true};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AdminAppConfigRepository originalInstance;
  late MockAdminAppConfigRepo mockRepo;

  setUp(() {
    originalInstance = AdminAppConfigRepository.instance;
    mockRepo = MockAdminAppConfigRepo();
    AdminAppConfigRepository.instance = mockRepo;

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'adm-banners-test',
      email: 'admin@fixkaro.in',
      name: 'Super Admin',
      role: 'SUPER_ADMIN',
    );
    repo.isAuthenticatedNotifier.value = true;
  });

  tearDown(() {
    AdminAppConfigRepository.instance = originalInstance;
    AdminRepository.instance.currentAdminNotifier.value = null;
    AdminRepository.instance.isAuthenticatedNotifier.value = false;
  });

  Widget makeApp() {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AdminEditorialTheme.darkTheme,
      home: const AdminShell(),
    );
  }

  testWidgets('0. WIRING PROOF: AdminShell renders AdminContentManagerView on Banners & Content with Add Banner and no raw JSON TextField on first tab', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(makeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Tap "Banners & Content" in the left sidebar
    final navItem = find.text('Banners & Content');
    expect(navItem, findsOneWidget);
    await tester.tap(navItem);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify AdminContentManagerView is instantiated and rendered
    expect(find.byType(AdminContentManagerView), findsOneWidget);

    // Verify Add Banner button exists on the first tab
    expect(find.text('Add Banner'), findsWidgets);

    // Assert NO TextField with raw JSON is shown on the first tab
    expect(
      find.descendant(
        of: find.byType(AdminContentManagerView),
        matching: find.byType(TextField),
      ),
      findsNothing,
    );

    // Verify banner items and computed statuses
    expect(find.text('Diwali Deep Clean'), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);
    expect(find.text('Scheduled'), findsOneWidget);
    expect(find.text('Expired'), findsOneWidget);
    expect(find.text('Inactive'), findsOneWidget);

    // Verify Toolbar buttons exist
    expect(find.text('Preview App'), findsOneWidget);
    expect(find.text('Publish'), findsOneWidget);
  });

  testWidgets('All tabs, Preview App, Publish reason modal, and Advanced JSON line validation work', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(makeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final navItem = find.text('Banners & Content');
    await tester.tap(navItem);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 1. Preview App
    await tester.tap(find.text('Preview App'));
    await tester.pumpAndSettle();
    expect(find.text('Indore, MP'), findsOneWidget);
    expect(find.text('Draft Banners'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // 2. Publish with Reason Dialog
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();
    expect(find.text('Publish Content to Live App'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, 'Holiday Campaign Launch');
    await tester.tap(find.text('Publish Now'));
    await tester.pumpAndSettle();
    expect(mockRepo.publishCallCount, 1);

    // 3. Advanced JSON Tab - Line validation
    await tester.drag(find.byType(TabBar), const Offset(-600, 0));
    await tester.pumpAndSettle();

    final advancedJsonTab = find.widgetWithText(Tab, 'Advanced JSON');
    await tester.tap(advancedJsonTab);
    await tester.pumpAndSettle();
    expect(find.text('Advanced JSON Editor'), findsOneWidget);

    final jsonInput = find.byType(TextField).last;
    await tester.enterText(jsonInput, '{\n  "corrupt": \n}');
    await tester.pumpAndSettle();
    expect(find.textContaining('JSON error at line'), findsOneWidget);
  });
}
