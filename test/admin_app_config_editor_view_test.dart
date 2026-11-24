import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/design_system/admin_editorial_theme.dart';
import 'package:fixkaro_app/features/admin/data/admin_app_config_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_content_manager_view.dart';

class MockAdminAppConfigRepository extends AdminAppConfigRepository {
  final Map<String, dynamic>? mockResult;
  final bool shouldThrow;
  final String errorMessage;
  int fetchCallCount = 0;

  MockAdminAppConfigRepository({
    this.mockResult,
    this.shouldThrow = false,
    this.errorMessage = 'Forbidden access (403): Content manager role required',
  });

  @override
  Future<Map<String, dynamic>?> fetchAppConfig(String appTarget) async {
    fetchCallCount++;
    if (shouldThrow) {
      throw Exception(errorMessage);
    }
    return mockResult ?? {
      'app': appTarget,
      'version': 1,
      'draftConfig': {},
      'publishedConfig': {},
    };
  }

  @override
  Future<Map<String, dynamic>> saveDraftConfig({
    required String appTarget,
    required Map<String, dynamic> draftConfig,
    required String reason,
  }) async {
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>> publishConfig({
    required String appTarget,
    required String reason,
  }) async {
    return {'success': true};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildTestWidget({AdminAppConfigRepository? repo, Map<String, dynamic>? initialDraft}) {
    return MaterialApp(
      theme: AdminEditorialTheme.darkTheme,
      home: Scaffold(
        body: AdminContentManagerView(
          repository: repo,
          initialDraft: initialDraft,
        ),
      ),
    );
  }

  testWidgets('Banners screen with empty mocked config asserts Banners list, Add Banner, and Publish exist', (tester) async {
    tester.view.physicalSize = const Size(2200, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockRepo = MockAdminAppConfigRepository(
      mockResult: {
        'app': 'CUSTOMER_APP',
        'version': 1,
        'draftConfig': <String, dynamic>{},
        'publishedConfig': <String, dynamic>{},
      },
    );

    await tester.pumpWidget(buildTestWidget(repo: mockRepo));
    await tester.pumpAndSettle();

    // Verify Toolbar and Publish button
    expect(find.text('Publish'), findsOneWidget);
    expect(find.text('Preview App'), findsOneWidget);

    // Verify Banners tab is active and shows Add Banner button & Banners list header
    expect(find.text('Add Banner'), findsWidgets);
    expect(find.widgetWithText(Tab, 'Banners'), findsOneWidget);
  });

  testWidgets('Banners screen with populated config asserts Banners list, Add Banner modal, and Publish exist', (tester) async {
    tester.view.physicalSize = const Size(2200, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockRepo = MockAdminAppConfigRepository(
      mockResult: {
        'app': 'CUSTOMER_APP',
        'version': 2,
        'draftConfig': {
          'banners': [
            {
              'id': 'promo-diwali',
              'title': 'Diwali Deep Cleaning Offer',
              'subtitle': 'Flat 20% off',
              'imageUrl': '',
              'deepLink': '/services/cleaning',
              'order': 1,
              'active': true,
              'areas': ['vijay-nagar'],
            }
          ],
        },
        'publishedConfig': {},
      },
    );

    await tester.pumpWidget(buildTestWidget(repo: mockRepo));
    await tester.pumpAndSettle();

    // Verify populated banner appears
    expect(find.text('Diwali Deep Cleaning Offer'), findsOneWidget);

    // Verify Add Banner button exists
    final addBannerBtn = find.text('Add Banner').first;
    expect(addBannerBtn, findsOneWidget);

    // Tap Add Banner to open dialog
    await tester.tap(addBannerBtn);
    await tester.pumpAndSettle();

    expect(find.text('Title *'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    // Cancel modal
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Verify Publish button exists
    expect(find.text('Publish'), findsOneWidget);
  });

  testWidgets('Error state renders real error message and Retry button triggers reload', (tester) async {
    tester.view.physicalSize = const Size(2200, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockRepo = MockAdminAppConfigRepository(
      shouldThrow: true,
      errorMessage: 'Forbidden access (403): Content manager role required',
    );

    await tester.pumpWidget(buildTestWidget(repo: mockRepo));
    await tester.pumpAndSettle();

    // Verify error text and Retry button are displayed
    expect(find.textContaining('Forbidden access (403): Content manager role required'), findsOneWidget);
    final retryBtn = find.text('Retry');
    expect(retryBtn, findsOneWidget);
    expect(mockRepo.fetchCallCount, 1);

    // Tap Retry button
    await tester.tap(retryBtn);
    await tester.pumpAndSettle();
    expect(mockRepo.fetchCallCount, 2);
  });

  testWidgets('Preview App button opens simulated mobile device dialog', (tester) async {
    tester.view.physicalSize = const Size(2200, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockRepo = MockAdminAppConfigRepository(
      mockResult: {
        'app': 'CUSTOMER_APP',
        'version': 1,
        'draftConfig': {
          'banners': [
            {
              'id': 'b1',
              'title': 'Test Promo',
              'subtitle': 'Sub promo',
              'imageUrl': '',
              'deepLink': '/test',
              'order': 1,
              'active': true,
              'areas': [],
            }
          ]
        },
      },
    );

    await tester.pumpWidget(buildTestWidget(repo: mockRepo));
    await tester.pumpAndSettle();

    final previewBtn = find.text('Preview App');
    expect(previewBtn, findsOneWidget);
    await tester.tap(previewBtn);
    await tester.pumpAndSettle();

    expect(find.text('Indore, MP'), findsOneWidget);
    expect(find.byIcon(Icons.search), findsWidgets);

    final closeBtn = find.byIcon(Icons.close);
    expect(closeBtn, findsOneWidget);
    await tester.tap(closeBtn);
    await tester.pumpAndSettle();
  });

  testWidgets('Advanced JSON tab flags syntax errors with line numbers', (tester) async {
    tester.view.physicalSize = const Size(2400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockRepo = MockAdminAppConfigRepository(
      mockResult: {
        'app': 'CUSTOMER_APP',
        'version': 1,
        'draftConfig': {},
      },
    );

    await tester.pumpWidget(buildTestWidget(repo: mockRepo));
    await tester.pumpAndSettle();

    final tab = find.widgetWithText(Tab, 'Advanced JSON');
    await tester.scrollUntilVisible(tab, 100, scrollable: find.byType(Scrollable).first);
    await tester.tap(tab);
    await tester.pumpAndSettle();

    expect(find.text('Advanced JSON Editor'), findsOneWidget);

    final textField = find.byType(TextField);
    expect(textField, findsWidgets);

    await tester.enterText(textField.last, '{\n  "invalid": \n}');
    await tester.pumpAndSettle();

    expect(find.textContaining('JSON error at line'), findsOneWidget);
  });
}
